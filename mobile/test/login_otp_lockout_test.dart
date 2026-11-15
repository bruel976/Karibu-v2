import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:karibu_dagoni/app/theme.dart';
import 'package:karibu_dagoni/core/api/api_client.dart';
import 'package:karibu_dagoni/core/api/api_providers.dart';
import 'package:karibu_dagoni/core/api/auth_api.dart';
import 'package:karibu_dagoni/features/login/login_screen.dart';

/// `AuthApi` de test : compte les appels et laisse le test choisir l'erreur
/// renvoyée par `verifyOtp`.
class _FakeAuthApi extends AuthApi {
  _FakeAuthApi(super.client);

  int sendCalls = 0;
  int verifyCalls = 0;
  Object? verifyError;

  @override
  Future<void> sendOtp({
    String? phone,
    String? email,
    String purpose = 'login',
  }) async {
    sendCalls++;
  }

  @override
  Future<AuthSession> verifyOtp({
    String? phone,
    String? email,
    required String code,
    String purpose = 'login',
  }) async {
    verifyCalls++;
    throw verifyError ?? ApiError(400, 'INVALID_OTP', 'Code OTP invalide');
  }

  @override
  Future<AuthSession?> me() async => null;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Amène l'écran jusqu'à l'étape « code de vérification ».
Future<_FakeAuthApi> _pumpLoginAtCodeStep(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final fake = _FakeAuthApi(await ApiClient.create());

  await tester.pumpWidget(
    ProviderScope(
      overrides: [authApiProvider.overrideWith((ref) async => fake)],
      child: MaterialApp(
        theme: buildKaribuDarkTheme(),
        home: const LoginScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();

  await _tap(tester, find.text('Première connexion / code d\'invitation'));
  await tester.enterText(
    find.byKey(const ValueKey('otp-email-field')),
    'employe@exemple.fr',
  );
  await tester.pumpAndSettle();
  await _tap(tester, find.text('Recevoir le code'));

  expect(fake.sendCalls, 1);
  expect(find.byKey(const ValueKey('otp-code-field')), findsOneWidget);
  return fake;
}

Future<void> _submitCode(WidgetTester tester, String code) async {
  await tester.enterText(find.byKey(const ValueKey('otp-code-field')), code);
  await tester.pumpAndSettle();
  await _tap(tester, find.text('Se connecter'));
}

void main() {
  testWidgets(
      'OTP_TOO_MANY_ATTEMPTS : l\'écran propose un renvoi nommé et bloque « Se connecter »',
      (tester) async {
    final fake = await _pumpLoginAtCodeStep(tester);
    fake.verifyError = ApiError(
      429,
      'OTP_TOO_MANY_ATTEMPTS',
      'Trop de tentatives sur ce code — demandez un nouveau code',
    );

    await _submitCode(tester, '111111');
    expect(fake.verifyCalls, 1);

    // Le message du serveur est affiché en clair, pas dans un SnackBar fugace.
    expect(
      find.text('Trop de tentatives sur ce code — demandez un nouveau code'),
      findsOneWidget,
    );

    // Une action possible et nommée, disponible immédiatement (pas de délai).
    expect(find.text('Recevoir un nouveau code'), findsOneWidget);

    // Le code mort a été vidé et le champ est neutralisé.
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('otp-code-field')),
    );
    expect(field.controller!.text, isEmpty);
    expect(field.enabled, isFalse);

    // « Se connecter » ne peut plus déclencher d'appel : pas de 429 en boucle.
    await _tap(tester, find.text('Se connecter'));
    expect(fake.verifyCalls, 1);

    // Le renvoi redemande bien un code et débloque l'écran.
    await _tap(tester, find.byKey(const ValueKey('otp-resend-button')));
    expect(fake.sendCalls, 2);
    expect(
        find.text('Un nouveau code vous a été envoyé par email.'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('otp-code-field')))
          .enabled,
      isTrue,
    );

    // Démonte l'arbre pour libérer les timers (compte à rebours, inactivité).
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('INVALID_OTP : on peut réessayer sans redemander de code',
      (tester) async {
    final fake = await _pumpLoginAtCodeStep(tester);
    fake.verifyError = ApiError(400, 'INVALID_OTP', 'Code OTP invalide');

    await _submitCode(tester, '111111');
    expect(fake.verifyCalls, 1);
    expect(find.text('Code OTP invalide'), findsOneWidget);

    // Champ vidé mais toujours actif : le challenge est vivant.
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('otp-code-field')),
    );
    expect(field.controller!.text, isEmpty);
    expect(field.enabled, isTrue);

    // Aucun renvoi n'a été demandé, et un second essai part bien.
    expect(fake.sendCalls, 1);
    await _submitCode(tester, '222222');
    expect(fake.verifyCalls, 2);

    await tester.pumpWidget(const SizedBox());
  });
}
