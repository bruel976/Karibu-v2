import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/theme.dart';

/// Spinner « border-2 outline-variant / arc top primary » du Web, 24px.
class KaribuSpinner extends StatelessWidget {
  final double size;
  final Color? color;

  const KaribuSpinner({super.key, this.size = 24, this.color});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: size,
      width: size,
      child: CircularProgressIndicator(
        strokeWidth: 2,
        strokeAlign: CircularProgressIndicator.strokeAlignCenter,
        color: color ?? scheme.primary,
        backgroundColor: scheme.outlineVariant.withValues(alpha: 0.4),
      ),
    );
  }
}

/// Bloc de chargement plein écran / pleine section.
class KaribuLoading extends StatelessWidget {
  final String? label;

  const KaribuLoading({super.key, this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const KaribuSpinner(size: 28),
          if (label != null) ...[
            const SizedBox(height: 12),
            Text(
              label!,
              style: TextStyle(fontSize: 14, height: 20 / 14, color: scheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}

/// Skeleton « animate-pulse bg-primary/10 » du Web.
class KaribuSkeleton extends StatefulWidget {
  final double width;
  final double height;
  final double radius;

  const KaribuSkeleton({
    super.key,
    this.width = double.infinity,
    required this.height,
    this.radius = KaribuRadius.md,
  });

  @override
  State<KaribuSkeleton> createState() => _KaribuSkeletonState();
}

class _KaribuSkeletonState extends State<KaribuSkeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: AppDurations.pulse)
    ..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FadeTransition(
      opacity: Tween(begin: 1.0, end: 0.5)
          .animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut)),
      child: Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: scheme.primary.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

/// Grille de skeletons du dashboard (header + 4 KPI + graphes), comme le
/// chargement du /dashboard Web.
class DashboardSkeleton extends StatelessWidget {
  const DashboardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const KaribuSkeleton(height: 24, width: 220),
          const SizedBox(height: 4),
          const KaribuSkeleton(height: 36, width: 160),
          const SizedBox(height: 16),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.35,
            children: List.generate(4, (_) => const KaribuSkeleton(height: 120, radius: KaribuRadius.xl2)),
          ),
          const SizedBox(height: 16),
          const KaribuSkeleton(height: 220, radius: KaribuRadius.xl2),
          const SizedBox(height: 12),
          const KaribuSkeleton(height: 160, radius: KaribuRadius.xl2),
        ],
      ),
    );
  }
}

/// État vide unifié : icône dans une pastille outline-variant, titre, message.
class KaribuEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  const KaribuEmptyState({
    super.key,
    this.icon = LucideIcons.inbox,
    required this.title,
    this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: scheme.outlineVariant.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 32, color: scheme.outline),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, height: 24 / 16, fontWeight: FontWeight.w500, color: scheme.onSurface),
            ),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, height: 18 / 13, color: scheme.onSurfaceVariant),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 16),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// État d'erreur unifié avec bouton « Réessayer » — remplace les traitements
/// d'erreur hétérogènes (« Erreur : … » brut, etc.).
class KaribuErrorState extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;

  const KaribuErrorState({super.key, required this.message, this.onRetry});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: scheme.error.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: Icon(LucideIcons.circleAlert, size: 32, color: scheme.error),
            ),
            const SizedBox(height: 16),
            Text(
              'Une erreur est survenue',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, height: 24 / 16, fontWeight: FontWeight.w500, color: scheme.onSurface),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, height: 18 / 13, color: scheme.onSurfaceVariant),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              _RetryButton(onRetry: onRetry!),
            ],
          ],
        ),
      ),
    );
  }
}

class _RetryButton extends StatelessWidget {
  final VoidCallback onRetry;

  const _RetryButton({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    return Material(
      color: extras.glass,
      shape: RoundedRectangleBorder(
        borderRadius: KaribuRadius.full,
        side: BorderSide(color: extras.glassBorderStrong),
      ),
      child: InkWell(
        onTap: onRetry,
        borderRadius: KaribuRadius.full,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.refreshCw, size: 16, color: scheme.onSurface),
              const SizedBox(width: 8),
              Text(
                'Réessayer',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
