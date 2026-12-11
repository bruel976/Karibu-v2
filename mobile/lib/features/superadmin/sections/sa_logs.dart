import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/theme.dart';
import '../../../core/api/api_client.dart';
import '../../../core/models/audit_log.dart';
import '../../../core/providers/audit_logs_provider.dart';
import '../../../core/providers/tenant_provider.dart';
import '../../../shared/widgets/app_snackbars.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/karibu_button.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/status_badge.dart';

/// Vocabulaire exact des actions d'audit (slug → libellé court français), par
/// groupe d'affichage du filtre. Un slug inconnu s'affiche tel quel : rien
/// n'est inventé.
const _actionGroups = <(String, List<(String, String)>)>[
  (
    'Authentification',
    [
      ('auth.login_failed', 'Échec de connexion'),
      ('auth.logout', 'Déconnexion'),
      ('auth.password_changed', 'Mot de passe modifié'),
      ('auth.otp_failed', 'Échec de code'),
      ('auth.invitation_accepted', 'Invitation acceptée'),
      ('auth.impersonate', 'Impersonation'),
      ('auth.email_change_requested', "Changement d'email demandé"),
      ('auth.email_changed', 'Email modifié'),
      ('auth.email_change_failed', "Échec changement d'email"),
      ('auth.email_change_cancelled', "Changement d'email annulé"),
    ],
  ),
  (
    'Abonnement',
    [
      ('subscription.plan_changed', 'Forfait modifié'),
      ('subscription.renewed', 'Abonnement renouvelé'),
      ('subscription.suspended', 'Abonnement suspendu'),
      ('subscription.reactivated', 'Abonnement réactivé'),
    ],
  ),
  (
    'Entreprise',
    [
      ('tenant.restored', 'Entreprise restaurée'),
      ('tenant.anonymize', 'Anonymisation demandée'),
      ('tenant.anonymized', 'Entreprise anonymisée'),
    ],
  ),
  (
    'Plateforme',
    [
      ('platform.settings.updated', 'Paramètres modifiés'),
      ('platform.settings.test-email', 'Email de test'),
    ],
  ),
  (
    'RGPD',
    [
      ('gdpr.exported', 'Export RGPD'),
      ('gdpr.anonymized', 'Données anonymisées'),
    ],
  ),
];

const _targetOptions = <(String, String)>[
  ('all', 'Toutes les cibles'),
  ('subscription', 'Abonnement'),
  ('tenant', 'Entreprise'),
  ('tenants', 'Entreprises'),
  ('users', 'Utilisateurs'),
  ('platform_settings', 'Paramètres plateforme'),
];

/// Journal d'audit de la plateforme (super-admin) — filtres serveur
/// (action groupée, cible, période) et pagination, cartes d'événements et
/// feuille de détail chargée à l'ouverture. Section sans Scaffold rendue dans
/// le shell superadmin.
class SaLogs extends ConsumerStatefulWidget {
  const SaLogs({super.key});

  @override
  ConsumerState<SaLogs> createState() => _SaLogsState();
}

class _SaLogsState extends ConsumerState<SaLogs> {
  /// Dernière page connue : les changements de page/filtre passent par un
  /// `AsyncLoading` nu (le contrôleur ne conserve pas la valeur précédente),
  /// donc l'écran garde lui-même la dernière liste pour ne pas clignoter.
  AuditLogsState? _last;

