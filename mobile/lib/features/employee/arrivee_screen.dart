import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:signature/signature.dart';

import '../../app/theme.dart';
import '../../core/api/api_client.dart';
import '../../core/models/beneficiary.dart';
import '../../core/models/pointage.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/providers/beneficiary_provider.dart';
import '../../core/providers/pointage_provider.dart';
import '../../core/services/adresse_gouv_service.dart';
import '../../core/utils/civil_time.dart';
import '../../shared/widgets/app_header.dart';
import '../../shared/widgets/app_snackbars.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/karibu_button.dart';
import '../../shared/widgets/karibu_fields.dart';
import '../../shared/widgets/karibu_scaffold.dart';
import '../../shared/widgets/pointage_map.dart';
import '../../shared/widgets/press_scale.dart';
import '../../shared/widgets/states.dart';
import '../../core/providers/tenant_options_provider.dart';

/// Variant of the screen used for arrivée and départ.
enum PointageKind { arrivee, depart }

/// Default fallback location: Mamoudzou centre.
const _fallbackLat = -12.78;
const _fallbackLng = 45.22;

class PointageScreen extends ConsumerStatefulWidget {
  final PointageKind kind;
  const PointageScreen({super.key, required this.kind});

  @override
  ConsumerState<PointageScreen> createState() => _PointageScreenState();
}

class _PointageScreenState extends ConsumerState<PointageScreen> {
  final _searchController = TextEditingController();
  SignatureController? _employeSignCtrl;

  ({double lat, double lng, double accuracy, bool fallback})? _location;
  bool _resolvingLocation = true;
  bool _submitting = false;
  late TimeOfDay _time;
  late DateTime _date;
  String? _selectedBeneficiaryId;
  String? _photoBase64;
  Uint8List? _photoBytes;

