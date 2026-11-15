import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/admin_api.dart';
import '../../core/providers/admin_dashboard_provider.dart';
import '../../core/providers/admin_pointages_provider.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/providers/beneficiary_provider.dart';
import '../../core/providers/employee_provider.dart';
import '../../core/providers/team_provider.dart';
import '../../core/providers/tenant_options_provider.dart';
import '../../core/providers/tenant_settings_provider.dart';
import '../../shared/widgets/app_snackbars.dart';
import '../../shared/widgets/bottom_nav.dart';
import '../../shared/widgets/confirm_logout.dart';
import '../../shared/widgets/nav_shell.dart';
import 'sections/admin_beneficiaires.dart';
import 'sections/admin_dashboard.dart';
import 'sections/admin_employes.dart';
import 'sections/admin_parametres.dart';
import 'sections/admin_pointages.dart';
import 'sections/admin_profile.dart';
import 'sections/admin_rapports.dart';
import 'sections/admin_team.dart';

/// Espace tenant : shell mobile transposé du layout Web — header pill, barre
/// de navigation inférieure (Accueil, Pointages, Employés, Bénéficiaires) et
/// feuille « Plus » pour la navigation secondaire (équipe, rapports,
/// paramètres, profil) à la place de l'ancien drawer.
class AdminScreen extends ConsumerStatefulWidget {
  const AdminScreen({super.key});

  @override
  ConsumerState<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends ConsumerState<AdminScreen> {
  String _activeId = 'dashboard';

  static const _primaryIds = ['dashboard', 'pointages', 'employes', 'beneficiaires'];

  static const _titles = {
    'dashboard': 'Tableau de bord',
    'pointages': 'Pointages',
    'employes': 'Employés',
    'beneficiaires': 'Bénéficiaires',
    'team': 'Équipe de gestion',
    'rapports': 'Rapports',
    'settings': 'Paramètres',
    'profile': 'Profil',
  };

  List<({String id, String label, IconData icon, String? requiredOption, bool tenantAdminOnly})>
      _visibleSecondary(List<TenantOption>? options, String? remoteRole) {
    return [
      (
        id: 'team',
        label: 'Équipe de gestion',
        icon: LucideIcons.shieldCheck,
        requiredOption: null,
        tenantAdminOnly: true,
      ),
      (
        id: 'rapports',
        label: 'Rapports',
        icon: LucideIcons.fileText,
        requiredOption: 'pdf_export',
        tenantAdminOnly: false,
      ),
      (
        id: 'settings',
        label: 'Paramètres',
        icon: LucideIcons.settings,
        requiredOption: null,
        tenantAdminOnly: false,
      ),
    ].where((d) {
      if (d.tenantAdminOnly && remoteRole != 'tenant_admin') return false;
      if (d.requiredOption == null) return true;
      if (d.id == 'rapports') {
        return hasOption(options, 'pdf_export') ||
            hasOption(options, 'advanced_reports');
      }
      return hasOption(options, d.requiredOption!);
    }).toList();
  }

  Widget _sectionFor(String id) => switch (id) {
        'dashboard' => const AdminDashboard(),
        'pointages' => const AdminPointagesSection(),
        'employes' => const AdminEmployesSection(),
        'beneficiaires' => const AdminBeneficiairesSection(),
        'team' => const AdminTeamSection(),
        'rapports' => const AdminRapportsSection(),
        'profile' => const AdminProfileSection(),
        _ => const AdminParametresSection(),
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
        ref.invalidate(adminDashboardProvider);
        break;
      case 'pointages':
        ref.invalidate(adminPointagesProvider);
        break;
      case 'employes':
        ref.read(employeesProvider.notifier).refresh();
        break;
      case 'beneficiaires':
        ref.read(beneficiariesProvider.notifier).refresh();
        break;
      case 'settings':
        ref.invalidate(tenantSettingsProvider);
        ref.invalidate(tenantOptionsProvider);
        break;
      case 'team':
        ref.invalidate(teamProvider);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = ref.watch(tenantOptionsProvider).value;
    final auth = ref.watch(authProvider).whenOrNull(data: (s) => s);
    final secondary = _visibleSecondary(options, auth?.remoteRole);

    // Si la section active (secondaire) n'est plus visible, retour à l'accueil.
    final secondaryVisible = secondary.any((d) => d.id == _activeId);
    final effectiveId =
        (_primaryIds.contains(_activeId) || secondaryVisible || _activeId == 'profile')
            ? _activeId
            : 'dashboard';

    final primaryIndex = _primaryIds.contains(effectiveId) ? _primaryIds.indexOf(effectiveId) : -1;

    return KaribuNavScaffold(
      title: _titles[effectiveId] ?? 'Karibu Dagoni',
      destinations: const [
        KaribuNavDestination(id: 'dashboard', label: 'Accueil', icon: LucideIcons.layoutDashboard),
        KaribuNavDestination(id: 'pointages', label: 'Pointages', icon: LucideIcons.timer),
        KaribuNavDestination(id: 'employes', label: 'Employés', icon: LucideIcons.badge),
        KaribuNavDestination(id: 'beneficiaires', label: 'Bénéficiaires', icon: LucideIcons.heartHandshake),
      ],
      selectedIndex: primaryIndex,
      onDestinationTap: (i) => _selectSection(_primaryIds[i]),
      moreDestinations: [for (final d in secondary) KaribuNavDestination(id: d.id, label: d.label, icon: d.icon)],
      activeId: effectiveId,
      onMoreSelect: _selectSection,
      displayName: auth?.displayName,
      roleLabel: _roleLabel(auth?.remoteRole),
      onLogout: () async {
        if (await confirmLogout(context)) {
          ref.read(authProvider.notifier).logout();
        }
      },
      onProfile: () => _selectSection('profile'),
      onRefresh: () {
        _refreshSection(effectiveId);
        showKaribuSnackBar(context, message: 'Synchronisation…');
      },
      body: IndexedStack(
        index: _stackIndex(effectiveId, secondary),
        children: [
          for (final id in [..._primaryIds, ...[for (final d in secondary) d.id], 'profile'])
            _sectionFor(id),
        ],
      ),
    );
  }

  /// Index de l'IndexedStack recomposé quand les sections visibles changent.
  int _stackIndex(String id, List<({String id, String label, IconData icon, String? requiredOption, bool tenantAdminOnly})> secondary) {
    final ids = [..._primaryIds, ...[for (final d in secondary) d.id], 'profile'];
    return ids.indexOf(id).clamp(0, ids.length - 1);
  }

  String _roleLabel(String? remoteRole) {
    switch (remoteRole) {
      case 'tenant_admin':
        return 'Admin tenant';
      case 'tenant_manager':
        return 'Manager tenant';
      default:
        return 'Administration';
    }
  }
}
