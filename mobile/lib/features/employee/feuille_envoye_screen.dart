import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../shared/widgets/karibu_button.dart';
import '../../shared/widgets/karibu_scaffold.dart';

/// « Merci ! » — écran de succès après envoi de la feuille de temps signée.
class FeuilleEnvoyeScreen extends StatelessWidget {
  const FeuilleEnvoyeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return KaribuScaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          color: scheme.secondary.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          LucideIcons.circleCheckBig,
                          size: 48,
                          color: scheme.secondary,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'Merci !',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineLarge,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'La feuille de temps a été signée et envoyée.\n'
                        'Une facture sera automatiquement générée.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          height: 20 / 14,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              KaribuButton(
                label: "Retour à l'accueil",
                onPressed: () => context.go('/employee'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
