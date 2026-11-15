import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/theme.dart';

enum InfoBannerTone { success, error, info, warning }

/// Bannière inline du Web : rounded-lg, px-md py-sm, texte body-sm/md, bouton
/// X, auto-dismiss 5 s optionnel.
/// - success : bg-secondary-fixed/30 (texte on-surface)
/// - error   : bg-error-container / on-error-container
/// - info    : bg-tertiary-fixed/30
/// - warning : bg-warning-container / on-warning-container
class InfoBanner extends StatefulWidget {
  final String message;
  final InfoBannerTone tone;
  final IconData? icon;
  final VoidCallback? onDismissed;
  final bool autoDismiss;
  final Duration autoDismissDuration;

  const InfoBanner({
    super.key,
    required this.message,
    this.tone = InfoBannerTone.info,
    this.icon,
    this.onDismissed,
    this.autoDismiss = true,
    this.autoDismissDuration = const Duration(milliseconds: 5000),
  });

  @override
  State<InfoBanner> createState() => _InfoBannerState();
}

class _InfoBannerState extends State<InfoBanner> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.autoDismiss) {
      _timer = Timer(widget.autoDismissDuration, () {
        if (mounted) widget.onDismissed?.call();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;

    final (bg, fg, defaultIcon) = switch (widget.tone) {
      InfoBannerTone.success => (extras.secondaryFixed.withValues(alpha: 0.30), scheme.onSurface, LucideIcons.circleCheck),
      InfoBannerTone.error => (scheme.errorContainer, scheme.onErrorContainer, LucideIcons.circleAlert),
      InfoBannerTone.info => (extras.tertiaryFixed.withValues(alpha: 0.30), scheme.onSurface, LucideIcons.info),
      InfoBannerTone.warning => (extras.warningContainer, extras.onWarningContainer, LucideIcons.triangleAlert),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(KaribuRadius.lg),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(widget.icon ?? defaultIcon, size: 16, color: fg),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              widget.message,
              style: TextStyle(fontSize: 13, height: 18 / 13, color: fg),
            ),
          ),
          if (widget.onDismissed != null)
            GestureDetector(
              onTap: widget.onDismissed,
              child: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Icon(LucideIcons.x, size: 16, color: fg),
              ),
            ),
        ],
      ),
    );
  }
}