  @override
  void initState() {
    super.initState();
    // Pré-remplissage en heure civile de Mayotte : ce que l'employé voit doit
    // correspondre à l'horloge murale locale, pas au fuseau de l'appareil.
    final nowInstant = DateTime.now();
    _time = TimeOfDay(
      hour: civilHour(nowInstant),
      minute: civilMinute(nowInstant),
    );
    _date = civilDate(nowInstant);
    _resolveLocation();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Le stylo et le fond d'export suivent le thème actif (aucune couleur
    // fixe) : encre `onSurface` sur fond `surface`, lisible en dark comme en
    // light, à l'écran comme dans le PNG exporté.
    if (_employeSignCtrl == null) {
      final scheme = Theme.of(context).colorScheme;
      _employeSignCtrl = SignatureController(
        penStrokeWidth: 2.5,
        penColor: scheme.onSurface,
        exportBackgroundColor: scheme.surface,
      );
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _employeSignCtrl?.dispose();
    super.dispose();
  }

  String get _heureLabel => widget.kind == PointageKind.arrivee
      ? "Heure d'arrivée"
      : "Heure de départ";

  void _onAddressSelected(AdresseResult result) {
    setState(() {
      _location = (
        lat: result.lat,
        lng: result.lng,
        accuracy: 0.0,
        fallback: false,
      );
      _searchController.text = result.label;
    });
  }

  Future<void> _resolveLocation() async {
    setState(() => _resolvingLocation = true);
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        throw Exception('denied');
      }
      final pos = await Geolocator.getCurrentPosition()
          .timeout(const Duration(seconds: 5));
      if (!mounted) return;
      setState(() {
        _location = (
          lat: pos.latitude,
          lng: pos.longitude,
          accuracy: pos.accuracy,
          fallback: false,
        );
        _resolvingLocation = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _location = (
          lat: _fallbackLat,
          lng: _fallbackLng,
          accuracy: 100.0,
          fallback: true,
        );
        _resolvingLocation = false;
      });
      showKaribuSnackBar(
        context,
        message:
            'Localisation indisponible — position par défaut Mamoudzou utilisée',
      );
    }
  }

  Future<void> _pickTime() async {
    final res = await showTimePicker(
      context: context,
      initialTime: _time,
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (res != null) setState(() => _time = res);
  }

  Future<void> _pickDate() async {
    // Bornes calées sur le jour civil de Mayotte (cf. `civilDate`) : sur un
    // appareil hors UTC+3, des bornes locales décaleraient la plage d'un jour.
    final today = civilDate();
    final res = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: today.subtract(const Duration(days: 30)),
      lastDate: today.add(const Duration(days: 1)),
    );
    if (res != null) setState(() => _date = res);
  }

  Future<String?> _exportSignature(SignatureController ctrl) async {
    if (ctrl.isEmpty) return null;
    final ui.Image? image = await ctrl.toImage();
    if (image == null) return null;
    final ByteData? byteData =
        await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return null;
    final bytes = byteData.buffer.asUint8List();
    return 'data:image/png;base64,${base64Encode(bytes)}';
  }

  Future<void> _capturePhoto() async {
    final picker = ImagePicker();
    final xfile = await picker.pickImage(
      source: ImageSource.camera,
      maxWidth: 1280,
      maxHeight: 960,
      imageQuality: 70,
    );
    if (xfile == null) return;
    final bytes = await xfile.readAsBytes();
    if (!mounted) return;
    setState(() {
      _photoBytes = bytes;
      _photoBase64 = 'data:image/jpeg;base64,${base64Encode(bytes)}';
    });
  }

  /// Heure civile de Mayotte affichée dans le champ (pré-remplie dans
  /// `initState` depuis `civilHour`/`civilMinute`, éventuellement modifiée par
  /// l'employé). C'est cette valeur, figée au moment de la validation, qui
  /// part en `arrival_captured_time` — l'heure que l'employé avait sous les
  /// yeux, pas une heure recalculée.
  String get _capturedTimeLabel =>
      '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}';

  Future<void> _validate() async {
    if (_submitting) return;
    final loc = _location;
    if (loc == null) return;

    setState(() => _submitting = true);
    try {
      final employeSig = await _exportSignature(_employeSignCtrl!);
      final emSig = employeSig != null && employeSig.isNotEmpty ? employeSig : null;
      final signatures = emSig != null
          ? PointageSignatures(
              employeBase64: emSig,
              beneficiaireBase64: '',
              nomBeneficiaire: '',
            )
          : null;

      final ctrl = ref.read(pointagesProvider.notifier);
      // L'heure du serveur fait foi : le pointage est horodaté à la réception
      // et cet instant n'est plus envoyé. L'horaire choisi ne sert plus qu'à
      // libeller le placeholder local quand le pointage part en file hors
      // ligne (jour et heure civils de Mayotte via `civil_time.dart`), pour
      // que l'employé y lise l'heure qu'il a saisie. Pour l'arrivée, les
      // valeurs affichées (`_capturedTimeLabel` / `_date`, pré-remplies en
      // heure civile de Mayotte) partent aussi figées en
      // `arrival_captured_time` / `arrival_captured_date` : indicatives, elles
      // servent uniquement à la règle de retard du serveur — y compris au
      // rejeu hors ligne, où elles ont été stockées telles quelles.
      final selectedTimestamp = instantFromCalendarDay(
        _date,
        hour: _time.hour,
        minute: _time.minute,
      );
      if (widget.kind == PointageKind.arrivee) {
        await ctrl.startArrivee(
          lat: loc.lat,
          lng: loc.lng,
          signatures: signatures,
          photoBase64: _photoBase64,
          beneficiaryId: _selectedBeneficiaryId,
          arrivalCapturedTime: _capturedTimeLabel,
          arrivalCapturedDate: formatCalendarDay(_date),
          timestamp: selectedTimestamp,
        );
      } else {
        await ctrl.endDepart(lat: loc.lat, lng: loc.lng, signatures: signatures, beneficiaryId: _selectedBeneficiaryId, timestamp: selectedTimestamp);
      }
      if (!mounted) return;
      final msg = widget.kind == PointageKind.arrivee
          ? 'Arrivée enregistrée'
          : 'Départ enregistré';
      showKaribuSnackBar(context, message: msg, tone: KaribuSnackBarTone.success);
      context.go('/employee');
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showKaribuSnackBar(
        context,
        message: e.message.isNotEmpty ? e.message : "Échec de l'enregistrement",
        tone: KaribuSnackBarTone.error,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showKaribuSnackBar(
        context,
        message: 'Erreur réseau — réessayez. ($e)',
        tone: KaribuSnackBarTone.error,
      );
    }
  }

  Widget _buildBeneficiarySelector() {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    final beneficiaries = ref.watch(beneficiariesProvider).value ?? [];
    final active = beneficiaries.where((b) => b.status == BeneficiaryStatus.actif).toList();
    if (active.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const KaribuFieldLabel(text: 'Bénéficiaire'),
        Container(
          decoration: BoxDecoration(
            color: extras.fieldBackground,
            borderRadius: KaribuRadius.rXl,
            border: Border.fromBorderSide(BorderSide(color: extras.fieldBorder)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String?>(
              value: _selectedBeneficiaryId,
              isExpanded: true,
              borderRadius: KaribuRadius.rXl,
              dropdownColor: scheme.surfaceContainerHigh,
              style: TextStyle(
                fontSize: 14,
                height: 20 / 14,
                color: scheme.onSurface,
              ),
              hint: Text(
                'Aucun (optionnel)',
                style: TextStyle(
                  fontSize: 14,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                ),
              ),
              icon: Icon(
                LucideIcons.chevronDown,
                size: 16,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
              ),
              items: [
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text(
                    'Aucun',
                    style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant),
                  ),
                ),
                ...active.map((b) => DropdownMenuItem<String?>(
                      value: b.id,
                      child: Text(
                        b.fullName,
                        style: TextStyle(fontSize: 14, color: scheme.onSurface),
                      ),
                    )),
              ],
              onChanged: (v) => setState(() => _selectedBeneficiaryId = v),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Watch auth so the screen rebuilds if the session changes (e.g. logout).
    ref.watch(authProvider);
    const assignedAddress = 'Position actuelle';
    final loc = _location;
    final dateLabel = DateFormat('dd/MM/yyyy').format(_date);
    final timeLabel = _capturedTimeLabel;

    return KaribuScaffold(
      body: Column(
        children: [
          AppHeader(
            title: widget.kind == PointageKind.arrivee
                ? "Pointer l'arrivée"
                : 'Pointer le départ',
            leading: const AppHeaderBackButton(),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const KaribuFieldLabel(text: 'Trouver une adresse'),
                    const SizedBox(height: 6),
                    _SearchAddressField(
                      controller: _searchController,
                      onAddressSelected: _onAddressSelected,
                      onRelocate: _resolveLocation,
                    ),
                    const SizedBox(height: 14),
                    _AssignedAddressCard(adresse: assignedAddress),
                    const SizedBox(height: 18),
                    const KaribuFieldLabel(text: 'Votre localisation *'),
                    const SizedBox(height: 6),
                    if (!hasOption(ref.watch(tenantOptionsProvider).value, 'geolocation'))
                      const _GeolocOffPlaceholder()
                    else if (loc == null || _resolvingLocation)
                      const _MapLoadingPlaceholder()
                    else
                      PointageMap(
                        lat: loc.lat,
                        lng: loc.lng,
                        accuracyMeters: loc.accuracy,
                        height: 200,
                      ),
                    const SizedBox(height: 18),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: KaribuPickerField(
                            label: _heureLabel,
                            value: timeLabel,
                            icon: LucideIcons.clock,
                            onTap: _pickTime,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: KaribuPickerField(
                            label: 'Date',
                            value: dateLabel,
                            icon: LucideIcons.calendarDays,
                            onTap: _pickDate,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _buildBeneficiarySelector(),
                    const SizedBox(height: 18),
                    if (widget.kind == PointageKind.arrivee) ...[
                      const KaribuFieldLabel(text: 'Photo'),
                      const SizedBox(height: 6),
                      _PhotoCapture(
                        photoBytes: _photoBytes,
                        onCapture: _capturePhoto,
                      ),
                      const SizedBox(height: 18),
                    ],
                    _SignaturePad(controller: _employeSignCtrl!),
                    const SizedBox(height: 22),
                    KaribuButton(
                      label: 'Valider',
                      loading: _submitting,
                      onPressed:
                          (_location == null || _submitting) ? null : _validate,
                    ),
                    const SizedBox(height: 10),
                    KaribuButton(
                      label: 'Annuler',
                      variant: KaribuButtonVariant.glass,
                      onPressed: _submitting ? null : () => context.pop(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Placeholder « géolocalisation désactivée » (option tenant).
class _GeolocOffPlaceholder extends StatelessWidget {
  const _GeolocOffPlaceholder();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    return Container(
      height: 80,
      decoration: BoxDecoration(
        color: extras.glassFaint,
        borderRadius: KaribuRadius.rXl,
        border: Border.fromBorderSide(BorderSide(color: extras.glassBorder)),
      ),
      child: Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.mapPinOff, color: scheme.onSurfaceVariant, size: 18),
            const SizedBox(width: 8),
            Text(
              'Position enregistrée',
              style: TextStyle(
                fontSize: 13,
                height: 18 / 13,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchAddressField extends StatefulWidget {
  final TextEditingController controller;
  final ValueChanged<AdresseResult> onAddressSelected;
  final VoidCallback onRelocate;

  const _SearchAddressField({
    required this.controller,
    required this.onAddressSelected,
    required this.onRelocate,
  });

  @override
  State<_SearchAddressField> createState() => _SearchAddressFieldState();
}

class _SearchAddressFieldState extends State<_SearchAddressField> {
  List<AdresseResult> _suggestions = [];
  bool _loading = false;
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    if (value.trim().length < 3) {
      setState(() => _suggestions = []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(value));
  }

  Future<void> _search(String query) async {
    setState(() => _loading = true);
    final results = await AdresseGouvService.search(query);
    if (!mounted) return;
    setState(() {
      _suggestions = results;
      _loading = false;
    });
  }

  void _select(AdresseResult result) {
    widget.onAddressSelected(result);
    setState(() => _suggestions = []);
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: extras.glass,
                  borderRadius: KaribuRadius.rXl,
                  border: Border.fromBorderSide(
                    BorderSide(color: extras.glassBorder),
                  ),
                ),
                child: TextField(
                  controller: widget.controller,
                  onChanged: _onChanged,
                  style: TextStyle(
                    fontSize: 14,
                    height: 20 / 14,
                    color: scheme.onSurface,
                  ),
                  cursorColor: scheme.primary,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Rechercher une adresse',
                    hintStyle: TextStyle(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                      fontSize: 14,
                    ),
                    prefixIcon: Icon(
                      LucideIcons.search,
                      color: scheme.primary,
                      size: 20,
                    ),
                    suffixIcon: _loading
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: KaribuSpinner(size: 16),
                          )
                        : null,
                    border: InputBorder.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            KaribuIconButton(
              tooltip: 'Rechercher',
              icon: LucideIcons.search,
              size: 19,
              color: scheme.onPrimary,
              background: scheme.primary,
              onPressed: () => _search(widget.controller.text),
            ),
            const SizedBox(width: 4),
            KaribuIconButton(
              tooltip: 'Utiliser ma position',
              icon: LucideIcons.locateFixed,
              size: 19,
              background: extras.glass,
              onPressed: () {
                widget.controller.clear();
                setState(() => _suggestions = []);
                widget.onRelocate();
              },
            ),
          ],
        ),
        if (_suggestions.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 8),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: extras.glass,
              borderRadius: KaribuRadius.rXl,
              border: Border.fromBorderSide(
                BorderSide(color: extras.glassBorder),
              ),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              itemCount: _suggestions.length,
              separatorBuilder: (_, __) => Divider(
                height: 1,
                color: scheme.outlineVariant.withValues(alpha: 0.2),
              ),
              itemBuilder: (context, index) {
                final s = _suggestions[index];
                return InkWell(
                  onTap: () => _select(s),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    child: Row(
                      children: [
                        Icon(LucideIcons.mapPin, size: 18, color: scheme.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            s.label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              height: 18 / 13,
                              color: scheme.onSurface,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _AssignedAddressCard extends StatelessWidget {
  final String adresse;
  const _AssignedAddressCard({required this.adresse});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GlassCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(KaribuRadius.lg),
            ),
            child: Icon(LucideIcons.mapPin, color: scheme.primary, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Adresse',
                  style: TextStyle(
                    fontSize: 12,
                    height: 16 / 12,
                    fontWeight: FontWeight.w500,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  adresse,
                  style: TextStyle(
                    fontSize: 15,
                    height: 20 / 15,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MapLoadingPlaceholder extends StatelessWidget {
  const _MapLoadingPlaceholder();

  @override
  Widget build(BuildContext context) {
    final extras = context.karibu;
    return Container(
      height: 200,
      decoration: BoxDecoration(
        color: extras.glassFaint,
        borderRadius: KaribuRadius.rXl2,
        border: Border.fromBorderSide(BorderSide(color: extras.glassBorder)),
      ),
      child: const Center(child: KaribuSpinner(size: 22)),
    );
  }
}

/// Pad de signature de l'employé — carte glass avec icône penLine.
class _SignaturePad extends StatefulWidget {
  final SignatureController controller;
  const _SignaturePad({required this.controller});

  @override
  State<_SignaturePad> createState() => _SignaturePadState();
}

class _SignaturePadState extends State<_SignaturePad> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    final hasInk = widget.controller.isNotEmpty;
    return GlassCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LucideIcons.penLine, size: 16, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  "Signature de l'employé",
                  style: TextStyle(
                    fontSize: 13,
                    height: 18 / 13,
                    fontWeight: FontWeight.w500,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton(
                onPressed: hasInk ? widget.controller.clear : null,
                style: TextButton.styleFrom(
                  minimumSize: const Size(44, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  visualDensity: VisualDensity.compact,
                ),
                child: Text(
                  'Effacer',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: hasInk
                        ? scheme.primary
                        : scheme.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            height: 120,
            decoration: BoxDecoration(
              color: extras.fieldBackground,
              borderRadius: KaribuRadius.rXl,
              border: Border.fromBorderSide(
                BorderSide(color: extras.fieldBorder),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Signature(
                  controller: widget.controller,
                  backgroundColor: Colors.transparent,
                ),
                IgnorePointer(
                  child: AnimatedOpacity(
                    duration: AppDurations.transition,
                    opacity: hasInk ? 0 : 1,
                    child: Center(
                      child: Text(
                        'Tracez votre signature',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Prise de photo : cadre pointillé primary/40 % tant qu'aucune photo n'est
/// prise, puis aperçu avec pastille « Reprendre ».
class _PhotoCapture extends StatelessWidget {
  final Uint8List? photoBytes;
  final VoidCallback onCapture;

  const _PhotoCapture({required this.photoBytes, required this.onCapture});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    final hasPhoto = photoBytes != null;

    return PressScale(
      onTap: onCapture,
      child: CustomPaint(
        foregroundPainter: hasPhoto
            ? null
            : _DashedBorderPainter(
                color: scheme.primary.withValues(alpha: 0.4),
              ),
        child: Container(
          height: 160,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: hasPhoto ? null : extras.glassFaint,
            borderRadius: BorderRadius.circular(KaribuRadius.xl),
            border: hasPhoto
                ? Border.all(color: scheme.secondary, width: 2)
                : null,
          ),
          child: hasPhoto
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    // Image.memory (et non Image.file, indisponible sur le Web) :
                    // les bytes servent déjà au base64 envoyé au serveur.
                    Image.memory(photoBytes!, fit: BoxFit.cover),
                    Positioned(
                      bottom: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: scheme.inverseSurface.withValues(alpha: 0.8),
                          borderRadius: KaribuRadius.rLg,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.camera,
                                color: scheme.onInverseSurface, size: 14),
                            const SizedBox(width: 4),
                            Text(
                              'Reprendre',
                              style: TextStyle(
                                color: scheme.onInverseSurface,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(LucideIcons.camera, color: scheme.primary, size: 32),
                    const SizedBox(height: 8),
                    Text(
                      'Prendre une photo',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Bordure pointillée (cadre « prendre une photo »).
class _DashedBorderPainter extends CustomPainter {
  final Color color;

  _DashedBorderPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Offset.zero & size,
        const Radius.circular(KaribuRadius.xl),
      ));
    const dashWidth = 6.0;
    const dashGap = 5.0;
    for (final metric in path.computeMetrics()) {
      var start = 0.0;
      while (start < metric.length) {
        canvas.drawPath(metric.extractPath(start, start + dashWidth), paint);
        start += dashWidth + dashGap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color;
}
