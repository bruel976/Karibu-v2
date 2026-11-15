import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Snackbars unifiés du design system : mêmes rôles de couleurs que les
/// bannières inline du Web (succès = conteneur secondaire, erreur = conteneur
/// d'erreur, info = surface haute). Un même événement produit le même
/// feedback sur Web et Mobile.
void showKaribuSnackBar(
  BuildContext context, {
  required String message,
  KaribuSnackBarTone tone = KaribuSnackBarTone.info,
  Duration duration = const Duration(seconds: 3),
}) {
  final scheme = Theme.of(context).colorScheme;
  final (bg, fg) = switch (tone) {
    KaribuSnackBarTone.success => (scheme.secondaryContainer, scheme.onSecondaryContainer),
    KaribuSnackBarTone.error => (scheme.errorContainer, scheme.onErrorContainer),
    KaribuSnackBarTone.info => (scheme.surfaceContainerHigh, scheme.onSurface),
  };

  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: bg,
        behavior: SnackBarBehavior.floating,
        duration: duration,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(KaribuRadius.lg)),
        content: Text(
          message,
          style: TextStyle(fontSize: 14, height: 20 / 14, color: fg),
        ),
      ),
    );
}

enum KaribuSnackBarTone { success, error, info }
