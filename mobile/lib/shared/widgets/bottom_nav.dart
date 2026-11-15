import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/theme.dart';
import 'app_header.dart';

class KaribuNavDestination {
  final String id;
  final String label;
  final IconData icon;

  const KaribuNavDestination({required this.id, required this.label, required this.icon});
}

/// Barre de navigation inférieure — transposition mobile du rail flottant du
/// Web : conteneur rounded-3xl translucide bordé glass, items carrés
/// rounded-2xl. Item actif : fond primary à 20 %, icône primary, halo (glow)
/// 24px ; inactif : on-surface-variant. Zones tactiles ≥ 48px.
class KaribuBottomNav extends StatelessWidget {
  final List<KaribuNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onTap;

  const KaribuBottomNav({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.90),
        borderRadius: KaribuRadius.rXl3,
        border: Border.fromBorderSide(BorderSide(color: extras.glassBorder)),
        boxShadow: KaribuShadows.raised(scheme.brightness),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 4),
        child: Row(
          children: [
            for (var i = 0; i < destinations.length; i++)
              Expanded(child: _NavItem(
                destination: destinations[i],
                active: i == selectedIndex,
                onTap: () => onTap(i),
              )),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final KaribuNavDestination destination;
  final bool active;
  final VoidCallback onTap;

  const _NavItem({required this.destination, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: active,
      label: destination.label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KaribuRadius.xl2),
        child: Container(
          height: 58,
          decoration: BoxDecoration(
            color: active ? scheme.primary.withValues(alpha: 0.20) : Colors.transparent,
            borderRadius: BorderRadius.circular(KaribuRadius.xl2),
            boxShadow: active ? KaribuShadows.glow(scheme.primary) : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                destination.icon,
                size: 21,
                color: active ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(height: 4),
              Text(
                destination.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  height: 14 / 11,
                  fontWeight: active ? FontWeight.w500 : FontWeight.w400,
                  color: active ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Item « Plus » ouvrant la feuille secondaire (navigation débordement).
const karibuMoreDestination = KaribuNavDestination(
  id: 'more',
  label: 'Plus',
  icon: LucideIcons.menu,
);

/// Feuille « Plus » : navigation secondaire + profil + déconnexion, dans le
/// langage glass du Web (remplace l'ancien drawer sombre).
class KaribuMoreSheet extends StatelessWidget {
  final List<KaribuNavDestination> items;
  final String? activeId;
  final ValueChanged<String> onSelect;
  final String? displayName;
  final String roleLabel;
  final VoidCallback? onLogout;
  final VoidCallback? onProfile;

  const KaribuMoreSheet({
    super.key,
    required this.items,
    this.activeId,
    required this.onSelect,
    this.displayName,
    required this.roleLabel,
    this.onLogout,
    this.onProfile,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant.withValues(alpha: 0.5),
                  borderRadius: KaribuRadius.full,
                ),
              ),
            ),
            Row(
              children: [
                KaribuAvatar(displayName: displayName),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName?.trim().isNotEmpty == true ? displayName! : 'Compte Karibu',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          height: 24 / 16,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                      Text(
                        roleLabel,
                        style: TextStyle(
                          fontSize: 12,
                          height: 16 / 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            for (final item in items)
              _MoreSheetItem(
                destination: item,
                active: item.id == activeId,
                onTap: () {
                  Navigator.of(context).pop();
                  onSelect(item.id);
                },
              ),
            if (onProfile != null)
              _MoreSheetItem(
                destination: const KaribuNavDestination(
                  id: 'profile',
                  label: 'Mon profil',
                  icon: LucideIcons.userCircle,
                ),
                active: activeId == 'profile',
                onTap: () {
                  Navigator.of(context).pop();
                  onProfile!();
                },
              ),
            if (onLogout != null) ...[
              const SizedBox(height: 8),
              _MoreSheetItem(
                destination: const KaribuNavDestination(
                  id: 'logout',
                  label: 'Se déconnecter',
                  icon: LucideIcons.logOut,
                ),
                destructive: true,
                onTap: () {
                  Navigator.of(context).pop();
                  onLogout!();
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MoreSheetItem extends StatelessWidget {
  final KaribuNavDestination destination;
  final bool active;
  final bool destructive;
  final VoidCallback onTap;

  const _MoreSheetItem({
    required this.destination,
    this.active = false,
    this.destructive = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = destructive
        ? scheme.error
        : active
            ? scheme.primary
            : scheme.onSurface;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: destructive
            ? scheme.error.withValues(alpha: 0.10)
            : active
                ? scheme.primary.withValues(alpha: 0.15)
                : Colors.transparent,
        borderRadius: BorderRadius.circular(KaribuRadius.xl2),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(KaribuRadius.xl2),
          child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Icon(destination.icon, size: 20, color: fg),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    destination.label,
                    style: TextStyle(
                      fontSize: 14,
                      height: 20 / 14,
                      fontWeight: active ? FontWeight.w500 : FontWeight.w400,
                      color: fg,
                    ),
                  ),
                ),
                if (active) Icon(LucideIcons.check, size: 18, color: scheme.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Ouvre la feuille « Plus » au-dessus d'un scrim overlay (cf. modales Web).
Future<void> showKaribuMoreSheet(
  BuildContext context, {
  required List<KaribuNavDestination> items,
  String? activeId,
  required ValueChanged<String> onSelect,
  String? displayName,
  required String roleLabel,
  VoidCallback? onLogout,
  VoidCallback? onProfile,
}) {
  final extras = context.karibu;
  return showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: extras.overlay,
    isScrollControlled: true,
    builder: (context) => Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(KaribuRadius.xl3)),
        border: Border.fromBorderSide(BorderSide(color: extras.glassEdge)),
      ),
      child: KaribuMoreSheet(
        items: items,
        activeId: activeId,
        onSelect: onSelect,
        displayName: displayName,
        roleLabel: roleLabel,
        onLogout: onLogout,
        onProfile: onProfile,
      ),
    ),
  );
}
