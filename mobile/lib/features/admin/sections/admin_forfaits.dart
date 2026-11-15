import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme.dart';
import '../../../core/api/admin_api.dart';
import '../../../core/providers/tenant_options_provider.dart';
import '../../../core/api/api_providers.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/info_banner.dart';
import '../../../shared/widgets/karibu_button.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/status_badge.dart';

/// Provider that fetches subscription data from the API.
final _subscriptionProvider = FutureProvider.autoDispose<MySubscription>((ref) async {
  final api = await ref.watch(adminApiProvider.future);
  return api.getMySubscription();
});

class AdminForfaitsSection extends ConsumerWidget {
  const AdminForfaitsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const [
        AdminForfaitsContent(
          showIntro: true,
          includeOuterSpacing: false,
        ),
      ],
    );
  }
}

class AdminForfaitsContent extends ConsumerWidget {
  final bool showIntro;
  final bool includeOuterSpacing;

  const AdminForfaitsContent({
    super.key,
    this.showIntro = false,
    this.includeOuterSpacing = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final subAsync = ref.watch(_subscriptionProvider);
    final optionsAsync = ref.watch(tenantOptionsProvider);

    return subAsync.when(
      loading: () => const KaribuLoading(label: 'Chargement de l’abonnement…'),
      error: (e, _) => KaribuErrorState(
        message: 'Impossible de charger l’abonnement. $e',
        onRetry: () => ref.invalidate(_subscriptionProvider),
      ),
      data: (sub) {
        final current = sub.currentForfait;
        final daysLeft = sub.dateExpiration.isNotEmpty
            ? DateTime.tryParse(sub.dateExpiration)
                ?.difference(DateTime.now())
                .inDays
            : null;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showIntro) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Gérez votre abonnement',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ),
                  if (current != null)
                    StatusBadge(
                      label: 'Actuel : ${current.nom}',
                      tone: StatusTone.success,
                    ),
                ],
              ),
              SizedBox(height: includeOuterSpacing ? 14 : 0),
            ] else ...[
              Text(
                'Abonnement et options du forfait',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 12),
            ],
            if (!showIntro) ...[
              if (current != null)
                StatusBadge(
                  label: 'Actuel : ${current.nom}',
                  tone: StatusTone.success,
                ),
              const SizedBox(height: 14),
            ],

