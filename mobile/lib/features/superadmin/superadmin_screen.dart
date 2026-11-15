import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/providers/auth_provider.dart';
import '../../core/providers/audit_logs_provider.dart';
import '../../core/providers/tenant_provider.dart';
import '../../core/providers/users_provider.dart';
import '../../shared/widgets/app_snackbars.dart';
import '../../shared/widgets/bottom_nav.dart';
import '../../shared/widgets/confirm_logout.dart';
import '../../shared/widgets/nav_shell.dart';
import 'sections/sa_analytics.dart';
import 'sections/sa_dashboard.dart';
import 'sections/sa_forfaits.dart';
import 'sections/sa_logs.dart';
import 'sections/sa_profile.dart';
import 'sections/sa_settings.dart';
import 'sections/sa_tenants.dart';
import 'sections/sa_users.dart';

/// Espace super-admin : même coquille mobile que l'espace tenant (header pill
/// + barre de navigation inférieure + feuille « Plus »), alignée sur le rail
/// du Web (Dashboard, Entreprises, Forfaits, Analytics + secondaire).
class SuperAdminScreen extends ConsumerStatefulWidget {
  const SuperAdminScreen({super.key});

  @override
  ConsumerState<SuperAdminScreen> createState() => _SuperAdminScreenState();
}

class _SuperAdminScreenState extends ConsumerState<SuperAdminScreen> {
  String _activeId = 'dashboard';

  static const _primaryIds = ['dashboard', 'tenants', 'forfaits', 'analytics'];

  // Les sections secondaires (barre « Plus ») : même ordre que la stack.
  static const _secondaryIds = ['users', 'logs', 'settings', 'profile'];

  static const _titles = {
    'dashboard': 'Supervision plateforme',
    'tenants': 'Entreprises',
    'forfaits': 'Forfaits',
    'analytics': 'Analytics',
    'users': 'Utilisateurs',
    'logs': 'Journaux',
    'settings': 'Paramètres',
    'profile': 'Profil',
  };

  Widget _sectionFor(String id) => switch (id) {
    'dashboard' => SaDashboard(goTenants: () => _selectSection('tenants')),
    'tenants' => const SaTenants(),
    'analytics' => const SaAnalytics(),
    'users' => const SaUsers(),
    'logs' => const SaLogs(),
    'settings' => const SaSettings(),
    'profile' => const SaProfile(),
    _ => const SaForfaits(),
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _refreshSection(_activeId);
    });
  }

  void _selectSection(String id) {
    setState(() => _activeId = id);
    _refreshSection(id);
  }

  void _refreshSection(String id) {
    switch (id) {
      case 'dashboard':
        ref.invalidate(superAdminDashboardProvider);
        ref.read(tenantsProvider.notifier).refresh();
        break;
      case 'tenants':
        ref.read(tenantsProvider.notifier).refresh();
        break;
      case 'analytics':
        ref.invalidate(mrrSeriesProvider);
        ref.invalidate(forfaitDistributionProvider);
        ref.invalidate(superAdminDashboardProvider);
        break;
      case 'users':
        ref.invalidate(usersProvider);
        break;
      case 'logs':
        ref.invalidate(auditLogsProvider);
        break;
      case 'forfaits':
        ref.invalidate(platformForfaitsProvider);
        ref.invalidate(platformOptionsListProvider);
        break;
      case 'settings':
        ref.invalidate(platformSettingsProvider);
        break;
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider).whenOrNull(data: (s) => s);
    final primaryIndex = _primaryIds.contains(_activeId)
        ? _primaryIds.indexOf(_activeId)
        : -1;

    return KaribuNavScaffold(
      title: _titles[_activeId] ?? 'Karibu Dagoni',
      destinations: const [
        KaribuNavDestination(
          id: 'dashboard',
          label: 'Accueil',
          icon: LucideIcons.layoutDashboard,
        ),
        KaribuNavDestination(
          id: 'tenants',
          label: 'Entreprises',
          icon: LucideIcons.building2,
        ),
        KaribuNavDestination(
          id: 'forfaits',
          label: 'Forfaits',
          icon: LucideIcons.package,
        ),
        KaribuNavDestination(
          id: 'analytics',
          label: 'Analytics',
          icon: LucideIcons.trendingUp,
        ),
      ],
      selectedIndex: primaryIndex,
      onDestinationTap: (i) => _selectSection(_primaryIds[i]),
      moreDestinations: const [
        KaribuNavDestination(
          id: 'users',
          label: 'Utilisateurs',
          icon: LucideIcons.users,
        ),
        KaribuNavDestination(
          id: 'logs',
          label: 'Journaux',
          icon: LucideIcons.scrollText,
        ),
        KaribuNavDestination(
          id: 'settings',
          label: 'Paramètres',
          icon: LucideIcons.settings,
        ),
      ],
      activeId: _activeId,
      onMoreSelect: _selectSection,
      displayName: auth?.displayName,
      roleLabel: 'Super Admin',
      onLogout: () async {
        if (await confirmLogout(context)) {
          ref.read(authProvider.notifier).logout();
        }
      },
      onProfile: () => _selectSection('profile'),
      onRefresh: () {
        _refreshSection(_activeId);
        showKaribuSnackBar(context, message: 'Synchronisation…');
      },
      body: IndexedStack(
        index: _stackIndex(),
        children: [
          for (final id in [..._primaryIds, ..._secondaryIds]) _sectionFor(id),
        ],
      ),
    );
  }

  int _stackIndex() {
    final ids = [..._primaryIds, ..._secondaryIds];
    return ids.indexOf(_activeId).clamp(0, ids.length - 1);
  }
}
