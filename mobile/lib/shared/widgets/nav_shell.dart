import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'app_header.dart';
import 'bottom_nav.dart';
import 'karibu_button.dart';
import 'karibu_scaffold.dart';
import 'sync_status_indicator.dart';

/// Coquille applicative mobile transposée du layout Web (rail flottant +
/// header pill) : header arrondi translucide avec actions, contenu, barre de
/// navigation inférieure flottante. Les destinations au-delà de 4 sont
/// accessibles via l'item « Plus » qui ouvre la feuille secondaire glass
/// (remplaçant mobile du drawer).
class KaribuNavScaffold extends StatelessWidget {
  final String title;

  /// Destinations principales affichées dans la barre (max 4 recommandé).
  final List<KaribuNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationTap;

  /// Destinations secondaires (feuille « Plus »). Vide = pas d'item Plus.
  final List<KaribuNavDestination> moreDestinations;
  final String? activeId;
  final ValueChanged<String> onMoreSelect;
  final String? displayName;
  final String roleLabel;
  final VoidCallback? onLogout;
  final VoidCallback? onProfile;

  final Widget body;
  final VoidCallback? onRefresh;
  final Widget? headerLeading;
  final bool showSyncStatus;

  const KaribuNavScaffold({
    super.key,
    required this.title,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationTap,
    this.moreDestinations = const [],
    required this.activeId,
    required this.onMoreSelect,
    this.displayName,
    required this.roleLabel,
    this.onLogout,
    this.onProfile,
    required this.body,
    this.onRefresh,
    this.headerLeading,
    this.showSyncStatus = true,
  });

  @override
  Widget build(BuildContext context) {
    Widget nav = KaribuBottomNav(
      destinations: destinations,
      selectedIndex: selectedIndex,
      onTap: onDestinationTap,
    );
    if (moreDestinations.isNotEmpty) {
      nav = KaribuBottomNav(
        destinations: [...destinations, karibuMoreDestination],
        selectedIndex: selectedIndex < 0 ? destinations.length : selectedIndex,
        onTap: (i) {
          if (i == destinations.length) {
            showKaribuMoreSheet(
              context,
              items: moreDestinations,
              activeId: activeId,
              onSelect: onMoreSelect,
              displayName: displayName,
              roleLabel: roleLabel,
              onLogout: onLogout,
              onProfile: onProfile,
            );
          } else {
            onDestinationTap(i);
          }
        },
      );
    }

    return KaribuScaffold(
      bottomNavigationBar: nav,
      body: Column(
        children: [
          AppHeader(
            title: title,
            leading: headerLeading,
            actions: [
              if (showSyncStatus) const SyncStatusIndicator(),
              if (onRefresh != null)
                KaribuIconButton(
                  tooltip: 'Actualiser',
                  icon: LucideIcons.refreshCw,
                  size: 19,
                  onPressed: onRefresh,
                ),
              KaribuAvatar(
                displayName: displayName,
                size: 36,
                onTap: onProfile ?? onLogout,
              ),
            ],
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}
