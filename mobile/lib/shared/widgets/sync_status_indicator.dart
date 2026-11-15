import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/theme.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/services/sync_engine.dart';

/// Indicateur de synchronisation pour le header : état en ligne/hors ligne et
/// nombre d'opérations en attente. Mêmes tons que le Web (warning = warning
/// container, info = primary, erreur = error).
class SyncStatusIndicator extends ConsumerWidget {
  const SyncStatusIndicator({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncState = ref.watch(syncStateProvider);
    final pendingCount = ref.watch(pendingCountProvider);
    final isOnline = ref.watch(isOnlineProvider);

    final count = pendingCount.whenOrNull(data: (c) => c) ?? 0;

    return _buildIndicator(context, syncState, isOnline, count);
  }

  Widget _buildIndicator(
    BuildContext context,
    SyncState syncState,
    bool isOnline,
    int pendingCount,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;

    if (isOnline && pendingCount == 0) {
      // Fully synced, no indicator needed
      return const SizedBox.shrink();
    }

    IconData icon;
    Color color;
    Color? background;
    String tooltip;

    if (!isOnline) {
      icon = LucideIcons.cloudOff;
      color = extras.onWarningContainer;
      background = extras.warningContainer;
      tooltip = 'Hors ligne';
      if (pendingCount > 0) {
        tooltip += ' • $pendingCount en attente';
      }
    } else if (syncState == SyncState.syncing) {
      icon = LucideIcons.refreshCw;
      color = scheme.primary;
      tooltip = 'Synchronisation…';
    } else if (syncState == SyncState.error) {
      icon = LucideIcons.circleAlert;
      color = scheme.error;
      tooltip = 'Erreur de synchronisation';
    } else if (pendingCount > 0) {
      icon = LucideIcons.refreshCw;
      color = extras.onWarningContainer;
      background = extras.warningContainer;
      tooltip = '$pendingCount opération(s) en attente';
    } else {
      return const SizedBox.shrink();
    }

    return Tooltip(
      message: tooltip,
      child: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: background,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: color, size: 18),
      ),
    );
  }
}

/// Bandeau hors-ligne affiché en haut des écrans quand l'appareil est
/// déconnecté — reprend le ton warning du design system.
class OfflineBanner extends ConsumerWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOnline = ref.watch(isOnlineProvider);
    if (isOnline) return const SizedBox.shrink();

    final extras = context.karibu;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
      color: extras.warningContainer,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(LucideIcons.cloudOff, size: 14, color: extras.onWarningContainer),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              'Mode hors ligne — synchronisation au retour de la connexion',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 12, height: 16 / 12, color: extras.onWarningContainer),
            ),
          ),
        ],
      ),
    );
  }
}
