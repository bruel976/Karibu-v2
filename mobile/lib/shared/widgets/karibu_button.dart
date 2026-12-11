import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app/theme.dart';
import 'press_scale.dart';

enum KaribuButtonVariant { primary, secondary, glass, destructive, ghost }

/// Bouton du design system Karibu Dagoni, calqué sur les boutons du Web :
/// pill (radius plein), hauteur 48 minimum (tactile), texte label-md (14/20
/// w500), icône 18, retour de pression par scale, état loading intégré.
///
/// - primary   : bg-primary / on-primary, ombre douce primary
/// - secondary : bg-secondary / on-secondary (vert lagon)
/// - glass     : bord glass-border-strong + fond glass (bouton secondaire Web)
/// - destructive : bg-error / on-error
/// - ghost     : transparent, texte primary
class KaribuButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final KaribuButtonVariant variant;
  final IconData? icon;
  final bool loading;
  final bool expanded;
  final bool small;
  final Color? foreground;
  final Color? background;

  const KaribuButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = KaribuButtonVariant.primary,
    this.icon,
    this.loading = false,
    this.expanded = true,
    this.small = false,
    this.foreground,
    this.background,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = context.karibu;

    final (fg, bg, border) = switch (variant) {
      KaribuButtonVariant.primary => (scheme.onPrimary, scheme.primary, BorderSide.none),
      KaribuButtonVariant.secondary => (scheme.onSecondary, scheme.secondary, BorderSide.none),
      KaribuButtonVariant.glass => (scheme.onSurface, extras.glass, BorderSide(color: extras.glassBorderStrong)),
      KaribuButtonVariant.destructive => (scheme.onError, scheme.error, BorderSide.none),
      KaribuButtonVariant.ghost => (scheme.primary, Colors.transparent, BorderSide.none),
    };

    final height = small ? 40.0 : 48.0;
    final effectiveFg = foreground ?? fg;
    final effectiveBg = background ?? bg;

    return PressScale(
      enabled: onPressed != null && !loading,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            color: effectiveBg,
            borderRadius: KaribuRadius.full,
            border: Border.fromBorderSide(border),
            boxShadow: variant == KaribuButtonVariant.primary && effectiveBg != Colors.transparent
                ? [BoxShadow(color: scheme.primary.withValues(alpha: 0.10), blurRadius: 24, offset: const Offset(0, 8))]
                : null,
          ),
          child: InkWell(
            onTap: loading ? null : onPressed,
            borderRadius: KaribuRadius.full,
            child: Container(
              constraints: BoxConstraints(minHeight: height),
              padding: EdgeInsets.symmetric(
                horizontal: small ? 14 : 20,
                vertical: small ? 10 : 13,
              ),
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (loading)
                    SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: effectiveFg),
                    )
                  else if (icon != null) ...[
                    Icon(icon, size: 18, color: effectiveFg),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: small ? 13 : 14,
                        height: 20 / 14,
                        fontWeight: FontWeight.w500,
                        color: effectiveFg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bouton icône seul (44×44 minimum, zone tactile confortable) avec la
/// pastille ronde du Web : icône 19–21, stroke fin, fond glass au repos.
class KaribuIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final String tooltip;
  final Color? color;
  final Color? background;
  final double size;
  final bool destructive;

  const KaribuIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    this.color,
    this.background,
    this.size = 20,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = color ?? (destructive ? scheme.error : scheme.onSurfaceVariant);
    return Tooltip(
      message: tooltip,
      child: PressScale(
        enabled: onPressed != null,
        child: Material(
          color: background ?? Colors.transparent,
          shape: const RoundedRectangleBorder(borderRadius: KaribuRadius.full),
          child: InkWell(
            onTap: onPressed,
            borderRadius: KaribuRadius.full,
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              child: Icon(icon, size: size, color: fg),
            ),
          ),
        ),
      ),
    );
  }
}

/// Icônes utilitaires partagées (langage Lucide commun Web/Mobile).
class KaribuIcons {
  static const dashboard = LucideIcons.layoutDashboard;
  static const entreprises = LucideIcons.building2;
  static const utilisateurs = LucideIcons.users;
  static const forfaits = LucideIcons.package;
  static const abonnements = LucideIcons.creditCard;
  static const equipe = LucideIcons.shieldCheck;
  static const employes = LucideIcons.badge;
  static const beneficiaires = LucideIcons.heartHandshake;
  static const pointages = LucideIcons.timer;
  static const parametres = LucideIcons.settings;
  static const profil = LucideIcons.userCircle;
  static const recherche = LucideIcons.search;
  static const notification = LucideIcons.bell;
  static const soleil = LucideIcons.sun;
  static const lune = LucideIcons.moon;
  static const deconnexion = LucideIcons.logOut;
  static const actualiser = LucideIcons.refreshCw;
  static const modifier = LucideIcons.pencil;
  static const supprimer = LucideIcons.trash2;
  static const ajouter = LucideIcons.plus;
  static const fermer = LucideIcons.x;
  static const retour = LucideIcons.chevronLeft;
  static const voirMotDePasse = LucideIcons.eye;
  static const masquerMotDePasse = LucideIcons.eyeOff;
  static const appareilPhoto = LucideIcons.camera;
  static const signature = LucideIcons.penLine;
  static const localisation = LucideIcons.mapPin;
  static const telecharger = LucideIcons.download;
  static const partager = LucideIcons.share2;
  static const horloge = LucideIcons.clock;
  static const calendrier = LucideIcons.calendarDays;
  static const document = LucideIcons.fileText;
  static const cadenas = LucideIcons.lock;
  static const email = LucideIcons.mail;
  static const telephone = LucideIcons.phone;
  static const smartphone = LucideIcons.smartphone;
  static const croissanceHausse = LucideIcons.trendingUp;
  static const croissanceBaisse = LucideIcons.trendingDown;
  static const horsLigne = LucideIcons.cloudOff;
  static const erreurCercle = LucideIcons.circleAlert;
  static const attention = LucideIcons.triangleAlert;
  static const succesCercle = LucideIcons.circleCheck;
  static const verification = LucideIcons.circleCheckBig;
  static const etoile = LucideIcons.star;
  static const message = LucideIcons.messageCircle;
  static const flacheHautDroite = LucideIcons.arrowUpRight;
}
