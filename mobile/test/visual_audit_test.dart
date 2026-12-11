@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:karibu_dagoni/app/theme.dart';
import 'package:karibu_dagoni/features/login/login_screen.dart';
import 'package:karibu_dagoni/shared/widgets/app_header.dart';
import 'package:karibu_dagoni/shared/widgets/bottom_nav.dart';
import 'package:karibu_dagoni/shared/widgets/glass_card.dart';
import 'package:karibu_dagoni/shared/widgets/info_banner.dart';
import 'package:karibu_dagoni/shared/widgets/karibu_button.dart';
import 'package:karibu_dagoni/shared/widgets/karibu_fields.dart';
import 'package:karibu_dagoni/shared/widgets/kpi_card.dart';
import 'package:karibu_dagoni/shared/widgets/status_badge.dart';
import 'package:karibu_dagoni/shared/widgets/karibu_scaffold.dart';
import 'package:karibu_dagoni/shared/widgets/states.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Audit visuel du design system « Karibu Dagoni » : génère des captures PNG
/// (dark + light) pour revue manuelle — lancer avec `flutter test
/// test/visual_audit_test.dart --update-goldens` puis lire les PNG dans
/// test/goldens/.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting('fr_FR');
    final fontLoader = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/fonts/Inter-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Inter-Medium.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Inter-SemiBold.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Inter-Bold.ttf'));
    await fontLoader.load();
  });

  Future<void> capture(
    WidgetTester tester,
    String name,
    ThemeData theme,
    Widget child, {
    Size size = const Size(390, 844),
  }) async {
    await tester.binding.setSurfaceSize(size);
    await tester.pumpWidget(MaterialApp(theme: theme, home: child));
    // pump simple : la galerie contient des animations infinies (spinner).
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 100));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/$name.png'),
    );
    await tester.binding.setSurfaceSize(null);
  }

  testWidgets('capture login — dark et light', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await capture(tester, 'login_dark', buildKaribuDarkTheme(),
        const ProviderScope(child: LoginScreen()));
    await capture(tester, 'login_light', buildKaribuLightTheme(),
        const ProviderScope(child: LoginScreen()));
  });

  testWidgets('capture galerie design system — dark et light', (tester) async {
    Widget gallery() => ProviderScope(child: KaribuScaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const AppHeader(title: 'Karibu Dagoni', showLogo: true),
                const SizedBox(height: 16),
                const KaribuTextField(
                  label: 'Adresse email',
                  hint: 'vous@exemple.fr',
                  icon: LucideIcons.mail,
                ),
                const SizedBox(height: 16),
                const Row(children: [
                  Expanded(child: KaribuButton(label: 'Se connecter', onPressed: null)),
                  SizedBox(width: 12),
                  Expanded(
                    child: KaribuButton(
                      label: 'Annuler',
                      variant: KaribuButtonVariant.glass,
                      onPressed: null,
                    ),
                  ),
                ]),
                const SizedBox(height: 16),
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Titre de section', style: headlineStyle()),
                      const SizedBox(height: 8),
                      const Text(
                        'Carte glass avec liseré et ombre douce, fond wash 135° comme sur le Web.',
                      ),
                      const SizedBox(height: 12),
                      const Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          StatusBadge(label: 'Complet', tone: StatusTone.success),
                          StatusBadge(label: 'En cours', tone: StatusTone.info),
                          StatusBadge(label: 'Anomalie', tone: StatusTone.error),
                          StatusBadge(label: 'Suspendu', tone: StatusTone.warning),
                          StatusBadge(label: 'Inactif', tone: StatusTone.neutral),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const Row(
                  children: [
                    Expanded(
                      child: KpiCard(
                        label: 'Heures ce mois',
                        value: '142 h',
                        icon: LucideIcons.clock,
                        tone: KpiTone.primary,
                      ),
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: KpiCard(
                        label: 'Anomalies',
                        value: '3',
                        icon: LucideIcons.circleAlert,
                        tone: KpiTone.error,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const InfoBanner(
                  message: 'Feuille de temps signée et envoyée.',
                  tone: InfoBannerTone.success,
                  autoDismiss: false,
                ),
                const SizedBox(height: 8),
                const InfoBanner(
                  message: 'Pointage refusé par le serveur.',
                  tone: InfoBannerTone.error,
                  autoDismiss: false,
                ),
                const SizedBox(height: 16),
                const KaribuBottomNav(
                  destinations: [
                    KaribuNavDestination(id: 'a', label: 'Accueil', icon: LucideIcons.house),
                    KaribuNavDestination(id: 'b', label: 'Feuille', icon: LucideIcons.calendarDays),
                    KaribuNavDestination(id: 'c', label: 'Profil', icon: LucideIcons.userCircle),
                  ],
                  selectedIndex: 0,
                  onTap: _noop,
                ),
                const SizedBox(height: 24),
                const Center(child: KaribuSpinner()),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ));

    await capture(tester, 'gallery_dark', buildKaribuDarkTheme(), gallery());
    await capture(tester, 'gallery_light', buildKaribuLightTheme(), gallery());
  });
}

TextStyle headlineStyle() =>
    const TextStyle(fontSize: 18, height: 26 / 18, fontWeight: FontWeight.w500);

void _noop(int _) {}