  @override
  Widget build(BuildContext context) {
    final logsAsync = ref.watch(auditLogsProvider);

    // Échec de refetch avec une liste encore affichée : la liste reste visible
    // (voir _last) mais l'erreur remonte en snackbar plutôt que sous silence.
    ref.listen<AsyncValue<AuditLogsState>>(auditLogsProvider, (prev, next) {
      if (next.hasError && _last != null && context.mounted) {
        final e = next.error!;
        final msg = e is ApiError ? e.message : '$e';
        showKaribuSnackBar(
          context,
          message: msg.isNotEmpty ? msg : 'Erreur lors du chargement',
          tone: KaribuSnackBarTone.error,
        );
      }
    });

    final current = logsAsync.value ?? _last;
    if (current != null) _last = current;

    if (current == null) {
      // Premier chargement uniquement : les refetch ultérieurs conservent la
      // dernière liste connue et se signalent par le spinner des filtres.
      return logsAsync.when(
        loading: () => const KaribuLoading(label: 'Chargement des journaux…'),
        error: (e, _) => KaribuErrorState(
          message: 'Impossible de charger les journaux. $e',
          onRetry: () => ref.read(auditLogsProvider.notifier).refresh(),
        ),
        data: (s) => _buildContent(context, s, refreshing: false),
      );
    }
    return _buildContent(context, current, refreshing: logsAsync.isLoading);
  }

  Widget _buildContent(
    BuildContext context,
    AuditLogsState state, {
    required bool refreshing,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final hasFilters =
        state.action != null ||
        state.targetType != null ||
        state.du != null ||
        state.au != null;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _ActionFilterPill(
                label: state.action != null
                    ? _actionLabel(state.action!)
                    : 'Action',
                value: state.action,
                onSelected: (v) => ref
                    .read(auditLogsProvider.notifier)
                    .setFilters(action: v == 'all' ? '' : v),
              ),
              const SizedBox(width: 8),
              _FilterPill(
                icon: LucideIcons.filter,
                label: state.targetType != null
                    ? _targetLabel(state.targetType!)
                    : 'Cible',
                options: _targetOptions,
                value: state.targetType ?? 'all',
                onSelected: (v) => ref
                    .read(auditLogsProvider.notifier)
                    .setFilters(targetType: v == 'all' ? '' : v),
              ),
              const SizedBox(width: 8),
              _DateFilterPill(
                label: _datePillLabel(state.du, 'Du'),
                active: state.du != null,
                onTap: () => _pickDate(isDu: true),
              ),
              const SizedBox(width: 8),
              _DateFilterPill(
                label: _datePillLabel(state.au, 'Au'),
                active: state.au != null,
                onTap: () => _pickDate(isDu: false),
              ),
              if (hasFilters) ...[
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => ref
                      .read(auditLogsProvider.notifier)
                      .setFilters(action: '', targetType: '', du: '', au: ''),
                  child: const Text('Réinitialiser'),
                ),
              ],
              if (refreshing) ...[
                const SizedBox(width: 12),
                const KaribuSpinner(size: 18),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (state.items.isEmpty)
          const KaribuEmptyState(
            icon: LucideIcons.scrollText,
            title: 'Aucun événement',
            message: 'Ajustez vos filtres ou élargissez la période.',
          )
        else ...[
          for (final log in state.items) ...[
            _LogCard(log: log, onOpen: () => _showLogDetail(context, log.id)),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              KaribuButton(
                label: 'Précédent',
                icon: LucideIcons.chevronLeft,
                variant: KaribuButtonVariant.ghost,
                small: true,
                expanded: false,
                onPressed: state.page > 1
                    ? () => ref
                          .read(auditLogsProvider.notifier)
                          .goToPage(state.page - 1)
                    : null,
              ),
              Expanded(
                child: Text(
                  'Page ${state.page} / ${state.lastPage} — '
                  '${state.total} entrées',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    height: 16 / 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              KaribuButton(
                label: 'Suivant',
                icon: LucideIcons.chevronRight,
                variant: KaribuButtonVariant.ghost,
                small: true,
                expanded: false,
                onPressed: state.page < state.lastPage
                    ? () => ref
                          .read(auditLogsProvider.notifier)
                          .goToPage(state.page + 1)
                    : null,
              ),
            ],
          ),
        ],
      ],
    );
  }

