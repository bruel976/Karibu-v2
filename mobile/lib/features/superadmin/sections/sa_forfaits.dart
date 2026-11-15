import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/models/forfait.dart';
import '../../../core/providers/tenant_provider.dart';
import '../../../shared/widgets/app_snackbars.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/karibu_button.dart';
import '../../../shared/widgets/karibu_fields.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/status_badge.dart';

/// Catalogue des forfaits et options de la plateforme (super-admin) — cartes
/// glass avec pastille déterministe, dialogue de création/édition en champs
/// Karibu. Section sans Scaffold rendue dans le shell superadmin.
class SaForfaits extends ConsumerStatefulWidget {
  const SaForfaits({super.key});

  @override
  ConsumerState<SaForfaits> createState() => _SaForfaitsState();
}

class _SaForfaitsState extends ConsumerState<SaForfaits> {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final forfaitsAsync = ref.watch(platformForfaitsProvider);
    final optionsAsync = ref.watch(platformOptionsListProvider);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Gestion des forfaits',
                style: TextStyle(
                  fontSize: 12,
                  height: 16 / 12,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            KaribuButton(
              label: 'Nouveau forfait',
              icon: LucideIcons.plus,
              expanded: false,
              onPressed: () => _showForfaitDialog(context, ref),
            ),
          ],
        ),
        const SizedBox(height: 12),
        forfaitsAsync.when(
          loading: () => const KaribuLoading(label: 'Chargement du catalogue…'),
          error: (e, _) => KaribuErrorState(
            message: 'Impossible de charger les forfaits. $e',
            onRetry: () => ref.invalidate(platformForfaitsProvider),
          ),
          data: (forfaits) {
            if (forfaits.isEmpty) {
              return const KaribuEmptyState(
                icon: LucideIcons.package,
                title: 'Aucun forfait configuré',
                message:
                    'Créez un premier forfait pour pouvoir y affecter des entreprises.',
              );
            }
            // Tri comme côté serveur : par prix mensuel croissant
            // (`monthly_price` arrive en chaîne décimale).
            final sorted = List<Map<String, dynamic>>.from(forfaits)
              ..sort((a, b) => (num.tryParse('${a['monthly_price'] ?? 0}') ?? 0)
                  .compareTo(num.tryParse('${b['monthly_price'] ?? 0}') ?? 0));
            return Column(
              children: [
                for (var i = 0; i < sorted.length; i++) ...[
                  _ForfaitCard(
                    forfait: sorted[i],
                    onEdit: () => _showForfaitDialog(context, ref,
                        existing: sorted[i]),
                    onDeactivate: () =>
                        _confirmDeactivate(context, ref, sorted[i]),
                  ),
                  if (i < sorted.length - 1) const SizedBox(height: 10),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        KaribuSectionCard(
          title: const Text('Options de la plateforme'),
          child: optionsAsync.when(
            loading: () => const Center(
                child: Padding(
                    padding: EdgeInsets.all(16), child: KaribuSpinner())),
            error: (e, _) => KaribuErrorState(
              message: 'Impossible de charger les options. $e',
              onRetry: () => ref.invalidate(platformOptionsListProvider),
            ),
            data: (options) {
              if (options.isEmpty) {
                return const KaribuEmptyState(
                  icon: LucideIcons.puzzle,
                  title: 'Aucune option',
                  message: 'Les options de la plateforme apparaîtront ici.',
                );
              }
              return Column(
                children: [
                  for (var i = 0; i < options.length; i++) ...[
                    _OptionRow(option: options[i]),
                    if (i < options.length - 1) const SizedBox(height: 8),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _showForfaitDialog(
    BuildContext context,
    WidgetRef ref, {
    Map<String, dynamic>? existing,
  }) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ForfaitFormDialog(existing: existing),
    );
    if (result == null) return;

    try {
      final api = await ref.read(superAdminApiProvider.future);
      if (existing != null) {
        final id = (existing['id'] as String?) ?? '';
        await api.updatePlan(id, result);
      } else {
        await api.createPlan(result);
      }
      ref.invalidate(platformForfaitsProvider);
    } catch (e) {
      if (context.mounted) {
        final msg = e is ApiError ? e.message : '$e';
        showKaribuSnackBar(
          context,
          message:
              msg.isNotEmpty ? msg : 'Erreur lors de l\'enregistrement',
          tone: KaribuSnackBarTone.error,
        );
      }
    }
  }

  Future<void> _confirmDeactivate(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> forfait,
  ) async {
    final scheme = Theme.of(context).colorScheme;
    final nom = (forfait['nom'] as String?) ?? '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Désactiver le forfait ?'),
        content: Text(
            'Le forfait "$nom" ne sera plus proposé aux nouveaux tenants. '
            'Les tenants existants ne sont pas affectés.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: scheme.error),
            child: const Text('Désactiver'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      final api = await ref.read(superAdminApiProvider.future);
      final id = (forfait['id'] as String?) ?? '';
      await api.deactivatePlan(id);
      ref.invalidate(platformForfaitsProvider);
    } catch (e) {
      if (context.mounted) {
        final msg = e is ApiError ? e.message : '$e';
        showKaribuSnackBar(
          context,
          message:
              msg.isNotEmpty ? msg : 'Erreur lors de la désactivation',
          tone: KaribuSnackBarTone.error,
        );
      }
    }
  }
}

class _ForfaitCard extends StatelessWidget {
  final Map<String, dynamic> forfait;
  final VoidCallback onEdit;
  final VoidCallback onDeactivate;

  const _ForfaitCard({
    required this.forfait,
    required this.onEdit,
    required this.onDeactivate,
  });

  /// Couleur dérivée du slug, pas d'un nom comparé à quatre littéraux : tous les
  /// forfaits, y compris ceux créés par un super admin, sont traités pareil et
  /// reçoivent la même couleur dans tous les écrans.
  Color get _color => forfaitColor((forfait['id'] as String?) ?? '');

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final nom = (forfait['name'] as String?) ?? '';
    final id = (forfait['id'] as String?) ?? '';
    // `monthly_price` arrive en chaîne décimale ("29.00").
    final prix = (num.tryParse('${forfait['monthly_price'] ?? 0}') ?? 0).round();
    final actif = (forfait['is_active'] as bool?) ?? true;
    final options = (forfait['options'] as List?)?.cast<String>() ?? const [];
    final description = (forfait['description'] as String?) ?? '';

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: _color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(KaribuRadius.xl),
                ),
                child: Icon(LucideIcons.package, size: 20, color: _color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            nom,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                              height: 22 / 15,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (actif)
                          KaribuStatus.actif()
                        else
                          KaribuStatus.inactif(),
                      ],
                    ),
                    Text(
                      'ID: $id',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 11,
                        height: 14 / 11,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '$prix €',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 18,
                      height: 26 / 18,
                      color: scheme.onSurface,
                    ),
                  ),
                  Text(
                    '/mois',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11,
                      height: 14 / 11,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              // La grille Laravel ne porte plus de quotas ni d'ordre : la carte
              // n'affiche que ce que le catalogue donne réellement.
              if (options.isNotEmpty)
                _InfoChip(
                    icon: LucideIcons.puzzle, label: '${options.length} option(s)'),
            ],
          ),
          if (description.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              description,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12,
                height: 16 / 12,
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
                color: scheme.primary,
                onPressed: onEdit,
              ),
              if (actif)
                KaribuIconButton(
                  icon: LucideIcons.circlePause,
                  tooltip: 'Désactiver',
                  destructive: true,
                  onPressed: onDeactivate,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;
  const _InfoChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.10),
        borderRadius: KaribuRadius.full,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: scheme.onSurfaceVariant),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 11,
              height: 14 / 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  final Map<String, dynamic> option;
  const _OptionRow({required this.option});

  /// Même mapping d'icônes que le Web pour les slugs d'options connus.
  static IconData _iconFor(String slug) => switch (slug) {
        'sms' => LucideIcons.messageSquare,
        'pdf_export' => LucideIcons.download,
        'advanced_reports' => LucideIcons.fileText,
        'geolocation' => LucideIcons.mapPin,
        'api_access' => LucideIcons.key,
        _ => LucideIcons.puzzle,
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final slug = (option['slug'] as String?) ?? (option['id'] as String?) ?? '';
    final label = (option['name'] as String?) ?? '';
    final description = (option['description'] as String?) ?? '';
    final icon = _iconFor(slug);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(KaribuRadius.xl),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(KaribuRadius.lg),
            ),
            child: Icon(icon, size: 18, color: scheme.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    height: 20 / 14,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
                if (description.isNotEmpty)
                  Text(
                    description,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11,
                      height: 14 / 11,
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

class _ForfaitFormDialog extends StatefulWidget {
  final Map<String, dynamic>? existing;

  const _ForfaitFormDialog({this.existing});

  @override
  State<_ForfaitFormDialog> createState() => _ForfaitFormDialogState();
}

class _ForfaitFormDialogState extends State<_ForfaitFormDialog> {
  final _idCtrl = TextEditingController();
  final _nomCtrl = TextEditingController();
  final _prixCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  late bool _actif;

  /// Erreurs de validation manuelle, affichées via `errorText` des
  /// [KaribuTextField] (le design system n'expose pas de validator).
  final _errors = <String, String>{};

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _idCtrl.text = (e?['id'] as String?) ?? '';
    _nomCtrl.text = (e?['name'] as String?) ?? '';
    // `monthly_price` arrive en chaîne décimale ("29.00").
    _prixCtrl.text = (e?['monthly_price'] as num?)?.toString() ??
        (num.tryParse('${e?['monthly_price'] ?? ''}')?.toString()) ??
        '';
    _descCtrl.text = (e?['description'] as String?) ?? '';
    _actif = (e?['is_active'] as bool?) ?? true;
  }

  @override
  void dispose() {
    _idCtrl.dispose();
    _nomCtrl.dispose();
    _prixCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  bool _validate() {
    final errors = <String, String>{};

    if (!_isEditing) {
      final id = _idCtrl.text.trim();
      if (id.isEmpty) {
        errors['id'] = 'Requis';
      } else if (!RegExp(r'^[a-z0-9_-]+$').hasMatch(id)) {
        errors['id'] =
            'Lettres minuscules, chiffres, tirets ou underscores uniquement';
      } else if (id.length < 2) {
        errors['id'] = 'Minimum 2 caractères';
      }
    }
    if (_nomCtrl.text.trim().isEmpty) errors['nom'] = 'Requis';
    if (num.tryParse(_prixCtrl.text.trim().replaceAll(',', '.')) == null) {
      errors['prix'] = 'Nombre requis';
    }

    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
    });
    return errors.isEmpty;
  }

  void _submit() {
    if (!_validate()) return;
    // Clés réelles de PlanController : la grille Laravel ne porte plus de
    // quotas, d'ordre ni d'options inline (les options se gèrent par
    // /plans/{id}/options, non exposé côté mobile).
    final data = <String, dynamic>{
      if (!_isEditing) 'id': _idCtrl.text.trim(),
      'name': _nomCtrl.text.trim(),
      'monthly_price':
          num.parse(_prixCtrl.text.trim().replaceAll(',', '.')),
      'description': _descCtrl.text.trim(),
      if (_isEditing) 'is_active': _actif,
    };
    Navigator.pop(context, data);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _isEditing ? 'Modifier le forfait' : 'Nouveau forfait',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 16),
              KaribuTextField(
                controller: _idCtrl,
                enabled: !_isEditing,
                label: 'Identifiant *',
                hint: 'ex : starter, pro, business',
                helper: 'Minuscules, chiffres, tirets uniquement',
                errorText: _errors['id'],
                icon: LucideIcons.tag,
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                controller: _nomCtrl,
                label: 'Nom *',
                errorText: _errors['nom'],
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                controller: _prixCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                label: 'Prix mensuel (€) *',
                errorText: _errors['prix'],
              ),
              const SizedBox(height: 12),
              KaribuTextField(
                controller: _descCtrl,
                maxLines: 2,
                label: 'Description',
              ),
              if (_isEditing) ...[
                const SizedBox(height: 12),
                SwitchListTile(
                  title: const Text('Actif'),
                  value: _actif,
                  onChanged: (v) => setState(() => _actif = v),
                  contentPadding: EdgeInsets.zero,
                ),
              ],
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  KaribuButton(
                    label: 'Annuler',
                    variant: KaribuButtonVariant.glass,
                    expanded: false,
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 8),
                  KaribuButton(
                    label: _isEditing ? 'Enregistrer' : 'Créer',
                    expanded: false,
                    onPressed: _submit,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
