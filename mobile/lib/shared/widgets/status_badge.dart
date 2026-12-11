import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Tons sémantiques du design system Web : success = secondary (vert lagon),
/// info = primary (bleu), error = error, warning = warning-container.
enum StatusTone { success, info, error, warning, neutral, outline }

/// Badge de statut Karibu Dagoni — pill « rounded-full px-sm py-xs text-micro »
/// avec pastille 6px, comme les badges statut du Web
/// (bg-secondary/15 text-secondary, bg-error/15 text-error…).
class StatusBadge extends StatelessWidget {
  final String label;
  final StatusTone tone;
  final IconData? icon;
  final bool dot;
  final bool outlined;

  const StatusBadge({
    super.key,
    required this.label,
    required this.tone,
    this.icon,
    this.dot = true,
    this.outlined = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;

    final (fg, bg) = switch (tone) {
      StatusTone.success => (scheme.secondary, scheme.secondary.withValues(alpha: 0.15)),
      StatusTone.info => (scheme.primary, scheme.primary.withValues(alpha: 0.15)),
      StatusTone.error => (scheme.error, scheme.error.withValues(alpha: 0.15)),
      StatusTone.warning => (extras.onWarningContainer, extras.warningContainer),
      StatusTone.neutral => (scheme.onSurfaceVariant, scheme.surfaceContainerHighest),
      StatusTone.outline => (scheme.onSurfaceVariant, Colors.transparent),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: outlined ? Colors.transparent : bg,
        border: outlined ? Border.all(color: fg.withValues(alpha: 0.5)) : null,
        borderRadius: KaribuRadius.full,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ] else if (dot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 11,
              height: 14 / 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// Fabriques métier : un même statut produit le même badge partout, comme sur
/// le Web (tableaux pointages, entreprises, employés…).
class KaribuStatus {
  static StatusBadge termine(String label) => StatusBadge(label: label, tone: StatusTone.success);
  static StatusBadge complet(String label) => StatusBadge(label: label, tone: StatusTone.success);
  static StatusBadge actif() => const StatusBadge(label: 'Actif', tone: StatusTone.success);
  static StatusBadge inactif() => const StatusBadge(label: 'Inactif', tone: StatusTone.neutral);
  static StatusBadge enCours() => const StatusBadge(label: 'En cours', tone: StatusTone.info);
  static StatusBadge essai() => const StatusBadge(label: 'Essai', tone: StatusTone.info);
  static StatusBadge anomalie() => const StatusBadge(label: 'Anomalie', tone: StatusTone.error);
  static StatusBadge suspendu() => const StatusBadge(label: 'Suspendu', tone: StatusTone.warning);
  static StatusBadge annule(String label) => StatusBadge(label: label, tone: StatusTone.neutral);
  static StatusBadge invitation() => const StatusBadge(label: 'Invitation', tone: StatusTone.info);
}
