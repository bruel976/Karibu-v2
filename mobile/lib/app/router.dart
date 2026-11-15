import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/models/user_role.dart';
import '../core/providers/auth_provider.dart';
import '../features/admin/admin_screen.dart';
import '../features/employee/arrivee_screen.dart';
import '../features/employee/beneficiaire_signature_screen.dart';
import '../features/employee/employee_screen.dart';
import '../features/employee/employee_shell.dart';
import '../features/employee/feuille_envoye_screen.dart';
import '../features/employee/feuille_screen.dart';
import '../features/employee/profile_screen.dart';
import '../features/employee/signature_monthly_screen.dart';
import '../features/login/login_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/splash/splash_screen.dart';
import '../features/superadmin/superadmin_screen.dart';

String _homeFor(UserRole role) => switch (role) {
      UserRole.employee => '/employee',
      UserRole.admin => '/admin',
      UserRole.superadmin => '/superadmin',
    };

final _rootNavigatorKey = GlobalKey<NavigatorState>();

final appRouterProvider = Provider<GoRouter>((ref) {
  final listenable = _AuthListenable(ref);
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/',
    refreshListenable: listenable,
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final loc = state.matchedLocation;

      if (auth.isLoading) return loc == '/' ? null : '/';
      final session = auth.whenOrNull(data: (s) => s);
      final role = session?.role;

      if (role == null) {
        return loc == '/login' ? null : '/login';
      }

      // Rediriger vers l'onboarding si le statut est « invitation ».
      if (session!.needsOnboarding) {
        return loc == '/onboarding' ? null : '/onboarding';
      }

      if (loc == '/' || loc == '/login' || loc == '/onboarding') {
        return _homeFor(role);
      }
      return null;
    },
    routes: [
      GoRoute(path: '/', builder: (ctx, state) => const SplashScreen()),
      GoRoute(path: '/login', builder: (ctx, state) => const LoginScreen()),
      GoRoute(
          path: '/onboarding',
          builder: (ctx, state) => const OnboardingScreen()),
      GoRoute(
        path: '/employee/arrivee',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (ctx, state) => const PointageScreen(kind: PointageKind.arrivee),
      ),
      GoRoute(
        path: '/employee/depart',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (ctx, state) => const PointageScreen(kind: PointageKind.depart),
      ),
      ShellRoute(
        builder: (ctx, state, child) => EmployeeShell(child: child),
        routes: [
          GoRoute(
            path: '/employee',
            builder: (ctx, state) => const EmployeeScreen(),
          ),
          GoRoute(
            path: '/employee/feuille',
            builder: (ctx, state) => const FeuilleScreen(),
            routes: [
              GoRoute(
                path: 'signer',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (ctx, state) => const SignatureMonthlyScreen(),
              ),
              GoRoute(
                path: 'envoye',
                parentNavigatorKey: _rootNavigatorKey,
                builder: (ctx, state) => const FeuilleEnvoyeScreen(),
              ),
            ],
          ),
          GoRoute(
            path: '/employee/profil',
            builder: (ctx, state) => const ProfileScreen(),
          ),
        ],
      ),
      GoRoute(path: '/admin', builder: (ctx, state) => const AdminScreen()),
      // Plein écran (au-dessus du shell admin) : capture de la signature de
      // référence d'un bénéficiaire, par n'importe quel utilisateur authentifié.
      GoRoute(
        path: '/admin/beneficiaires/:id/signature',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (ctx, state) => BeneficiaireSignatureScreen(
          beneficiaryId: state.pathParameters['id'] ?? '',
        ),
      ),
      GoRoute(
        path: '/superadmin',
        builder: (ctx, state) => const SuperAdminScreen(),
      ),
    ],
  );
});

class _AuthListenable extends ChangeNotifier {
  _AuthListenable(Ref ref) {
    ref.listen(authProvider, (_, __) => notifyListeners());
  }
}
