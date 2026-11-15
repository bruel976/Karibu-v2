import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/providers/auth_provider.dart';
import '../../shared/widgets/app_header.dart';
import '../../shared/widgets/bottom_nav.dart';
import '../../shared/widgets/karibu_scaffold.dart';
import '../../shared/widgets/sync_status_indicator.dart';

/// Coquille de l'espace employé : header pill + barre de navigation
/// inférieure (Accueil, Feuille, Profil) autour des pages de premier niveau.
/// Les flux plein écran (pointage arrivée/départ, signature mensuelle,
/// confirmation d'envoi) restent hors de cette coquille.
class EmployeeShell extends ConsumerWidget {
  final Widget child;

  const EmployeeShell({super.key, required this.child});

  static const _tabs = [
    (path: '/employee', label: 'Accueil', icon: LucideIcons.house, title: 'Karibu Dagoni'),
    (path: '/employee/feuille', label: 'Feuille', icon: LucideIcons.calendarDays, title: 'Feuille de suivi'),
    (path: '/employee/profil', label: 'Profil', icon: LucideIcons.userCircle, title: 'Mon profil'),
  ];

  int _indexFor(String location) {
    var best = 0;
    for (var i = 0; i < _tabs.length; i++) {
      if (location == _tabs[i].path) best = i;
    }
    return best;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final location = GoRouterState.of(context).matchedLocation;
    final index = _indexFor(location);
    final auth = ref.watch(authProvider).whenOrNull(data: (s) => s);

    return KaribuScaffold(
      bottomNavigationBar: KaribuBottomNav(
        destinations: [
          for (final tab in _tabs) KaribuNavDestination(id: tab.path, label: tab.label, icon: tab.icon),
        ],
        selectedIndex: index,
        onTap: (i) => context.go(_tabs[i].path),
      ),
      body: Column(
        children: [
          AppHeader(
            title: _tabs[index].title,
            showLogo: index == 0,
            actions: [
              const SyncStatusIndicator(),
              if (index == 0)
                KaribuAvatar(
                  displayName: auth?.displayName,
                  size: 36,
                  onTap: () => context.go('/employee/profil'),
                ),
            ],
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}
