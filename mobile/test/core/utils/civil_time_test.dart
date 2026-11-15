import 'package:flutter_test/flutter_test.dart';

import 'package:karibu_dagoni/core/utils/civil_time.dart';

/// Ces tests portent sur l'invariant central de `civil_time.dart` : **le fuseau
/// réglé sur l'appareil ne doit jamais influencer le résultat**.
///
/// Comment il est prouvé honnêtement en Dart
/// -----------------------------------------
/// Dart ne permet pas de changer le fuseau d'un processus en cours. Deux leviers
/// sont donc combinés :
///
/// 1. Toutes les entrées sont des **instants** désignés par leur epoch
///    (`DateTime.fromMillisecondsSinceEpoch`, sans `isUtc`), donc des `DateTime`
///    exprimés dans le fuseau *local du test*. Les valeurs attendues sont des
///    littéraux figés. Si une fonction lisait un champ local au lieu de
///    normaliser en UTC, ces assertions casseraient dès que `TZ` change.
/// 2. Le test `« ... quel que soit le fuseau »` compare explicitement les
///    variantes locale et UTC du même instant : elles doivent produire des
///    résultats identiques.
///
/// Pour compléter la preuve, la suite se lance sous plusieurs fuseaux :
///
/// ```sh
/// cd mobile
/// TZ=Indian/Mayotte flutter test test/core/utils/civil_time_test.dart
/// TZ=Europe/Paris   flutter test test/core/utils/civil_time_test.dart
/// TZ=UTC            flutter test test/core/utils/civil_time_test.dart
/// TZ=Pacific/Midway flutter test test/core/utils/civil_time_test.dart  # UTC-11
/// ```
void main() {
  group('décalage', () {
    test('Mayotte est à UTC+3, sans heure d\'été', () {
      expect(mayotteUtcOffsetMinutes, 180);
      expect(mayotteTimeZone, 'Indian/Mayotte');
    });

    test('le décalage est le même en janvier et en juillet', () {
      // Un territoire à heure d'été donnerait deux heures civiles différentes
      // pour un même instant UTC selon la saison. Pas Mayotte.
      expect(civilTime(DateTime.utc(2026, 1, 15, 6, 0)), '09:00');
      expect(civilTime(DateTime.utc(2026, 7, 15, 6, 0)), '09:00');
    });
  });

  group('lecture d\'un instant', () {
    test('jour, heure et mois civils d\'un instant UTC connu', () {
      final instant = DateTime.utc(2026, 7, 30, 5, 0);
      expect(civilDay(instant), '2026-07-30');
      expect(civilTime(instant), '08:00');
      expect(civilMonth(instant), '2026-07');
      expect(civilHour(instant), 8);
      expect(civilMinute(instant), 0);
    });

    test('22:30 UTC est déjà le lendemain à Mayotte', () {
      // C'est le cas qui datait les pointages de la veille côté serveur.
      final instant = DateTime.utc(2026, 7, 30, 22, 30);
      expect(civilDay(instant), '2026-07-31');
      expect(civilTime(instant), '01:30');
      expect(civilWeekday(instant), DateTime.friday); // 31/07/2026 = vendredi
    });

    test('01:00 UTC est encore le même jour à Mayotte, en matinée', () {
      final instant = DateTime.utc(2026, 7, 30, 1, 0);
      expect(civilDay(instant), '2026-07-30');
      expect(civilTime(instant), '04:00');
    });

    test('bascule de mois : 31/07 22:00 UTC → 1er août à Mayotte', () {
      final instant = DateTime.utc(2026, 7, 31, 22, 0);
      expect(civilDay(instant), '2026-08-01');
      expect(civilMonth(instant), '2026-08');
    });

    test('bascule d\'année : 31/12 21:30 UTC → 1er janvier à Mayotte', () {
      final instant = DateTime.utc(2026, 12, 31, 21, 30);
      expect(civilDay(instant), '2027-01-01');
      expect(civilTime(instant), '00:30');
    });

    test('le résultat est identique quel que soit le fuseau de l\'appareil', () {
      // Même instant, deux représentations : UTC, et le fuseau local du test.
      // Un jour ou une heure lus dans le fuseau de l'appareil différeraient.
      const epochMs = 1785538800000; // 2026-07-31T23:00:00Z
      final asUtc = DateTime.fromMillisecondsSinceEpoch(epochMs, isUtc: true);
      final asLocal = DateTime.fromMillisecondsSinceEpoch(epochMs);

      expect(asLocal.isUtc, isFalse);
      expect(civilDay(asLocal), civilDay(asUtc));
      expect(civilTime(asLocal), civilTime(asUtc));
      expect(civilMonth(asLocal), civilMonth(asUtc));
      expect(civilHour(asLocal), civilHour(asUtc));

      // Valeurs figées : elles ne dépendent d'aucun réglage machine.
      expect(civilDay(asLocal), '2026-08-01');
      expect(civilTime(asLocal), '02:00');
    });

    test('le jour civil courant est cohérent avec l\'instant courant', () {
      final now = DateTime.now();
      expect(civilDay(), civilDay(now));
      expect(civilMonth(), civilDay(now).substring(0, 7));
      expect(formatCalendarDay(civilDate(now)), civilDay(now));
      expect(formatCalendarMonth(civilMonthStart(now)), civilMonth(now));
    });
  });

  group('jour civil comme valeur calendaire', () {
    test('civilDate porte les composantes de Mayotte, pas de l\'appareil', () {
      final day = civilDate(DateTime.utc(2026, 7, 30, 22, 30));
      expect(day.year, 2026);
      expect(day.month, 7);
      expect(day.day, 31);
      expect(formatCalendarDay(day), '2026-07-31');
    });

    test('civilMonthStart renvoie le 1er du mois civil', () {
      final start = civilMonthStart(DateTime.utc(2026, 7, 31, 22, 0));
      expect(formatCalendarDay(start), '2026-08-01');
      expect(formatCalendarMonth(start), '2026-08');
    });

    test('formatCalendarDay est purement lexical (pas de conversion)', () {
      expect(formatCalendarDay(DateTime(2026, 1, 5)), '2026-01-05');
      expect(formatCalendarDay(DateTime(2026, 12, 31)), '2026-12-31');
      // Cohérent avec les DateTime.parse('YYYY-MM-DD') du reste du code.
      expect(formatCalendarDay(DateTime.parse('2026-03-09')), '2026-03-09');
    });
  });

  group('heure murale choisie → instant réel', () {
    test('exemple chiffré : 30/07/2026 08:00 à Mayotte = 05:00 UTC', () {
      final instant = instantFromCivil(2026, 7, 30, 8, 0);
      expect(instant.toUtc().toIso8601String(), '2026-07-30T05:00:00.000Z');

      // Aller-retour : le serveur relira exactement ce que l'employé a saisi.
      expect(civilDay(instant), '2026-07-30');
      expect(civilTime(instant), '08:00');
    });

    test('franchissement de minuit : 30/07 00:30 à Mayotte = 29/07 21:30 UTC',
        () {
      final instant = instantFromCivil(2026, 7, 30, 0, 30);
      expect(instant.toUtc().toIso8601String(), '2026-07-29T21:30:00.000Z');
      // L'instant tombe la veille en UTC, mais reste bien le 30 à Mayotte.
      expect(civilDay(instant), '2026-07-30');
      expect(civilTime(instant), '00:30');
    });

    test('fin de journée : 30/07 23:45 à Mayotte = 20:45 UTC le même jour', () {
      final instant = instantFromCivil(2026, 7, 30, 23, 45);
      expect(instant.toUtc().toIso8601String(), '2026-07-30T20:45:00.000Z');
      expect(civilDay(instant), '2026-07-30');
      expect(civilTime(instant), '23:45');
    });

    test('instantFromCalendarDay accepte la date du sélecteur telle quelle', () {
      // `showDatePicker` renvoie un DateTime calendaire à minuit local, et
      // `showTimePicker` un TimeOfDay : seules les composantes comptent.
      final picked = DateTime(2026, 7, 30);
      final instant = instantFromCalendarDay(picked, hour: 8, minute: 0);
      expect(instant.toUtc().toIso8601String(), '2026-07-30T05:00:00.000Z');
      expect(
        instant.toUtc(),
        instantFromCivil(2026, 7, 30, 8, 0).toUtc(),
      );
    });

    test('minuit par défaut', () {
      expect(
        instantFromCivil(2026, 7, 30).toUtc().toIso8601String(),
        '2026-07-29T21:00:00.000Z',
      );
    });

    test('aller-retour sur les 24 heures d\'une journée', () {
      for (var h = 0; h < 24; h++) {
        for (final m in [0, 17, 59]) {
          final instant = instantFromCivil(2026, 7, 30, h, m);
          expect(civilDay(instant), '2026-07-30', reason: 'h=$h m=$m');
          expect(
            civilTime(instant),
            '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}',
            reason: 'h=$h m=$m',
          );
        }
      }
    });
  });
}