            // Current forfait hero card
            if (current != null)
              _ForfaitGlassCard(
                borderColor: scheme.primary.withValues(alpha: 0.30),
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Forfait ${current.nom}',
                                style:
                                    Theme.of(context).textTheme.labelMedium,
                              ),
                              const SizedBox(height: 4),
                              Text.rich(
                                TextSpan(children: [
                                  TextSpan(
                                    text: '${current.prix}€',
                                    style: TextStyle(
                                      color: scheme.primary,
                                      fontSize: 28,
                                      height: 36 / 28,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  TextSpan(
                                    text: '/mois',
                                    style:
                                        Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ]),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          width: 64,
                          height: 64,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(alpha: 0.15),
                            borderRadius:
                                BorderRadius.circular(KaribuRadius.xl2),
                          ),
                          child: Icon(
                            LucideIcons.package,
                            color: scheme.primary,
                            size: 30,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // La grille Laravel ne porte plus de quotas : les chips
                    // n'apparaissent que si un quota est connu.
                    if (current.maxEmployes > 0 || current.admins > 0)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (current.maxEmployes > 0)
                            _tonalChip(
                              context,
                              icon: LucideIcons.users,
                              label: 'Max ${current.maxEmployes} salariés',
                            ),
                          if (current.admins > 0)
                            _tonalChip(
                              context,
                              icon: LucideIcons.badge,
                              label: current.admins >= 999
                                  ? 'Admins illimités'
                                  : '${current.admins} admins',
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 14),

            // Subscription info (dates)
            GlassCard(
              child: Column(
                children: [
                  if (sub.dateDebut != null)
                    _infoRow(context, 'Début', _fmtDate(sub.dateDebut!)),
                  _infoRow(
                    context,
                    'Expiration',
                    _fmtDate(sub.dateExpiration),
                  ),
                  if (daysLeft != null && daysLeft <= 30) ...[
                    const SizedBox(height: 8),
                    InfoBanner(
                      message: daysLeft <= 0
                          ? 'Abonnement expiré'
                          : 'Votre forfait expire dans $daysLeft jour(s)',
                      tone: daysLeft <= 7
                          ? InfoBannerTone.error
                          : InfoBannerTone.warning,
                      autoDismiss: false,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Comparison
            Text(
              'Comparer les forfaits',
              style: TextStyle(
                fontSize: 18,
                height: 26 / 18,
                fontWeight: FontWeight.w500,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 10),
            for (final f in sub.forfaits) ...[
              _ApiForfaitCard(forfait: f),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 6),

            // Option toggles
            KaribuSectionCard(
              title: const Text('Options du forfait'),
              child: optionsAsync.when(
                loading: () => const Center(child: KaribuSpinner()),
                error: (e, _) => KaribuErrorState(
                  message: 'Impossible de charger les options. $e',
                  onRetry: () => ref.invalidate(tenantOptionsProvider),
                ),
                data: (options) => options.isEmpty
                    ? const KaribuEmptyState(
                        icon: LucideIcons.package,
                        title: 'Aucune option disponible',
                      )
                    : Column(
                        children: [
                          for (final o in options) ...[
                            _OptionToggleRow(
                              option: o,
                              onToggle: (enabled) {
                                ref
                                    .read(tenantOptionsProvider.notifier)
                                    .toggle(o.slug, enabled);
                              },
                            ),
                            if (o != options.last)
                              const SizedBox(height: 10),
                          ],
                        ],
                      ),
              ),
            ),
          ],
        );
      },
    );
  }

  String _fmtDate(String d) {
    try {
      return DateFormat('dd/MM/yyyy').format(DateTime.parse(d));
    } catch (_) {
      return d;
    }
  }

  Widget _infoRow(BuildContext context, String label, String value) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          Text(
            value,
            style: TextStyle(
              color: scheme.onSurface,
              fontWeight: FontWeight.w600,
              fontSize: 13,
              height: 18 / 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tonalChip(
    BuildContext context, {
    required IconData icon,
    required String label,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: KaribuRadius.full,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: scheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 12,
              height: 16 / 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// Carte glass du design system avec liseré paramétrable (bord primary pour
/// le forfait courant), sinon identique à [GlassCard].
class _ForfaitGlassCard extends StatelessWidget {
  const _ForfaitGlassCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    final base = scheme.surfaceContainerLowest;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0.0, 0.48, 1.0],
          colors: [
            Color.lerp(base, extras.washTop, 1)!,
            Color.lerp(base, extras.washMiddle, 1)!,
            Color.lerp(base, extras.washBottom, 1)!,
          ],
        ),
        borderRadius: KaribuRadius.rXl2,
        border: Border.fromBorderSide(
          BorderSide(
            color: borderColor ?? extras.glassEdge,
            width: borderColor != null ? 1.5 : 1,
          ),
        ),
        boxShadow: KaribuShadows.card(scheme.brightness),
      ),
      child: child,
    );
  }
}

class _ApiForfaitCard extends StatelessWidget {
  final ForfaitComparison forfait;
  const _ApiForfaitCard({required this.forfait});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return _ForfaitGlassCard(
      borderColor:
          forfait.isCurrent ? scheme.primary.withValues(alpha: 0.30) : null,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            forfait.nom,
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (forfait.isCurrent) ...[
                          const SizedBox(width: 8),
                          const StatusBadge(
                            label: 'Actuel',
                            tone: StatusTone.success,
                          ),
                        ],
                      ],
                    ),
                    if (forfait.description.isNotEmpty)
                      Text(
                        forfait.description,
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                  ],
                ),
              ),
              Text(
                forfait.prix > 0 ? '${forfait.prix}€/mois' : 'Sur devis',
                style: TextStyle(
                  fontSize: 16,
                  height: 22 / 16,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (forfait.maxEmployes > 0)
            _featureLine(
              context,
              'Max ${forfait.maxEmployes} salariés',
            ),
          if (forfait.admins > 0)
            _featureLine(
              context,
              forfait.admins >= 999
                  ? 'Admins illimités'
                  : '${forfait.admins} admin(s)',
            ),
          if (forfait.options.isNotEmpty) ...[
            const SizedBox(height: 8),
            Divider(
              height: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.2),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final o in forfait.options)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(KaribuRadius.sm),
                    ),
                    child: Text(
                      o.label,
                      style: TextStyle(
                        fontSize: 11,
                        height: 14 / 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          if (forfait.isCurrent)
            const KaribuButton(
              label: 'Forfait actuel',
              variant: KaribuButtonVariant.glass,
              onPressed: null,
            )
          else
            Tooltip(
              message: 'Contactez le support pour changer de forfait',
              child: const KaribuButton(
                label: 'Choisir',
                variant: KaribuButtonVariant.glass,
                onPressed: null,
              ),
            ),
        ],
      ),
    );
  }

  Widget _featureLine(BuildContext context, String label) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Icon(LucideIcons.circleCheck, size: 14, color: scheme.secondary),
          const SizedBox(width: 6),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

/// Tons des pastilles d'options (mapping statut du design system).
enum _OptionTone { info, success, error, warning, tertiary, neutral }

class _OptionToggleRow extends StatelessWidget {
  final TenantOption option;
  final ValueChanged<bool> onToggle;
  const _OptionToggleRow({required this.option, required this.onToggle});

  static const _iconMap = <String, (IconData, _OptionTone)>{
    'sms': (LucideIcons.messageSquare, _OptionTone.info),
    'advanced_reports': (LucideIcons.fileText, _OptionTone.success),
    'pdf_export': (LucideIcons.download, _OptionTone.error),
    'geolocation': (LucideIcons.mapPin, _OptionTone.warning),
    'api_access': (LucideIcons.key, _OptionTone.tertiary),
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    final (icon, tone) =
        _iconMap[option.slug] ?? (LucideIcons.puzzle, _OptionTone.neutral);

    final (fg, bg) = switch (tone) {
      _OptionTone.info => (
          scheme.primary,
          scheme.primary.withValues(alpha: 0.15),
        ),
      _OptionTone.success => (
          scheme.secondary,
          scheme.secondary.withValues(alpha: 0.15),
        ),
      _OptionTone.error => (
          scheme.error,
          scheme.error.withValues(alpha: 0.15),
        ),
      _OptionTone.warning => (extras.onWarningContainer, extras.warningContainer),
      _OptionTone.tertiary => (
          scheme.tertiary,
          scheme.tertiary.withValues(alpha: 0.15),
        ),
      _OptionTone.neutral => (
          scheme.onSurfaceVariant,
          scheme.surfaceContainerHighest,
        ),
    };

    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(KaribuRadius.xl),
          ),
          child: Icon(icon, color: fg, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                option.label,
                style: Theme.of(context)
                    .textTheme
                    .labelLarge
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              Text(
                option.description,
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ],
          ),
        ),
        Switch(
          value: option.enabled,
          onChanged: onToggle,
        ),
      ],
    );
  }
}
