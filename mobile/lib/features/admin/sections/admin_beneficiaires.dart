import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/models/beneficiary.dart';
import '../../../core/providers/beneficiary_provider.dart';
import '../../../shared/widgets/app_header.dart';
import '../../../shared/widgets/app_snackbars.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/karibu_button.dart';
import '../../../shared/widgets/karibu_fields.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/status_badge.dart';

/// Section « Bénéficiaires » du shell admin : pills tonals de stats, recherche
/// glass, cartes glass avec actions rapides, formulaire en bottom sheet.
/// Sans Scaffold (IndexedStack du shell).
class AdminBeneficiairesSection extends ConsumerStatefulWidget {
  const AdminBeneficiairesSection({super.key});

  @override
  ConsumerState<AdminBeneficiairesSection> createState() =>
      _AdminBeneficiairesSectionState();
}

class _AdminBeneficiairesSectionState
    extends ConsumerState<AdminBeneficiairesSection> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _search = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final asyncBeneficiaries = ref.watch(beneficiariesProvider);

    return asyncBeneficiaries.when(
      loading: () => const KaribuLoading(),
      error: (e, _) => KaribuErrorState(
        message: 'Impossible de charger les bénéficiaires. $e',
        onRetry: () => ref.read(beneficiariesProvider.notifier).refresh(),
      ),
      data: (beneficiaries) {
        final filtered = _search.isEmpty
            ? beneficiaries
            : beneficiaries.where((b) {
                final q = _search.toLowerCase();
                return b.nom.toLowerCase().contains(q) ||
                    b.prenom.toLowerCase().contains(q) ||
                    b.telephone.toLowerCase().contains(q);
              }).toList();

        final actifs =
            filtered.where((b) => b.status == BeneficiaryStatus.actif).length;

        return RefreshIndicator(
          color: scheme.primary,
          onRefresh: () => ref.read(beneficiariesProvider.notifier).refresh(),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Pills de stats
              Row(
                children: [
                  _StatPill(
                    label: 'Total',
                    value: '${beneficiaries.length}',
                    accent: scheme.primary,
                  ),
                  const SizedBox(width: 8),
                  _StatPill(
                    label: 'Actifs',
                    value: '$actifs',
                    accent: scheme.secondary,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Recherche glass + ajout
              Row(
                children: [
                  Expanded(child: _buildSearchField(context)),
                  const SizedBox(width: 8),
                  KaribuButton(
                    label: 'Ajouter',
                    icon: LucideIcons.heartHandshake,
                    expanded: false,
                    onPressed: () => _showFormSheet(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (filtered.isEmpty)
                const KaribuEmptyState(
                  icon: LucideIcons.heartHandshake,
                  title: 'Aucun bénéficiaire trouvé',
                  message:
                      'Ajoutez un bénéficiaire pour suivre ses interventions.',
                )
              else
                ...filtered.map((b) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _BeneficiaryCard(
                        beneficiary: b,
                        onEdit: () => _showFormSheet(context, existing: b),
                        onDelete: () => _confirmDelete(context, b),
                        onToggleStatus: () => _toggleStatus(b),
                        onSignature: () => context
                            .push('/admin/beneficiaires/${b.id}/signature'),
                      ),
                    )),
            ],
          ),
        );
      },
    );
  }

  /// Champ de recherche « glass » : fond verre, bord glass, icône loupe.
  Widget _buildSearchField(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;

    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: extras.glass,
        borderRadius: BorderRadius.circular(KaribuRadius.xl),
        border: Border.fromBorderSide(
            BorderSide(color: extras.glassBorderStrong)),
      ),
      child: Row(
        children: [
          const SizedBox(width: 12),
          Icon(LucideIcons.search, size: 18, color: scheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _search = v),
              style: TextStyle(
                fontSize: 14,
                height: 20 / 14,
                color: scheme.onSurface,
              ),
              cursorColor: scheme.primary,
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: 'Rechercher…',
                hintStyle: TextStyle(
                  fontSize: 14,
                  height: 20 / 14,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
    );
  }

  Future<void> _toggleStatus(Beneficiary b) async {
    final newStatus =
        b.status == BeneficiaryStatus.actif ? 'inactif' : 'actif';
    try {
      await ref
          .read(beneficiariesProvider.notifier)
          .updateBeneficiary(b.id, {'status': newStatus});
    } catch (e) {
      if (!mounted) return;
      final msg = e is ApiError ? e.message : '$e';
      showKaribuSnackBar(context, message: msg, tone: KaribuSnackBarTone.error);
    }
  }

  void _confirmDelete(BuildContext context, Beneficiary b) {
    final scheme = Theme.of(context).colorScheme;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer ce bénéficiaire ?'),
        content: Text('${b.fullName} sera supprimé définitivement.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Annuler')),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await ref.read(beneficiariesProvider.notifier).remove(b.id);
                if (!mounted) return;
                showKaribuSnackBar(
                  this.context,
                  message: 'Bénéficiaire supprimé',
                  tone: KaribuSnackBarTone.success,
                );
              } catch (e) {
                if (!mounted) return;
                final msg = e is ApiError ? e.message : '$e';
                showKaribuSnackBar(this.context,
                    message: msg, tone: KaribuSnackBarTone.error);
              }
            },
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
  }

  void _showFormSheet(BuildContext context, {Beneficiary? existing}) {
    final isEdit = existing != null;
    final nomCtrl = TextEditingController(text: existing?.nom ?? '');
    final prenomCtrl = TextEditingController(text: existing?.prenom ?? '');
    final phoneCtrl = TextEditingController(text: existing?.telephone ?? '');
    final adresseCtrl = TextEditingController(text: existing?.adresse ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    bool submitting = false;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SingleChildScrollView(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 10,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SheetHandle(scheme: Theme.of(ctx).colorScheme),
              const SizedBox(height: 14),
              Text(
                isEdit ? 'Modifier le bénéficiaire' : 'Ajouter un bénéficiaire',
                style: TextStyle(
                  fontSize: 18,
                  height: 26 / 18,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(ctx).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 16),
              KaribuTextField(
                  label: 'Nom *', controller: nomCtrl, hint: 'Ali'),
              const SizedBox(height: 12),
              KaribuTextField(
                  label: 'Prénom *', controller: prenomCtrl, hint: 'Maryam'),
              const SizedBox(height: 12),
              KaribuTextField(
                label: 'Téléphone',
                controller: phoneCtrl,
                hint: '0639 XX XX XX',
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                label: 'Adresse',
                controller: adresseCtrl,
                hint: '12 rue de Mamoudzou',
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                label: 'Notes',
                controller: notesCtrl,
                hint: 'Informations complémentaires…',
                maxLines: 3,
              ),
              const SizedBox(height: 16),
              KaribuButton(
                label: isEdit ? 'Enregistrer' : 'Ajouter',
                icon: LucideIcons.heartHandshake,
                loading: submitting,
                onPressed: submitting
                    ? null
                    : () async {
                        final nom = nomCtrl.text.trim();
                        final prenom = prenomCtrl.text.trim();
                        if (nom.isEmpty || prenom.isEmpty) {
                          showKaribuSnackBar(
                            ctx,
                            message: 'Nom et prénom sont obligatoires',
                            tone: KaribuSnackBarTone.info,
                          );
                          return;
                        }
                        setSheetState(() => submitting = true);
                        final body = <String, dynamic>{
                          'nom': nom,
                          'prenom': prenom,
                        };
                        final phone = phoneCtrl.text.trim();
                        if (phone.isNotEmpty) body['telephone'] = phone;
                        final adresse = adresseCtrl.text.trim();
                        if (adresse.isNotEmpty) body['adresse'] = adresse;
                        final notes = notesCtrl.text.trim();
                        if (notes.isNotEmpty) body['notes'] = notes;

                        try {
                          if (isEdit) {
                            await ref
                                .read(beneficiariesProvider.notifier)
                                .updateBeneficiary(existing.id, body);
                          } else {
                            await ref
                                .read(beneficiariesProvider.notifier)
                                .create(body);
                          }
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (context.mounted) {
                            showKaribuSnackBar(
                              context,
                              message: isEdit
                                  ? 'Bénéficiaire modifié'
                                  : 'Bénéficiaire ajouté',
                              tone: KaribuSnackBarTone.success,
                            );
                          }
                        } catch (e) {
                          if (ctx.mounted) {
                            setSheetState(() => submitting = false);
                            final msg = e is ApiError ? e.message : '$e';
                            showKaribuSnackBar(
                              ctx,
                              message: msg.isNotEmpty
                                  ? msg
                                  : 'Erreur lors de l\'enregistrement',
                              tone: KaribuSnackBarTone.error,
                            );
                          }
                        }
                      },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ──── Sous-widgets ────

/// Poignée de drag des bottom sheets.
class _SheetHandle extends StatelessWidget {
  final ColorScheme scheme;
  const _SheetHandle({required this.scheme});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: scheme.outlineVariant,
          borderRadius: KaribuRadius.full,
        ),
      ),
    );
  }
}

/// Pill statistique tonale : fond accent/15 %, valeur accent.
class _StatPill extends StatelessWidget {
  final String label;
  final String value;
  final Color accent;

  const _StatPill({
    required this.label,
    required this.value,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(KaribuRadius.xl),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 14,
              height: 20 / 14,
              color: accent,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              height: 16 / 12,
              fontWeight: FontWeight.w500,
              color: accent.withValues(alpha: 0.85),
            ),
          ),
        ],
      ),
    );
  }
}