  Future<void> _pickDate({required bool isDu}) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now.subtract(const Duration(days: 90)),
      lastDate: now,
      helpText: isDu ? 'Date de début' : 'Date de fin',
    );
    if (picked == null) return;
    final yyyy = picked.year.toString().padLeft(4, '0');
    final mm = picked.month.toString().padLeft(2, '0');
    final dd = picked.day.toString().padLeft(2, '0');
    // Format serveur attendu : 'YYYY-MM-DD HH:mm:ss', bornes inclues du jour
    // civil choisi (début de journée pour `du`, fin pour `au`).
    final formatted = isDu
        ? '$yyyy-$mm-$dd 00:00:00'
        : '$yyyy-$mm-$dd 23:59:59';
    final notifier = ref.read(auditLogsProvider.notifier);
    if (isDu) {
      await notifier.setFilters(du: formatted);
    } else {
      await notifier.setFilters(au: formatted);
    }
  }

  String _datePillLabel(String? raw, String fallback) {
    if (raw == null) return fallback;
    final d = DateTime.tryParse(raw);
    return d == null ? fallback : DateFormat('dd/MM/yyyy').format(d);
  }

  void _showLogDetail(BuildContext context, String logId) {
    final scheme = Theme.of(context).colorScheme;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: scheme.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(KaribuRadius.xl3),
        ),
      ),
      builder: (_) => _LogDetailSheet(logId: logId),
    );
  }
}

String _actionLabel(String slug) {
  for (final (_, items) in _actionGroups) {
    for (final (v, l) in items) {
      if (v == slug) return l;
    }
  }
  return slug;
}

String _targetLabel(String slug) {
  for (final (v, l) in _targetOptions) {
    if (v == slug) return l;
  }
  return slug;
}

String _actorRoleLabel(String? role) => switch (role) {
  'super_admin' => 'Super admin',
  'tenant_admin' => 'Admin',
  'employee' => 'Employé',
  null => '—',
  _ => role,
};

StatusTone _actionTone(String action) => switch (action.split('.').first) {
  'auth' => StatusTone.info,
  'subscription' => StatusTone.success,
  'tenant' => StatusTone.warning,
  'platform' => StatusTone.neutral,
  'gdpr' => StatusTone.outline,
  _ => StatusTone.outline,
};

/// Carte d'événement : libellé court + horodatage, badge du préfixe d'action,
/// acteur et cible, adresse IP en caption.
class _LogCard extends StatelessWidget {
  final AuditLog log;
  final VoidCallback onOpen;

  const _LogCard({required this.log, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final prefix = log.action.split('.').first;
    final actor = log.actorId == null
        ? 'Système'
        : _actorRoleLabel(log.actorRole);
    final targetType = log.targetType;
    final targetId = log.targetId;
    final target = targetType == null
        ? null
        : targetId == null || targetId.isEmpty
        ? targetType
        : '$targetType · ${targetId.length > 8 ? targetId.substring(0, 8) : targetId}';
    final ip = log.ip;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(KaribuRadius.xl2),
        child: GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _actionLabel(log.action),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                        fontSize: 14,
                        height: 20 / 14,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    DateFormat('dd/MM/yyyy HH:mm').format(log.createdAt),
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12,
                      height: 16 / 12,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  StatusBadge(label: prefix, tone: _actionTone(log.action)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      [actor, if (target != null) target].join(' — '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12,
                        height: 16 / 12,
                      ),
                    ),
                  ),
                ],
              ),
              if (ip != null && ip.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'IP : $ip',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                    fontSize: 11,
                    height: 14 / 11,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Feuille de détail d'une entrée d'audit, chargée à l'ouverture
/// (`GET /admin/audit/{id}` porte la relation `actor`).
class _LogDetailSheet extends ConsumerStatefulWidget {
  final String logId;

  const _LogDetailSheet({required this.logId});

  @override
  ConsumerState<_LogDetailSheet> createState() => _LogDetailSheetState();
}

class _LogDetailSheetState extends ConsumerState<_LogDetailSheet> {
  Future<AuditLog>? _future;

  @override
  void initState() {
    super.initState();
    _future = _fetch();
  }

  Future<AuditLog> _fetch() async {
    final api = await ref.read(superAdminApiProvider.future);
    return api.getAuditLog(widget.logId);
  }

  void _retry() => setState(() => _future = _fetch());

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: FutureBuilder<AuditLog>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: KaribuSpinner()),
            );
          }
          if (snap.hasError || !snap.hasData) {
            final e = snap.error;
            final msg = e is ApiError ? e.message : '$e';
            return ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 260),
              child: KaribuErrorState(
                message: 'Impossible de charger l\'entrée. $msg',
                onRetry: _retry,
              ),
            );
          }
          return _LogDetailContent(log: snap.data!);
        },
      ),
    );
  }
}

