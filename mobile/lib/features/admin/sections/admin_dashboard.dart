import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme.dart';
import '../../../core/providers/admin_dashboard_provider.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/kpi_card.dart';
import '../../../shared/widgets/states.dart';

/// Tableau de bord admin — portage mobile du /dashboard Web : eyebrow +
/// salutation, grille de KPI tonals (icônes en pastille, pas de gradient),
/// activité récente en carte glass. Section rendue sans Scaffold dans le shell
/// admin (IndexedStack sur fond deep water).
class AdminDashboard extends ConsumerWidget {
  const AdminDashboard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminDashboardProvider);

    return async.when(
      loading: () => const DashboardSkeleton(),
      error: (err, _) => KaribuErrorState(
        message: 'Impossible de charger le tableau de bord. $err',
        onRetry: () => ref.invalidate(adminDashboardProvider),
      ),
      data: (data) => _buildBody(context, ref, data),
    );
  }

  Widget _buildBody(
      BuildContext context, WidgetRef ref, Map<String, dynamic> data) {
    final scheme = Theme.of(context).colorScheme;
    // Le dashboard Laravel ne porte pas les quotas du forfait : la grille KPI
    // affiche les compteurs bruts (effectif `employees` = rôle employee).
    final employesCount = (data['employees'] as num?)?.toInt() ?? 0;
    final pointagesAujourdhui =
        (data['pointages_today'] as num?)?.toInt() ?? 0;
    final heuresMois =
        (((data['minutes_this_month'] as num?)?.toInt() ?? 0) / 60).round();
    final alertesTotal = (data['anomalies'] as num?)?.toInt() ?? 0;
    final recentSessions =
        (data['recent_sessions'] as List?)?.cast<Map<String, dynamic>>() ??
            const [];
    final displayName = ref.watch(authProvider).value?.displayName;

    final activityRows = recentSessions.take(6).map(_mapActivity).toList();

    return RefreshIndicator(
      color: scheme.primary,
      onRefresh: () async {
        ref.invalidate(adminDashboardProvider);
        await ref.read(adminDashboardProvider.future);
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Vue globale',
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
            displayName == null || displayName.isEmpty
                ? 'Bonjour'
                : 'Bonjour $displayName',
            style: TextStyle(
              fontSize: 22,
              height: 30 / 22,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 16),
          GridView.count(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.1,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              KpiCard(
                label: 'Employés actifs',
                value: '$employesCount',
                icon: LucideIcons.badge,
                tone: KpiTone.primary,
              ),
              KpiCard(
                label: "Pointages aujourd'hui",
                value: '$pointagesAujourdhui',
                icon: LucideIcons.timer,
                tone: KpiTone.secondary,
              ),
              KpiCard(
                label: 'Heures ce mois',
                value: '${heuresMois}h',
                icon: LucideIcons.clock,
                tone: KpiTone.tertiary,
              ),
              KpiCard(
                label: 'Alertes',
                value: '$alertesTotal',
                icon: LucideIcons.circleAlert,
                tone: KpiTone.error,
              ),
            ],
          ),
          const SizedBox(height: 16),
          KaribuSectionCard(
            title: const Text('Activité récente'),
            child: activityRows.isEmpty
                ? const KaribuEmptyState(
                    icon: LucideIcons.timer,
                    title: 'Aucune activité récente',
                    message: 'Les derniers pointages apparaîtront ici.',
                  )
                : Column(
                    children: [
                      for (final a in activityRows) ...[
                        _ActivityRow(data: a),
                        if (a != activityRows.last) const SizedBox(height: 12),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  _ActivityRowData _mapActivity(Map<String, dynamic> j) {
    // Ligne de `recent_sessions` : {employee, beneficiary, time (HH:MM ou
    // null), status (not_started|in_progress|completed|anomaly), date}.
    final status = (j['status'] as String?) ?? '';
    final employee = (j['employee'] as String?) ?? '';
    final beneficiary = (j['beneficiary'] as String?) ?? '';
    final time = (j['time'] as String?) ?? '';
    final date = (j['date'] as String?) ?? '';

    String action;
    IconData icon;
    _ActivityTone tone;
    switch (status) {
      case 'in_progress':
        action = 'Pointage arrivée';
        icon = LucideIcons.mapPin;
        tone = _ActivityTone.success;
        break;
      case 'completed':
        action = 'Pointage départ';
        icon = LucideIcons.logOut;
        tone = _ActivityTone.info;
        break;
      case 'anomaly':
        action = 'Anomalie';
        icon = LucideIcons.triangleAlert;
        tone = _ActivityTone.warning;
        break;
      case 'not_started':
        action = 'Intervention';
        icon = LucideIcons.info;
        tone = _ActivityTone.neutral;
        break;
      default:
        action = status.isEmpty ? 'Activité' : status;
        icon = LucideIcons.info;
        tone = _ActivityTone.neutral;
    }

    final timeIso =
        time.isNotEmpty && date.isNotEmpty ? '${date}T$time:00' : date;

    return _ActivityRowData(
      action: action,
      user: beneficiary.isNotEmpty ? '$employee • $beneficiary' : employee,
      time: _formatTime(timeIso),
      icon: icon,
      tone: tone,
    );
  }

  String _formatTime(String iso) {
    if (iso.isEmpty) return '';
    try {
      final dt = DateTime.parse(iso).toLocal();
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final dtDay = DateTime(dt.year, dt.month, dt.day);
      final diff = today.difference(dtDay).inDays;
      final hh = DateFormat('HH:mm').format(dt);
      if (diff == 0) return hh;
      if (diff == 1) return 'Hier $hh';
      return '${DateFormat('dd/MM').format(dt)} $hh';
    } catch (_) {
      return iso;
    }
  }
}

/// Ton sémantique d'une ligne d'activité — résolu en couleurs du thème au
/// build (aucune couleur hardcodée).
enum _ActivityTone { success, info, warning, neutral }

class _ActivityRowData {
  final String action;
  final String user;
  final String time;
  final IconData icon;
  final _ActivityTone tone;
  const _ActivityRowData({
    required this.action,
    required this.user,
    required this.time,
    required this.icon,
    required this.tone,
  });
}

class _ActivityRow extends StatelessWidget {
  final _ActivityRowData data;
  const _ActivityRow({required this.data});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;

    final (fg, bg) = switch (data.tone) {
      _ActivityTone.success =>
        (scheme.secondary, scheme.secondary.withValues(alpha: 0.15)),
      _ActivityTone.info =>
        (scheme.primary, scheme.primary.withValues(alpha: 0.15)),
      _ActivityTone.warning =>
        (extras.onWarningContainer, extras.warningContainer),
      _ActivityTone.neutral =>
        (scheme.onSurfaceVariant, scheme.surfaceContainerHighest),
    };

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(KaribuRadius.xl),
          ),
          child: Icon(data.icon, color: fg, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                data.action,
                style: TextStyle(
                  fontSize: 14,
                  height: 20 / 14,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurface,
                ),
              ),
              if (data.user.isNotEmpty)
                Text(
                  data.user,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    height: 16 / 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        if (data.time.isNotEmpty) ...[
          const SizedBox(width: 8),
          Text(
            data.time,
            style: TextStyle(
              fontSize: 11,
              height: 14 / 11,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}
