import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../shared/widgets/brand_logo.dart';
import '../../shared/widgets/karibu_scaffold.dart';
import '../../shared/widgets/states.dart';

/// Écran de démarrage : logo + nom produit sur le fond « deep water » du
/// [KaribuScaffold], avec le fade-in d'entrée du Web.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return KaribuScaffold(
      body: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.95, end: 1),
          duration: AppDurations.pageIn,
          curve: AppCurves.easeOut,
          builder: (_, value, child) => Opacity(
            opacity: value,
            child: Transform.scale(scale: value, child: child),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BrandLogo(),
              const SizedBox(height: 16),
              Text(
                'Karibu Dagoni',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineLarge,
              ),
              const SizedBox(height: 24),
              const KaribuSpinner(size: 18),
            ],
          ),
        ),
      ),
    );
  }
}
