import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app/router.dart';
import 'app/theme.dart';
import 'core/providers/auth_provider.dart';
import 'core/providers/theme_mode_provider.dart';
import 'core/services/connectivity_service.dart';
import 'core/services/local_database.dart';
import 'core/services/session_manager.dart';
import 'core/services/sync_engine.dart';
import 'shared/widgets/activity_tracker.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr_FR');
  await SessionManager.init();

  // Initialize offline infrastructure
  await LocalDatabase.instance.init();
  await ConnectivityService.instance.init();

  final container = ProviderContainer();

  // Start the sync engine to auto-sync when connectivity returns
  container.read(syncEngineProvider).start();

  runApp(UncontrolledProviderScope(container: container, child: const KaribuApp()));
}

final _scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

class KaribuApp extends ConsumerWidget {
  const KaribuApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final themeMode = toMaterialThemeMode(ref.watch(themeModeProvider));

    // Show a SnackBar when the session expires due to inactivity.
    ref.listen<AsyncValue<AuthSessionState>>(authProvider, (prev, next) {
      final wasAuth = prev?.whenOrNull(data: (s) => s)?.authenticated ?? false;
      final isAuth = next.whenOrNull(data: (s) => s)?.authenticated ?? false;
      if (wasAuth && !isAuth && AuthController.expiredMessage != null) {
        // Style du thème courant (snackBarTheme Lagon), adapté dark/light.
        _scaffoldMessengerKey.currentState?.clearSnackBars();
        _scaffoldMessengerKey.currentState?.showSnackBar(
          SnackBar(content: Text(AuthController.expiredMessage!)),
        );
        AuthController.expiredMessage = null;
      }
    });

    return ActivityTracker(
      child: MaterialApp.router(
        scaffoldMessengerKey: _scaffoldMessengerKey,
        title: 'Karibu Dagoni',
        debugShowCheckedModeBanner: false,
        theme: buildKaribuLightTheme(),
        darkTheme: buildKaribuDarkTheme(),
        themeMode: themeMode,
        routerConfig: router,
      ),
    );
  }
}