class _LogDetailContent extends StatelessWidget {
  final AuditLog log;

  const _LogDetailContent({required this.log});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final actor = log.actor;
    final targetType = log.targetType;
    final targetId = log.targetId;

    final rows = <Widget>[
      _DetailRow(
        label: 'Action',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _actionLabel(log.action),
              style: TextStyle(
                fontSize: 14,
                height: 20 / 14,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            Text(
              log.action,
              style: TextStyle(
                fontSize: 12,
                height: 16 / 12,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      _DetailRow(
        label: 'Horodatage',
        value: DateFormat('dd/MM/yyyy HH:mm:ss').format(log.createdAt),
      ),
      _DetailRow(
        label: 'Acteur',
        child: actor == null
            ? Text(
                'Système',
                style: TextStyle(
                  fontSize: 14,
                  height: 20 / 14,
                  color: scheme.onSurface,
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    actor.fullName,
                    style: TextStyle(
                      fontSize: 14,
                      height: 20 / 14,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                  if (actor.email != null && actor.email!.isNotEmpty)
                    Text(
                      actor.email!,
                      style: TextStyle(
                        fontSize: 12,
                        height: 16 / 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  const SizedBox(height: 4),
                  StatusBadge(
                    label: _actorRoleLabel(actor.role),
                    tone: StatusTone.outline,
                  ),
                ],
              ),
      ),
      _DetailRow(label: 'Entreprise', value: log.tenantId ?? '—'),
      _DetailRow(
        label: 'Cible',
        value: targetType == null
            ? '—'
            : targetId == null || targetId.isEmpty
            ? targetType
            : '$targetType · $targetId',
      ),
      _DetailRow(label: 'IP', value: log.ip ?? '—'),
      _DetailRow(label: 'Impersonné par', value: log.impersonatedBy ?? '—'),
      _DetailRow(label: 'ID', value: log.id),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SheetHandle(),
        Text(
          "Détail de l'événement",
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(KaribuRadius.xl),
          ),
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                rows[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String? value;
  final Widget? child;

  const _DetailRow({required this.label, this.value, this.child});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 116,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              height: 16 / 12,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child:
              child ??
              Text(
                value ?? '—',
                style: TextStyle(
                  fontSize: 14,
                  height: 20 / 14,
                  color: scheme.onSurface,
                ),
              ),
        ),
      ],
    );
  }
}

/// Poignée de drag des bottom sheets (surfaceContainerLow, radius xl3).
class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Container(
        width: 40,
        height: 4,
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: scheme.onSurfaceVariant.withValues(alpha: 0.35),
          borderRadius: KaribuRadius.full,
        ),
      ),
    );
  }
}

/// Pill de filtre glass (primary/20 % quand actif) ouvrant un PopupMenu stylé
/// par le thème Karibu.
class _FilterPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final List<(String, String)> options;
  final ValueChanged<String> onSelected;

