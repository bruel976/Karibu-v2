import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/theme.dart';
import '../../core/providers/theme_mode_provider.dart';
import 'brand_logo.dart';
import 'karibu_button.dart';

/// Header « pill » flottant, transposition mobile du header du Web :
/// surface translucide, bord glass, ombre douce, logo + titre + actions
/// (toggle thème, rafraîchissement optionnel, avatar profil).
class AppHeader extends ConsumerWidget {
  final String title;
  final List<Widget> actions;
  final Widget? leading;
  final bool showLogo;

  const AppHeader({
    super.key,
    required this.title,
    this.actions = const [],
    this.leading,
    this.showLogo = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    final themeMode = ref.watch(themeModeProvider);

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      height: 56,
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.75),
        borderRadius: KaribuRadius.full,
        border: Border.fromBorderSide(BorderSide(color: extras.glassBorder)),
        boxShadow: KaribuShadows.raised(scheme.brightness),
      ),
      child: Row(
        children: [
          const SizedBox(width: 6),
          if (leading != null)
            leading!
          else if (showLogo) ...[
            const BrandLogo(size: 30, radius: 8),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                height: 24 / 16,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
          ),
          KaribuIconButton(
            tooltip: themeMode == KaribuThemeMode.dark
                ? 'Passer en mode clair'
                : 'Passer en mode sombre',
            icon: themeMode == KaribuThemeMode.dark ? LucideIcons.sun : LucideIcons.moon,
            size: 19,
            color: scheme.onSurfaceVariant,
            background: Colors.transparent,
            onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
          ),
          ...actions,
          const SizedBox(width: 6),
        ],
      ),
    );
  }
}

/// Bouton de retour du header (zone tactile 44×44).
class AppHeaderBackButton extends StatelessWidget {
  const AppHeaderBackButton({super.key});

  @override
  Widget build(BuildContext context) {
    return KaribuIconButton(
      tooltip: 'Retour',
      icon: LucideIcons.chevronLeft,
      onPressed: () => Navigator.of(context).maybePop(),
    );
  }
}

/// Bouton de rafraîchissement du header avec tooltip accessible.
class AppHeaderRefreshButton extends StatelessWidget {
  final VoidCallback onPressed;

  const AppHeaderRefreshButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return KaribuIconButton(
      tooltip: 'Actualiser',
      icon: LucideIcons.refreshCw,
      size: 19,
      onPressed: onPressed,
    );
  }
}

/// Avatar à initiales façon Web (bg-primary/15, texte primary).
class KaribuAvatar extends StatelessWidget {
  final String? displayName;
  final String fallback;
  final double size;
  final VoidCallback? onTap;

  const KaribuAvatar({
    super.key,
    this.displayName,
    this.fallback = 'KD',
    this.size = 40,
    this.onTap,
  });

  String get _initials {
    final name = displayName?.trim();
    if (name == null || name.isEmpty) return fallback;
    final parts = name.split(RegExp(r'\s+'));
    final first = parts.first.isNotEmpty ? parts.first[0] : '';
    final last = parts.length > 1 && parts.last.isNotEmpty ? parts.last[0] : '';
    final value = '$first$last'.trim();
    return value.isEmpty ? fallback : value.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.primary.withValues(alpha: 0.15),
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          child: Text(
            _initials,
            style: TextStyle(
              fontSize: size * 0.35,
              fontWeight: FontWeight.w500,
              color: scheme.primary,
            ),
          ),
        ),
      ),
    );
  }
}
