import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/theme.dart';
import 'glass_card.dart';

/// Ton de la KpiCard — chacun des rôles M3 du Web (primary / secondary /
/// tertiary / error).
enum KpiTone { primary, secondary, tertiary, error }

/// Carte KPI du dashboard Web : icône dans une pastille tonale rounded-xl,
/// valeur display, libellé caption, tendance optionnelle (pill micro).
class KpiCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final KpiTone tone;
  final String? trend;
  final bool trendUp;
  final VoidCallback? onTap;

  const KpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.tone = KpiTone.primary,
    this.trend,
    this.trendUp = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = switch (tone) {
      KpiTone.primary => scheme.primary,
      KpiTone.secondary => scheme.secondary,
      KpiTone.tertiary => scheme.tertiary,
      KpiTone.error => scheme.error,
    };

    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(KaribuRadius.xl),
                ),
                child: Icon(icon, size: 20, color: accent),
              ),
              const Spacer(),
              if (trend != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: (trendUp ? scheme.secondary : scheme.error).withValues(alpha: 0.12),
                    borderRadius: KaribuRadius.full,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        trendUp ? LucideIcons.trendingUp : LucideIcons.trendingDown,
                        size: 11,
                        color: trendUp ? scheme.secondary : scheme.error,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        trend!,
                        style: TextStyle(
                          fontSize: 11,
                          height: 14 / 11,
                          color: trendUp ? scheme.secondary : scheme.error,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: TextStyle(
              fontSize: 28,
              height: 36 / 28,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              height: 16 / 12,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Petite tuile statistique compacte (grilles 2×2 type feuille de suivi).
class KpiTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final KpiTone tone;

  const KpiTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.tone = KpiTone.primary,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = switch (tone) {
      KpiTone.primary => scheme.primary,
      KpiTone.secondary => scheme.secondary,
      KpiTone.tertiary => scheme.tertiary,
      KpiTone.error => scheme.error,
    };
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(KaribuRadius.lg),
            ),
            child: Icon(icon, size: 16, color: accent),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              height: 26 / 20,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, height: 14 / 11, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
