import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:karibu_dagoni/app/theme.dart';
import 'package:karibu_dagoni/features/login/login_screen.dart';

void main() {
  testWidgets('Login screen renders', (tester) async {
    await initializeDateFormatting('fr_FR');
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildKaribuDarkTheme(),
          home: const LoginScreen(),
        ),
      ),
    );

    expect(find.text('Karibu Dagoni'), findsOneWidget);

    // Test de fumée : on vérifie qu'une action principale est offerte, sans
    // figer le nombre de rendus. Le libellé était auparavant asserté à
    // 'Valider', qui n'a jamais existé dans cet écran — ce test était donc
    // rouge en permanence. `findsWidgets` (au moins un) évite de le rendre
    // fragile si la mise en page expose l'action à plusieurs endroits.
    expect(find.text('Se connecter'), findsWidgets);
  });
}
