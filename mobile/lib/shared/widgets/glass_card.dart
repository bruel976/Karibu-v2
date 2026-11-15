import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Carte « glass » du tableau de bord Web : dégradé wash 135° sur la surface,
/// liseré glass-edge 1px, ombre douce, radius 16. L'identité visuelle du
/// produit sur toutes les surfaces contenant du contenu.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final double radius;
  final Color? color;

  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.radius = KaribuRadius.xl2,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;
    final base = color ?? scheme.surfaceContainerLowest;

    // Le wash Web superpose un voile : on interpole directement la surface de
    // base avec les arrêts du voile — rendu identique, coût minimal.
    final washTop = Color.lerp(base, extras.washTop, 1)!;
    final washMiddle = Color.lerp(base, extras.washMiddle, 1)!;
    final washBottom = Color.lerp(base, extras.washBottom, 1)!;

    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0.0, 0.48, 1.0],
          colors: [washTop, washMiddle, washBottom],
        ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.fromBorderSide(BorderSide(color: extras.glassEdge)),
        boxShadow: KaribuShadows.card(scheme.brightness),
      ),
      child: child,
    );
  }
}

/// Carte de section avec en-tête titre + action trailing — remplace
/// l'ancienne `SectionCard` blanche en reprenant le langage glass du Web.
class KaribuSectionCard extends StatelessWidget {
  final Widget? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Widget? header;
  final Color? color;

  const KaribuSectionCard({
    super.key,
    this.title,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.header,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GlassCard(
      color: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (header != null) header!,
          if (title != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Expanded(
                    child: DefaultTextStyle.merge(
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: 18,
                        height: 26 / 18,
                        fontWeight: FontWeight.w500,
                      ),
                      child: title!,
                    ),
                  ),
                  if (trailing != null) trailing!,
                ],
              ),
            ),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}