class _BeneficiaryCard extends StatelessWidget {
  final Beneficiary beneficiary;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onToggleStatus;
  final VoidCallback onSignature;

  const _BeneficiaryCard({
    required this.beneficiary,
    required this.onEdit,
    required this.onDelete,
    required this.onToggleStatus,
    required this.onSignature,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isActif = beneficiary.status == BeneficiaryStatus.actif;

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              KaribuAvatar(displayName: beneficiary.fullName, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      beneficiary.fullName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        height: 20 / 14,
                        color: scheme.onSurface,
                      ),
                    ),
                    if (beneficiary.telephone.isNotEmpty)
                      Text(
                        beneficiary.telephone,
                        style: TextStyle(
                          fontSize: 12,
                          height: 16 / 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              isActif ? KaribuStatus.actif() : KaribuStatus.inactif(),
            ],
          ),
          if (beneficiary.adresse.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(LucideIcons.mapPin,
                    size: 14, color: scheme.onSurfaceVariant),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    beneficiary.adresse,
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
          if (beneficiary.notes.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              beneficiary.notes,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                height: 16 / 12,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              KaribuIconButton(
                icon: LucideIcons.pencil,
                tooltip: 'Modifier',
                onPressed: onEdit,
              ),
              KaribuIconButton(
                icon: LucideIcons.penLine,
                tooltip: beneficiary.hasSignatureReference
                    ? 'Refaire la signature de référence'
                    : 'Capturer la signature de référence',
                onPressed: onSignature,
              ),
              KaribuIconButton(
                icon: isActif
                    ? LucideIcons.circlePause
                    : LucideIcons.circlePlay,
                tooltip: isActif ? 'Désactiver' : 'Activer',
                color: isActif ? scheme.onSurfaceVariant : scheme.secondary,
                onPressed: onToggleStatus,
              ),
              KaribuIconButton(
                icon: LucideIcons.trash2,
                tooltip: 'Supprimer',
                destructive: true,
                onPressed: onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
