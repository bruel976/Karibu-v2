import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:signature/signature.dart';

import '../../app/theme.dart';
import '../../core/api/api_providers.dart';
import '../../core/models/beneficiary.dart';
import '../../core/providers/beneficiary_provider.dart';
import '../../shared/widgets/app_header.dart';
import '../../shared/widgets/app_snackbars.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/karibu_button.dart';
import '../../shared/widgets/karibu_scaffold.dart';
import '../../shared/widgets/status_badge.dart';

/// Écran de capture de la signature de référence d'un bénéficiaire
/// (actuellement orphelin de la navigation).
class BeneficiaireSignatureScreen extends ConsumerStatefulWidget {
  final String beneficiaryId;
  const BeneficiaireSignatureScreen({super.key, required this.beneficiaryId});

  @override
  ConsumerState<BeneficiaireSignatureScreen> createState() =>
      _BeneficiaireSignatureScreenState();
}

class _BeneficiaireSignatureScreenState
    extends ConsumerState<BeneficiaireSignatureScreen> {
  SignatureController? _sigCtrl;
  bool _submitting = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Encre et fond d'export suivent le thème actif (aucune couleur fixe).
    if (_sigCtrl == null) {
      final scheme = Theme.of(context).colorScheme;
      _sigCtrl = SignatureController(
        penStrokeWidth: 2.5,
        penColor: scheme.onSurface,
        exportBackgroundColor: scheme.surface,
      );
      _sigCtrl!.addListener(_onChanged);
    }
  }

  @override
  void dispose() {
    _sigCtrl?.removeListener(_onChanged);
    _sigCtrl?.dispose();
    super.dispose();
  }

  void _onChanged() => setState(() {});

  Beneficiary? get _beneficiary {
    final list = ref.read(beneficiariesProvider).value ?? [];
    for (final b in list) {
      if (b.id == widget.beneficiaryId) return b;
    }
    return null;
  }

  Future<void> _submit() async {
    if (_submitting || _sigCtrl!.isEmpty) return;
    setState(() => _submitting = true);

    try {
      final ui.Image? image = await _sigCtrl!.toImage();
      if (image == null) throw Exception('Export échoué');
      final ByteData? byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) throw Exception('Export échoué');
      final bytes = byteData.buffer.asUint8List();
      final base64Str = 'data:image/png;base64,${base64Encode(bytes)}';

      final api = await ref.read(beneficiaryApiProvider.future);
      await api.setSignatureReference(widget.beneficiaryId, base64Str);
      await ref.read(beneficiariesProvider.notifier).refresh();

      if (!mounted) return;
      showKaribuSnackBar(
        context,
        message: 'Signature de référence enregistrée',
        tone: KaribuSnackBarTone.success,
      );
      context.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showKaribuSnackBar(
        context,
        message: 'Erreur : $e',
        tone: KaribuSnackBarTone.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    final b = _beneficiary;
    final hasInk = _sigCtrl?.isNotEmpty ?? false;

    return KaribuScaffold(
      body: Column(
        children: [
          AppHeader(
            title: 'Signature de référence',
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
                    if (b != null) ...[
                      GlassCard(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: scheme.primary.withValues(alpha: 0.15),
                                borderRadius:
                                    BorderRadius.circular(KaribuRadius.lg),
                              ),
                              child: Icon(
                                LucideIcons.userCircle,
                                color: scheme.primary,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    b.fullName,
                                    style: TextStyle(
                                      fontSize: 15,
                                      height: 20 / 15,
                                      fontWeight: FontWeight.w600,
                                      color: scheme.onSurface,
                                    ),
                                  ),
                                  if (b.adresse.isNotEmpty)
                                    Text(
                                      b.adresse,
                                      style: TextStyle(
                                        fontSize: 12,
                                        height: 16 / 12,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (b.hasSignatureReference)
                              const StatusBadge(
                                label: 'Déjà enregistrée',
                                tone: StatusTone.success,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],
                    Text(
                      'Demandez au bénéficiaire de signer ci-dessous.\n'
                      'Cette signature servira de référence pour les prochains pointages.',
                      style: TextStyle(
                        fontSize: 13,
                        height: 18 / 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 14),
                    GlassCard(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(LucideIcons.penLine,
                                  size: 16, color: scheme.primary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Signature du bénéficiaire',
                                  style: TextStyle(
                                    fontSize: 13,
                                    height: 18 / 13,
                                    fontWeight: FontWeight.w500,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed:
                                    hasInk ? () => _sigCtrl!.clear() : null,
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(44, 36),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10),
                                  visualDensity: VisualDensity.compact,
                                ),
                                child: Text(
                                  'Effacer',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: hasInk
                                        ? scheme.primary
                                        : scheme.onSurfaceVariant
                                            .withValues(alpha: 0.5),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Container(
                            height: 180,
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
                                  controller: _sigCtrl!,
                                  backgroundColor: Colors.transparent,
                                ),
                                IgnorePointer(
                                  child: AnimatedOpacity(
                                    duration: AppDurations.transition,
                                    opacity: hasInk ? 0 : 1,
                                    child: Center(
                                      child: Text(
                                        'Tracez la signature ici',
                                        style: TextStyle(
                                          color: scheme.onSurfaceVariant
                                              .withValues(alpha: 0.7),
                                          fontSize: 14,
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
                    ),
                    const SizedBox(height: 16),
                    KaribuButton(
                      label: 'Enregistrer la signature',
                      icon: LucideIcons.penLine,
                      loading: _submitting,
                      onPressed: (hasInk && !_submitting) ? _submit : null,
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