  const _FilterPill({
    required this.icon,
    required this.label,
    required this.value,
    required this.options,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    final active = value != 'all';

    return PopupMenuButton<String>(
      initialValue: value,
      onSelected: onSelected,
      position: PopupMenuPosition.under,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 44),
      itemBuilder: (_) => [
        for (final (v, l) in options)
          PopupMenuItem(
            value: v,
            height: 48,
            child: Row(
              children: [
                if (v == value) ...[
                  Icon(
                    LucideIcons.circleCheck,
                    size: 18,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 10),
                ],
                Text(l),
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: active ? scheme.primary.withValues(alpha: 0.20) : extras.glass,
          border: Border.all(
            color: active
                ? scheme.primary.withValues(alpha: 0.5)
                : extras.glassBorder,
          ),
          borderRadius: KaribuRadius.full,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: active ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: active ? scheme.primary : scheme.onSurface,
                fontSize: 13,
                height: 18 / 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              LucideIcons.chevronDown,
              size: 14,
              color: active
                  ? scheme.primary
                  : scheme.onSurfaceVariant.withValues(alpha: 0.6),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pill « Action » : même langage que [_FilterPill] mais les entrées sont
/// groupées par en-têtes (Authentification, Abonnement…) et la valeur « Toutes
/// les actions » est passée en `'all'` puis traduite en chaîne vide côté
/// contrôleur (convention de filtre : '' efface, null conserve).
class _ActionFilterPill extends StatelessWidget {
  final String label;
  final String? value;
  final ValueChanged<String> onSelected;

  const _ActionFilterPill({
    required this.label,
    required this.value,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    final active = value != null;

    return PopupMenuButton<String>(
      initialValue: value,
      onSelected: onSelected,
      position: PopupMenuPosition.under,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 44),
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          value: 'all',
          height: 48,
          child: Row(
            children: [
              if (value == null) ...[
                Icon(LucideIcons.circleCheck, size: 18, color: scheme.primary),
                const SizedBox(width: 10),
              ],
              const Text('Toutes les actions'),
            ],
          ),
        ),
        for (final (group, items) in _actionGroups) ...[
          PopupMenuItem<String>(
            enabled: false,
            height: 36,
            child: Text(
              group,
              style: TextStyle(
                fontSize: 12,
                height: 16 / 12,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          for (final (v, l) in items)
            PopupMenuItem<String>(
              value: v,
              height: 44,
              child: Row(
                children: [
                  if (v == value) ...[
                    Icon(
                      LucideIcons.circleCheck,
                      size: 18,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 10),
                  ],
                  Text(l),
                ],
              ),
            ),
        ],
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: active ? scheme.primary.withValues(alpha: 0.20) : extras.glass,
          border: Border.all(
            color: active
                ? scheme.primary.withValues(alpha: 0.5)
                : extras.glassBorder,
          ),
          borderRadius: KaribuRadius.full,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.listFilter,
              size: 15,
              color: active ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: active ? scheme.primary : scheme.onSurface,
                fontSize: 13,
                height: 18 / 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              LucideIcons.chevronDown,
              size: 14,
              color: active
                  ? scheme.primary
                  : scheme.onSurfaceVariant.withValues(alpha: 0.6),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pill « Du » / « Au » : même coquille glass qu'un [_FilterPill] mais ouvre
/// le sélecteur de date natif au lieu d'un menu.
class _DateFilterPill extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _DateFilterPill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;

    return Material(
      color: active ? scheme.primary.withValues(alpha: 0.20) : extras.glass,
      borderRadius: KaribuRadius.full,
      child: InkWell(
        onTap: onTap,
        borderRadius: KaribuRadius.full,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            border: Border.all(
              color: active
                  ? scheme.primary.withValues(alpha: 0.5)
                  : extras.glassBorder,
            ),
            borderRadius: KaribuRadius.full,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.calendarDays,
                size: 15,
                color: active ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: active ? scheme.primary : scheme.onSurface,
                  fontSize: 13,
                  height: 18 / 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                LucideIcons.chevronDown,
                size: 14,
                color: active
                    ? scheme.primary
                    : scheme.onSurfaceVariant.withValues(alpha: 0.6),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
