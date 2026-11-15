import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme.dart';
import '../../../core/models/tenant.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/tenant_provider.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/karibu_button.dart';
import '../../../shared/widgets/kpi_card.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/status_badge.dart';

/// Dashboard super-admin — portage mobile de la supervision Web : eyebrow +
/// salutation, 4 KPI tonals, tenants récents et alertes en cartes glass.
/// Section rendue sans Scaffold dans le shell superadmin (IndexedStack sur fond
/// deep water) : widget scrollable, padding horizontal 16.
class SaDashboard extends ConsumerWidget {
  final VoidCallback goTenants;
  const SaDashboard({super.key, required this.goTenants});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashAsync = ref.watch(superAdminDashboardProvider);
    final tenantsAsync = ref.watch(tenantsProvider);

    return dashAsync.when(
      loading: () => const DashboardSkeleton(),
      error: (e, _) => KaribuErrorState(
        message: 'Impossible de charger le tableau de bord. $e',
        onRetry: () => ref.invalidate(superAdminDashboardProvider),
      ),
      data: (dash) {
        // Forme réelle de GET /admin/dashboard : compteurs de tenants sous
        // `tenants`, utilisateurs sous `users`, MRR en chaîne décimale, et
        // plus de liste d'alertes.
        final tenants =
            (dash['tenants'] as Map?)?.cast<String, dynamic>() ?? const {};
        final totalTenants = (tenants['total'] as num?)?.toInt() ?? 0;
        final activeTenants = (tenants['active'] as num?)?.toInt() ?? 0;
        final totalEmployees = (dash['users'] as num?)?.toInt() ?? 0;
        final mrr = num.tryParse('${dash['mrr'] ?? 0}')?.round() ?? 0;
        const alerts = <dynamic>[];

        final scheme = Theme.of(context).colorScheme;
        final displayName =
            ref.watch(authProvider).whenOrNull(data: (s) => s)?.displayName;
        final who = (displayName ?? '').trim();
        final hour = DateTime.now().hour;
        final greeting = (hour >= 18 || hour < 6) ? 'Bonsoir' : 'Bonjour';

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'SUPERVISION PLATEFORME',
              style: TextStyle(
                fontSize: 12,
                height: 16 / 12,
                fontWeight: FontWeight.w500,
                letterSpacing: 2,
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              who.isEmpty ? greeting : '$greeting, $who',
              style: TextStyle(
                fontSize: 28,
                height: 36 / 28,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 16),
            GridView.count(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.35,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                KpiCard(
                  label: 'Tenants',
                  value: '$totalTenants',
                  icon: LucideIcons.building2,
                  tone: KpiTone.primary,
                ),
                KpiCard(
                  label: 'MRR',
                  value: '$mrr €',
                  icon: LucideIcons.trendingUp,
                  tone: KpiTone.secondary,
                ),
                KpiCard(
                  label: 'Employés',
                  value: '$totalEmployees',
                  icon: LucideIcons.badge,
                  tone: KpiTone.tertiary,
                ),
                KpiCard(
                  label: 'Actifs',
                  value: '$activeTenants',
                  icon: LucideIcons.circleCheck,
                  tone: KpiTone.secondary,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '$activeTenants actifs  •  ${totalTenants - activeTenants} en essai/autre',
              style: TextStyle(
                fontSize: 12,
                height: 16 / 12,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            KaribuSectionCard(
              title: const Text('Tenants récents'),
              trailing: TextButton(
                onPressed: goTenants,
                child: const Text('Voir tout'),
              ),
              child: tenantsAsync.when(
                loading: () => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: KaribuSpinner(),
                  ),
                ),
                error: (e, _) => KaribuErrorState(
                  message: '$e',
                  onRetry: () =>
                      ref.read(tenantsProvider.notifier).refresh(),
                ),
                data: (tenants) {
                  final visible = tenants
                      .where((t) => t.status != TenantStatus.cancelled)
                      .take(5)
                      .toList();
                  if (visible.isEmpty) {
                    return const KaribuEmptyState(
                      icon: LucideIcons.building2,
                      title: 'Aucun tenant',
                      message:
                          'Les entreprises créées apparaîtront ici.',
                    );
                  }
                  return Column(
                    children: [
                      for (var i = 0; i < visible.length; i++) ...[
                        _TenantRow(tenant: visible[i]),
                        if (i < visible.length - 1) const SizedBox(height: 10),
                      ],
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            KaribuSectionCard(
              title: const Text('Alertes'),
              child: alerts.isEmpty
                  ? const KaribuEmptyState(
                      icon: LucideIcons.circleCheck,
                      title: 'Aucune alerte',
                      message: 'La plateforme fonctionne normalement.',
                    )
                  : Column(
                      children: [
                        for (var i = 0; i < alerts.length; i++) ...[
                          _AlertTile(
                            title: ((alerts[i] as Map<String, dynamic>?)?['title']
                                    as String?) ??
                                'Alerte',
                            subtitle:
                                ((alerts[i] as Map<String, dynamic>?)?['message']
                                        as String?) ??
                                    '',
                          ),
                          if (i < alerts.length - 1) const SizedBox(height: 10),
                        ],
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// Mapping statut tenant → ton sémantique du design system (identique au Web) :
/// actif = success, essai = info, suspendu = warning, résilié = neutral.
StatusTone tenantStatusTone(TenantStatus status) => switch (status) {
      TenantStatus.active => StatusTone.success,
      TenantStatus.trial => StatusTone.info,
      TenantStatus.suspended => StatusTone.warning,
      TenantStatus.cancelled => StatusTone.neutral,
    };

String tenantStatusLabel(TenantStatus status) => switch (status) {
      TenantStatus.active => 'Actif',
      TenantStatus.trial => 'Essai',
      TenantStatus.suspended => 'Suspendu',
      TenantStatus.cancelled => 'Résilié',
    };

/// Initiales lisibles d'un nom d'entreprise (2 max), pour l'avatar primary/15 %.
String _initials(String name) {
  final words = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return '?';
  if (words.length == 1) {
    return words.first.length <= 2
        ? words.first.toUpperCase()
        : words.first.substring(0, 2).toUpperCase();
  }
  return (words.first[0] + words[1][0]).toUpperCase();
}

class _TenantRow extends StatelessWidget {
  final Tenant tenant;
  const _TenantRow({required this.tenant});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(KaribuRadius.xl),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(KaribuRadius.xl),
            ),
            child: Text(
              _initials(tenant.nom),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: scheme.primary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tenant.nom,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 20 / 14,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
                // Le contact et le compteur d'employés ne sont pas portés par
                // la liste admin (`contactUser` n'est chargé qu'en fiche) :
                // la ligne retombe sur le nom seul plutôt que d'afficher du vide.
                Text(
                  tenant.contact.nom.isNotEmpty
                      ? '${tenant.contact.nom} • ${tenant.employesCount ?? 0} empl.'
                      : tenant.contact.email.isNotEmpty
                          ? tenant.contact.email
                          : tenant.nom,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    height: 14 / 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              StatusBadge(
                label: tenantStatusLabel(tenant.status),
                tone: tenantStatusTone(tenant.status),
              ),
              const SizedBox(height: 2),
              Text(
                '${tenant.mrr} €/mois',
                style: TextStyle(
                  fontSize: 12,
                  height: 16 / 12,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AlertTile extends StatelessWidget {
  final String title;
  final String subtitle;
  const _AlertTile({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.error.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(KaribuRadius.xl),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.circleAlert, color: scheme.error, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    height: 20 / 14,
                    fontWeight: FontWeight.w600,
                    color: scheme.error,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    height: 16 / 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          // Action volontairement stub : aucune navigation d'alerte n'existe côté
          // mobile, le bouton reste visible mais désactivé.
          Tooltip(
            message: 'Bientôt disponible',
            child: KaribuButton(
              label: 'Voir',
              variant: KaribuButtonVariant.glass,
              small: true,
              expanded: false,
              onPressed: null,
              foreground:
                  scheme.onSurfaceVariant.withValues(alpha: 0.5),
              icon: LucideIcons.eye,
            ),
          ),
        ],
      ),
    );
  }
}
