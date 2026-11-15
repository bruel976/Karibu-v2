import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme.dart';
import '../../../core/models/forfait.dart';
import '../../../core/providers/tenant_provider.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/kpi_card.dart';
import '../../../shared/widgets/states.dart';

/// Analytics super-admin — barres MRR (dégradé primary→tertiary sur pistes
/// neutres), répartition par forfait (pastilles déterministes) et KpiTile de
/// croissance. Section sans Scaffold rendue dans le shell superadmin.
class SaAnalytics extends ConsumerWidget {
  const SaAnalytics({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mrrAsync = ref.watch(mrrSeriesProvider);
    final distAsync = ref.watch(forfaitDistributionProvider);
    final dashAsync = ref.watch(superAdminDashboardProvider);
    final scheme = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Statistiques et tendances',
          style: TextStyle(
            fontSize: 12,
            height: 16 / 12,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        KaribuSectionCard(
          title: const Text('Évolution du MRR'),
          child: mrrAsync.when(
            loading: () => const Center(
                child: Padding(
                    padding: EdgeInsets.all(16), child: KaribuSpinner())),
            error: (e, _) => KaribuErrorState(
              message: '$e',
              onRetry: () => ref.invalidate(mrrSeriesProvider),
            ),
            data: (series) {
              if (series.isEmpty) {
                return const KaribuEmptyState(
                  icon: LucideIcons.trendingUp,
                  title: 'Aucune donnée',
                  message: 'L\'évolution du MRR apparaîtra ici.',
                );
              }
              final maxMrr = series.fold<double>(
                      0,
                      (a, s) =>
                          a > ((s['mrr'] as num?)?.toDouble() ?? 0)
                              ? a
                              : ((s['mrr'] as num?)?.toDouble() ?? 0)) *
                  1.2;
              final safeMax = maxMrr > 0 ? maxMrr : 1.0;
              return Column(
                children: [
                  for (var i = 0; i < series.length; i++) ...[
                    _MrrBar(
                      mois: (series[i]['mois'] as String?) ?? '',
                      mrr: (series[i]['mrr'] as num?)?.toInt() ?? 0,
                      maxMrr: safeMax,
                      previous:
                          i > 0 ? (series[i - 1]['mrr'] as num?)?.toInt() : null,
                    ),
                    if (i < series.length - 1) const SizedBox(height: 8),
                  ],
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        KaribuSectionCard(
          title: const Text('Répartition par forfait'),
          child: distAsync.when(
            loading: () => const Center(
                child: Padding(
                    padding: EdgeInsets.all(16), child: KaribuSpinner())),
            error: (e, _) => KaribuErrorState(
              message: '$e',
              onRetry: () => ref.invalidate(forfaitDistributionProvider),
            ),
            data: (distribution) {
              if (distribution.isEmpty) {
                return const KaribuEmptyState(
                  icon: LucideIcons.package,
                  title: 'Aucune donnée',
                  message: 'La répartition des forfaits apparaîtra ici.',
                );
              }
              final total = distribution.fold<int>(
                  0, (a, d) => a + ((d['count'] as num?)?.toInt() ?? 0));
              return Column(
                children: [
                  for (var i = 0; i < distribution.length; i++) ...[
                    _DistributionRow(
                      forfait: (distribution[i]['forfait'] as String?) ?? '',
                      label: (distribution[i]['label'] as String?) ?? '',
                      count: (distribution[i]['count'] as num?)?.toInt() ?? 0,
                      mrr: (distribution[i]['mrr'] as num?)?.toInt() ?? 0,
                      total: total,
                    ),
                    if (i < distribution.length - 1) const SizedBox(height: 8),
                  ],
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        KaribuSectionCard(
          title: const Text('Croissance des entreprises'),
          child: dashAsync.when(
            loading: () => const Center(
                child: Padding(
                    padding: EdgeInsets.all(16), child: KaribuSpinner())),
            error: (e, _) => KaribuErrorState(
              message: '$e',
              onRetry: () => ref.invalidate(superAdminDashboardProvider),
            ),
            data: (dash) {
              // Forme réelle de GET /admin/dashboard (voir sa_dashboard).
              final tenants =
                  (dash['tenants'] as Map?)?.cast<String, dynamic>() ?? const {};
              final totalTenants = (tenants['total'] as num?)?.toInt() ?? 0;
              final activeTenants = (tenants['active'] as num?)?.toInt() ?? 0;
              final totalEmployees = (dash['users'] as num?)?.toInt() ?? 0;
              final mrr = num.tryParse('${dash['mrr'] ?? 0}')?.round() ?? 0;
              return GridView.count(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  KpiTile(
                    label: 'Total tenants',
                    value: '$totalTenants',
                    icon: LucideIcons.building2,
                    tone: KpiTone.primary,
                  ),
                  KpiTile(
                    label: 'Actifs',
                    value: '$activeTenants',
                    icon: LucideIcons.circleCheck,
                    tone: KpiTone.secondary,
                  ),
                  KpiTile(
                    label: 'Employés',
                    value: '$totalEmployees',
                    icon: LucideIcons.users,
                    tone: KpiTone.tertiary,
                  ),
                  KpiTile(
                    label: 'MRR',
                    value: '$mrr €',
                    icon: LucideIcons.trendingUp,
                    tone: KpiTone.primary,
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _MrrBar extends StatelessWidget {
  final String mois;
  final int mrr;
  final double maxMrr;
  final int? previous;
  const _MrrBar({
    required this.mois,
    required this.mrr,
    required this.maxMrr,
    required this.previous,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pct = (mrr / maxMrr).clamp(0.0, 1.0);
    final growth = previous == null || previous == 0
        ? null
        : ((mrr - previous!) / previous! * 100);
    final up = growth != null && growth >= 0;

    return Row(
      children: [
        SizedBox(
          width: 74,
          child: Text(
            mois,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 12,
              height: 16 / 12,
            ),
          ),
        ),
        Expanded(
          child: Container(
            height: 30,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: KaribuRadius.full,
            ),
            child: FractionallySizedBox(
              widthFactor: pct,
              alignment: Alignment.centerLeft,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [scheme.primary, scheme.tertiary],
                  ),
                  borderRadius: KaribuRadius.full,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                alignment: Alignment.centerLeft,
                child: Text(
                  '$mrr €',
                  maxLines: 1,
                  style: TextStyle(
                    color: scheme.onPrimary,
                    fontSize: 11,
                    height: 14 / 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (growth != null) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: (up ? scheme.secondary : scheme.error)
                  .withValues(alpha: 0.15),
              borderRadius: KaribuRadius.full,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  up ? LucideIcons.trendingUp : LucideIcons.trendingDown,
                  size: 11,
                  color: up ? scheme.secondary : scheme.error,
                ),
                const SizedBox(width: 4),
                Text(
                  '${up ? '+' : ''}${growth.toStringAsFixed(1)}%',
                  style: TextStyle(
                    color: up ? scheme.secondary : scheme.error,
                    fontSize: 11,
                    height: 14 / 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _DistributionRow extends StatelessWidget {
  /// Slug du forfait (clé de la distribution).
  final String forfait;

  /// Libellé renvoyé par l'API (`label`), qui vaut le slug pour un forfait
  /// disparu du catalogue. Affiché tel quel : aucun nom n'est deviné.
  final String label;

  final int count;
  final int mrr;
  final int total;
  const _DistributionRow({
    required this.forfait,
    required this.label,
    required this.count,
    required this.mrr,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    final color = forfaitColor(forfait);
    final pct = total == 0 ? 0.0 : count / total;

    return Row(
      children: [
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: extras.glass,
              borderRadius: KaribuRadius.full,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration:
                      BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label.isNotEmpty ? label : forfaitFallbackLabel(forfait),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 12,
                      height: 16 / 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            height: 18,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: KaribuRadius.full,
            ),
            child: FractionallySizedBox(
              widthFactor: pct,
              alignment: Alignment.centerLeft,
              child: Container(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: KaribuRadius.full,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 24,
          child: Text(
            '$count',
            textAlign: TextAlign.right,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 12,
              height: 16 / 12,
            ),
          ),
        ),
        const SizedBox(width: 6),
        SizedBox(
          width: 52,
          child: Text(
            '$mrr €',
            textAlign: TextAlign.right,
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: 12,
              height: 16 / 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
