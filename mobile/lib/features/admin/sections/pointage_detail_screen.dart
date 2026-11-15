import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/models/beneficiary.dart';
import '../../../core/models/pointage.dart';
import '../../../core/providers/admin_pointages_provider.dart';
import '../../../core/providers/beneficiary_provider.dart';
import '../../../core/providers/tenant_options_provider.dart';
import '../../../core/repositories/pointage_repository.dart';
import '../../../shared/widgets/app_header.dart';
import '../../../shared/widgets/app_snackbars.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/karibu_button.dart';
import '../../../shared/widgets/karibu_fields.dart';
import '../../../shared/widgets/karibu_scaffold.dart';
import '../../../shared/widgets/status_badge.dart';

/// Page plein écran de détail d'un pointage, poussée en MaterialPageRoute :
/// KaribuScaffold (fond deep water) + header pill avec retour, cartes glass
/// (horaires, anomalies, localisation, photos, signatures).
class PointageDetailScreen extends ConsumerWidget {
  final Pointage pointage;
  const PointageDetailScreen({super.key, required this.pointage});

  String _fmtDate() {
    try {
      return DateFormat('EEEE dd MMMM yyyy', 'fr_FR')
          .format(DateTime.parse(pointage.date));
    } catch (_) {
      return pointage.date;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Les listes n'embarquent ni signatures, ni photos, ni précision GPS :
    // on recharge la fiche complète dès que l'identifiant est connu du
    // serveur, en retombant sur les données de liste sinon — y compris pour
    // les identifiants synthétiques, où le provider échoue. La relation
    // `anomalies` (statuts de résolution compris) figure aussi dans les
    // listes ; la fiche reste la référence la plus à jour.
    final p = ref.watch(pointageDetailProvider(pointage.id)).value ?? pointage;

    // Résout le bénéficiaire pour récupérer la signature de référence.
    Beneficiary? beneficiary;
    if (p.beneficiaryId != null) {
      final list = ref.watch(beneficiariesProvider).value ?? [];
      for (final b in list) {
        if (b.id == p.beneficiaryId) {
          beneficiary = b;
          break;
        }
      }
    }

    return KaribuScaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppHeader(
            title: 'Détail du pointage',
            leading: const AppHeaderBackButton(),
            showLogo: false,
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _HeaderCard(pointage: p, dateLabel: _fmtDate()),
                  const SizedBox(height: 14),
                  _TimesCard(pointage: p),
                  if (p.anomalies.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    _AnomaliesCard(pointageId: p.id, anomalies: p.anomalies),
                  ],
                  const SizedBox(height: 14),
                  _LocationCard(
                    pointage: p,
                    geoEnabled: hasOption(
                        ref.watch(tenantOptionsProvider).value,
                        'geolocation'),
                  ),
                  if (_hasContent(p.arrivee?.photo) ||
                      _hasContent(p.depart?.photo)) ...[
                    const SizedBox(height: 14),
                    _PhotosCard(pointage: p),
                  ],
                  const SizedBox(height: 14),
                  _SignaturesCard(pointage: p, beneficiary: beneficiary),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Header ───────────────────────────────────────────────────────────────

class _HeaderCard extends StatelessWidget {
  final Pointage pointage;
  final String dateLabel;
  const _HeaderCard({required this.pointage, required this.dateLabel});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              KaribuAvatar(displayName: pointage.employeeName, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pointage.employeeName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        height: 24 / 16,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      dateLabel,
                      style: TextStyle(
                        fontSize: 13,
                        height: 18 / 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              _pointageBadge(pointage.status),
            ],
          ),
          if (pointage.localisation.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(LucideIcons.mapPin,
                    size: 14, color: scheme.onSurfaceVariant),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    pointage.localisation,
                    style: TextStyle(
                      fontSize: 12,
                      height: 16 / 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

StatusBadge _pointageBadge(PointageStatus status) => switch (status) {
      PointageStatus.termine => KaribuStatus.termine('Complet'),
      PointageStatus.enCours => KaribuStatus.enCours(),
      PointageStatus.anomalie => KaribuStatus.anomalie(),
      PointageStatus.nonCommence =>
        const StatusBadge(label: 'Non commencé', tone: StatusTone.neutral),
    };

// ─── Horaires ─────────────────────────────────────────────────────────────

class _TimesCard extends StatelessWidget {
  final Pointage pointage;
  const _TimesCard({required this.pointage});

  @override
  Widget build(BuildContext context) {
    return KaribuSectionCard(
      title: const Text('Horaires'),
      child: Row(
        children: [
          Expanded(
            child: _TimeTile(
                label: 'Arrivée', value: pointage.arrivee?.time ?? '-'),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _TimeTile(
                label: 'Départ', value: pointage.depart?.time ?? '-'),
          ),
          const SizedBox(width: 8),
          Expanded(child: _TimeTile(label: 'Durée', value: pointage.duree)),
        ],
      ),
    );
  }
}

class _TimeTile extends StatelessWidget {
  final String label;
  final String value;
  const _TimeTile({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(KaribuRadius.xl),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              height: 14 / 11,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 16,
              height: 24 / 16,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Anomalies ────────────────────────────────────────────────────────────

class _AnomaliesCard extends ConsumerStatefulWidget {
  final String pointageId;
  final List<PointageAnomaly> anomalies;
  const _AnomaliesCard({required this.pointageId, required this.anomalies});

  @override
  ConsumerState<_AnomaliesCard> createState() => _AnomaliesCardState();
}

class _AnomaliesCardState extends ConsumerState<_AnomaliesCard> {
  /// Anomalie en cours de résolution (son action est en état loading et les
  /// autres sont neutralisées). Clé = `id` serveur de l'anomalie.
  String? _busyAnomalyId;

  // Types réels émis par l'API (AnomalyDetector) ; les variantes anciennes
  // sont gardées pour les données déjà synchronisées.
  String _typeLabel(String type) => switch (type) {
        'late_arrival' => 'Retard',
        'missing_signature' => 'Signature manquante',
        'imprecise_geolocation' => 'GPS imprécis',
        'implausible_geolocation' => 'GPS incohérent (hors Mayotte)',
        'abnormal_duration' => 'Durée anormale',
        'missing_departure' => 'Départ manquant',
        'overlapping_mission' => 'Chevauchement de missions',
        'closed_period_modification' => 'Période clôturée modifiée',
        'signature_manquante' => 'Signature manquante',
        'hors_zone' => 'Hors zone autorisée',
        'retard' => 'Retard',
        'depart_manquant' => 'Départ manquant',
        'gps_imprecis' => 'GPS imprécis',
        'geolocalisation_imprecise' => 'GPS imprécis',
        'duree_anormale' => 'Durée anormale',
        _ => _humanizeCode(type),
      };

  String? _messageLabel(String? message, String type) {
    if (message == null || message.isEmpty) return null;
    if (message == type) return _typeLabel(type);
    return _humanizeCode(message);
  }

  String _humanizeCode(String value) {
    final normalized = value
        .replaceAll(RegExp(r'[_-]+'), ' ')
        .replaceAllMapped(
          RegExp(r'([a-z])([A-Z])'),
          (match) => '${match.group(1)} ${match.group(2)}',
        )
        .trim();
    if (normalized.isEmpty) return value;
    return normalized[0].toUpperCase() + normalized.substring(1);
  }

  StatusBadge _statusBadge(PointageAnomalyStatus status) => switch (status) {
        PointageAnomalyStatus.ouverte =>
          const StatusBadge(label: 'Ouverte', tone: StatusTone.error),
        PointageAnomalyStatus.resolue =>
          const StatusBadge(label: 'Résolue', tone: StatusTone.success),
        PointageAnomalyStatus.justifiee =>
          const StatusBadge(label: 'Justifiée', tone: StatusTone.warning),
      };

  /// Résout (`action: 'resolved'`, note optionnelle) ou justifie
  /// (`action: 'dismissed'`, note obligatoire) l'anomalie côté serveur, puis
  /// rafraîchit la fiche et la liste des pointages.
  Future<void> _resolve(PointageAnomaly anomaly, String action,
      {String? note}) async {
    final justifying = action == 'dismissed';
    setState(() => _busyAnomalyId = anomaly.id);
    try {
      await ref.read(pointageRepositoryProvider).resolveAnomaly(
            pointageId: widget.pointageId,
            anomalyId: anomaly.id!,
            action: action,
            note: note,
          );
      ref
        ..invalidate(pointageDetailProvider(widget.pointageId))
        ..invalidate(adminPointagesProvider);
      if (!mounted) return;
      showKaribuSnackBar(
        context,
        message: justifying ? 'Anomalie justifiée' : 'Anomalie résolue',
        tone: KaribuSnackBarTone.success,
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e is ApiError ? e.message : '$e';
      showKaribuSnackBar(
        context,
        message:
            msg.isNotEmpty ? msg : 'Erreur lors de la résolution de l’anomalie',
        tone: KaribuSnackBarTone.error,
      );
    } finally {
      if (mounted) setState(() => _busyAnomalyId = null);
    }
  }

  Future<void> _justify(PointageAnomaly anomaly) async {
    final note = await showDialog<String>(
      context: context,
      builder: (ctx) =>
          _AnomalyJustifyDialog(anomalyLabel: _typeLabel(anomaly.type)),
    );
    if (note == null || note.isEmpty || !mounted) return;
    await _resolve(anomaly, 'dismissed', note: note);
  }

  @override
  Widget build(BuildContext context) {
    final extras = context.karibu;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: extras.warningContainer,
        borderRadius: BorderRadius.circular(KaribuRadius.xl2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.triangleAlert,
                  size: 18, color: extras.onWarningContainer),
              const SizedBox(width: 6),
              Text(
                'Anomalies détectées',
                style: TextStyle(
                  color: extras.onWarningContainer,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                  height: 20 / 14,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final a in widget.anomalies)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '• ',
                    style: TextStyle(
                      color: extras.onWarningContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _typeLabel(a.type),
                                style: TextStyle(
                                  color: extras.onWarningContainer,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                  height: 18 / 13,
                                ),
                              ),
                            ),
                            _statusBadge(a.status),
                          ],
                        ),
                        if (_messageLabel(a.message, a.type) != null)
                          Text(
                            _messageLabel(a.message, a.type)!,
                            style: TextStyle(
                              color: extras.onWarningContainer
                                  .withValues(alpha: 0.85),
                              fontSize: 12,
                              height: 16 / 12,
                            ),
                          ),
                        if (a.resolutionNote != null &&
                            a.resolutionNote!.isNotEmpty)
                          Text(
                            'Note : ${a.resolutionNote}',
                            style: TextStyle(
                              color: extras.onWarningContainer
                                  .withValues(alpha: 0.85),
                              fontSize: 12,
                              height: 16 / 12,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        // Sans identifiant serveur (donnée locale ancienne),
                        // la résolution n'est pas possible : on garde l'affichage.
                        if (a.status == PointageAnomalyStatus.ouverte &&
                            a.id != null) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: KaribuButton(
                                  small: true,
                                  label: 'Résoudre',
                                  icon: LucideIcons.circleCheck,
                                  variant: KaribuButtonVariant.secondary,
                                  loading: _busyAnomalyId == a.id,
                                  onPressed: _busyAnomalyId != null
                                      ? null
                                      : () => _resolve(a, 'resolved'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: KaribuButton(
                                  small: true,
                                  label: 'Justifier',
                                  icon: LucideIcons.messageCircle,
                                  variant: KaribuButtonVariant.glass,
                                  onPressed: _busyAnomalyId != null
                                      ? null
                                      : () => _justify(a),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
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

/// Dialogue de justification d'une anomalie : la note est obligatoire
/// (`action: 'dismissed'` côté API). Renvoie la note saisie, ou `null` si
/// l'utilisateur annule.
class _AnomalyJustifyDialog extends StatefulWidget {
  final String anomalyLabel;
  const _AnomalyJustifyDialog({required this.anomalyLabel});

  @override
  State<_AnomalyJustifyDialog> createState() => _AnomalyJustifyDialogState();
}

class _AnomalyJustifyDialogState extends State<_AnomalyJustifyDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AlertDialog(
      title: const Text('Justifier l’anomalie'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.anomalyLabel,
            style: TextStyle(
              fontSize: 13,
              height: 18 / 13,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          KaribuTextField(
            controller: _controller,
            label: 'Justification *',
            hint: 'Expliquez pourquoi cette anomalie est justifiée (obligatoire)',
            maxLines: 4,
            maxLength: 2000,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _controller,
          builder: (context, value, _) {
            final note = value.text.trim();
            return FilledButton(
              onPressed:
                  note.isEmpty ? null : () => Navigator.pop(context, note),
              child: const Text('Justifier'),
            );
          },
        ),
      ],
    );
  }
}

// ─── Localisation (carte) ─────────────────────────────────────────────────

class _LocationCard extends StatelessWidget {
  final Pointage pointage;
  final bool geoEnabled;
  const _LocationCard({required this.pointage, this.geoEnabled = true});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;

    if (!geoEnabled) {
      return KaribuSectionCard(
        title: const Text('Localisation'),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: extras.glass,
            borderRadius: BorderRadius.circular(KaribuRadius.xl),
            border: Border.fromBorderSide(
                BorderSide(color: extras.glassBorderStrong)),
          ),
          child: Row(
            children: [
              Icon(LucideIcons.lock, color: scheme.onSurfaceVariant, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  "L'option Géolocalisation n'est pas incluse dans votre forfait.",
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 13,
                    height: 18 / 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final arrLoc = pointage.arrivee;
    final depLoc = pointage.depart;
    final hasMap = arrLoc != null && (arrLoc.lat != 0 || arrLoc.lng != 0);

    return KaribuSectionCard(
      title: const Text('Localisation'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasMap)
            ClipRRect(
              borderRadius: BorderRadius.circular(KaribuRadius.xl),
              child: SizedBox(
                height: 200,
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: LatLng(arrLoc.lat, arrLoc.lng),
                    initialZoom: 15,
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                    ),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.sirel976.karibu',
                      maxNativeZoom: 19,
                    ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: LatLng(arrLoc.lat, arrLoc.lng),
                          width: 36,
                          height: 36,
                          child: _MapPin(
                            color: scheme.secondary,
                            foreground: scheme.onSecondary,
                            label: 'A',
                          ),
                        ),
                        if (depLoc != null &&
                            (depLoc.lat != 0 || depLoc.lng != 0))
                          Marker(
                            point: LatLng(depLoc.lat, depLoc.lng),
                            width: 36,
                            height: 36,
                            child: _MapPin(
                              color: scheme.error,
                              foreground: scheme.onError,
                              label: 'D',
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            )
          else
            Container(
              height: 100,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(KaribuRadius.xl),
              ),
              alignment: Alignment.center,
              child: Text(
                'Localisation non disponible',
                style: TextStyle(
                  fontSize: 13,
                  height: 18 / 13,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          const SizedBox(height: 10),
          if (arrLoc?.adresse != null && arrLoc!.adresse!.isNotEmpty)
            _LocationRow(label: 'Arrivée', adresse: arrLoc.adresse!),
          if (depLoc?.adresse != null && depLoc!.adresse!.isNotEmpty)
            _LocationRow(label: 'Départ', adresse: depLoc.adresse!),
          if (arrLoc?.gpsPrecision != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: _PrecisionPill(
                  precision: arrLoc!.gpsPrecision!, context: context),
            ),
        ],
      ),
    );
  }
}

/// Pill de précision GPS : secondary quand la mesure est fiable, warning
/// au-delà de 50 m.
class _PrecisionPill extends StatelessWidget {
  final double precision;
  final BuildContext context;

  const _PrecisionPill({required this.precision, required this.context});

  @override
  Widget build(BuildContext _) {
    final scheme = Theme.of(context).colorScheme;
    final extras = Theme.of(context).extension<KaribuExtras>()!;
    final reliable = precision <= 50;

    final (fg, bg) = reliable
        ? (scheme.secondary, scheme.secondary.withValues(alpha: 0.15))
        : (extras.onWarningContainer, extras.warningContainer);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: KaribuRadius.full,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.mapPin, size: 11, color: fg),
          const SizedBox(width: 4),
          Text(
            'Précision GPS arrivée : ± ${precision.toStringAsFixed(0)} m',
            style: TextStyle(
              fontSize: 11,
              height: 14 / 11,
              fontWeight: FontWeight.w500,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _MapPin extends StatelessWidget {
  final Color color;
  final Color foreground;
  final String label;
  const _MapPin({
    required this.color,
    required this.foreground,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: scheme.surface, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.4),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Center(
        child: Text(
          label,
          style: TextStyle(
            color: foreground,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

class _LocationRow extends StatelessWidget {
  final String label;
  final String adresse;
  const _LocationRow({required this.label, required this.adresse});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 60,
            child: Text(
              label,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
                fontSize: 12,
                height: 16 / 12,
              ),
            ),
          ),
          Expanded(
            child: Text(
              adresse,
              style: TextStyle(
                color: scheme.onSurface,
                fontSize: 12,
                height: 16 / 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Photos ───────────────────────────────────────────────────────────────

class _PhotosCard extends StatelessWidget {
  final Pointage pointage;
  const _PhotosCard({required this.pointage});

  @override
  Widget build(BuildContext context) {
    final arrPhoto = pointage.arrivee?.photo;
    final depPhoto = pointage.depart?.photo;

    return KaribuSectionCard(
      title: const Text('Photos'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_hasContent(arrPhoto))
            _MediaPreview(
                label: 'Arrivée', dataUrl: arrPhoto!, fit: BoxFit.cover, height: 220),
          if (_hasContent(depPhoto)) ...[
            const SizedBox(height: 12),
            _MediaPreview(
                label: 'Départ', dataUrl: depPhoto!, fit: BoxFit.cover, height: 220),
          ],
        ],
      ),
    );
  }
}

// ─── Signatures ───────────────────────────────────────────────────────────

class _SignaturesCard extends StatelessWidget {
  final Pointage pointage;
  final Beneficiary? beneficiary;
  const _SignaturesCard({required this.pointage, this.beneficiary});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;

    final arrSig = pointage.arrivee?.signature;
    final depSig = pointage.depart?.signature;
    final arrBenefSig = pointage.arrivee?.beneficiaireSignature;
    final depBenefSig = pointage.depart?.beneficiaireSignature;
    final arrBenefName = pointage.arrivee?.nomBeneficiaire;
    final depBenefName = pointage.depart?.nomBeneficiaire;
    final refSig = beneficiary?.signatureReference;

    final hasAny = _hasContent(arrSig) ||
        _hasContent(depSig) ||
        _hasContent(arrBenefSig) ||
        _hasContent(depBenefSig) ||
        _hasContent(refSig);

    return KaribuSectionCard(
      title: const Text('Signatures'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!hasAny)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  'Aucune signature enregistrée',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 13,
                    height: 18 / 13,
                  ),
                ),
              ),
            )
          else ...[
            // ── Signature de référence ──
            if (_hasContent(refSig)) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: extras.glass,
                  borderRadius: BorderRadius.circular(KaribuRadius.xl),
                  border:
                      Border.all(color: scheme.primary.withValues(alpha: 0.4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(LucideIcons.badgeCheck,
                            size: 16, color: scheme.primary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Signature de référence — ${beneficiary!.fullName}',
                            style: TextStyle(
                              color: scheme.primary,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                              height: 16 / 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _SignatureImage(dataUrl: refSig!),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            // ── Signatures du pointage ──
            if (_hasContent(arrSig))
              _SignaturePreview(
                  label: "Signature employé — arrivée", dataUrl: arrSig!),
            if (_hasContent(arrBenefSig)) ...[
              const SizedBox(height: 12),
              _SignaturePreview(
                label: arrBenefName != null && arrBenefName.isNotEmpty
                    ? 'Signature bénéficiaire ($arrBenefName) — arrivée'
                    : 'Signature bénéficiaire — arrivée',
                dataUrl: arrBenefSig!,
              ),
            ],
            if (_hasContent(depSig)) ...[
              const SizedBox(height: 12),
              _SignaturePreview(
                  label: "Signature employé — départ", dataUrl: depSig!),
            ],
            if (_hasContent(depBenefSig)) ...[
              const SizedBox(height: 12),
              _SignaturePreview(
                label: depBenefName != null && depBenefName.isNotEmpty
                    ? 'Signature bénéficiaire ($depBenefName) — départ'
                    : 'Signature bénéficiaire — départ',
                dataUrl: depBenefSig!,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _SignaturePreview extends StatelessWidget {
  final String label;
  final String dataUrl;
  const _SignaturePreview({required this.label, required this.dataUrl});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w500,
            fontSize: 12,
            height: 16 / 12,
          ),
        ),
        const SizedBox(height: 6),
        _MediaImage(dataUrl: dataUrl, fit: BoxFit.contain, height: 100),
      ],
    );
  }
}

class _SignatureImage extends StatelessWidget {
  final String dataUrl;
  const _SignatureImage({required this.dataUrl});

  @override
  Widget build(BuildContext context) {
    return _MediaImage(dataUrl: dataUrl, fit: BoxFit.contain, height: 100);
  }
}

class _MediaPreview extends StatelessWidget {
  final String label;
  final String dataUrl;
  final BoxFit fit;
  final double height;

  const _MediaPreview({
    required this.label,
    required this.dataUrl,
    required this.fit,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w500,
            fontSize: 12,
            height: 16 / 12,
          ),
        ),
        const SizedBox(height: 6),
        _MediaImage(dataUrl: dataUrl, fit: fit, height: height),
      ],
    );
  }
}

/// Cadre « glass » des médias : fond verre translucide, bord glass, radius xl.
class _MediaImage extends StatelessWidget {
  final String dataUrl;
  final BoxFit fit;
  final double height;

  const _MediaImage({
    required this.dataUrl,
    required this.fit,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    final bytes = _decodeDataBytes(dataUrl);

    if (bytes == null) {
      return Container(
        width: double.infinity,
        height: height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: extras.glass,
          borderRadius: BorderRadius.circular(KaribuRadius.xl),
          border: Border.all(color: extras.glassBorder),
        ),
        child: Text(
          'Image indisponible',
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 13,
            height: 18 / 13,
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      height: height,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: extras.glass,
        borderRadius: BorderRadius.circular(KaribuRadius.xl),
        border: Border.all(color: extras.glassBorder),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(KaribuRadius.xl - KaribuRadius.sm),
        child: Image.memory(bytes, fit: fit),
      ),
    );
  }
}

bool _hasContent(String? s) => s != null && s.isNotEmpty;

Uint8List? _decodeDataBytes(String raw) {
  try {
    final commaIdx = raw.indexOf(',');
    final encoded = commaIdx >= 0 ? raw.substring(commaIdx + 1) : raw;
    return base64Decode(encoded);
  } catch (_) {
    return null;
  }
}
