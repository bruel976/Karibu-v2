import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:karibu_dagoni/app/theme.dart';

/// Non-régression du design system « Karibu Dagoni » : le mobile doit porter
/// exactement les mêmes tokens que la version Web (styles.css de
/// Karibu-client). Toute dérive est une régression d'identité visuelle.
void main() {
  group('Thème sombre « deep water » (thème natif du Web)', () {
    final theme = buildKaribuDarkTheme();
    final scheme = theme.colorScheme;
    final extras = theme.extension<KaribuExtras>()!;

    test('palette primaire / secondaire / tertiaire', () {
      expect(scheme.primary, const Color(0xFF9CC8FF));
      expect(scheme.onPrimary, const Color(0xFF06213C));
      expect(scheme.primaryContainer, const Color(0xFF1D4F80));
      expect(scheme.secondary, const Color(0xFF8BE6BD));
      expect(scheme.onSecondary, const Color(0xFF062117));
      expect(scheme.secondaryContainer, const Color(0xFF176B4A));
      expect(scheme.tertiary, const Color(0xFFD3B5FF));
      expect(scheme.tertiaryContainer, const Color(0xFF5B3F85));
      expect(scheme.error, const Color(0xFFFFB4AB));
      expect(scheme.errorContainer, const Color(0xFF7F2D2D));
    });

    test('surfaces deep water', () {
      expect(theme.scaffoldBackgroundColor, const Color(0xFF090D1A));
      expect(scheme.surface, const Color(0xFF101729));
      expect(scheme.surfaceContainerLowest, const Color(0xFF151D31));
      expect(scheme.surfaceContainerLow, const Color(0xFF111A2D));
      expect(scheme.surfaceContainer, const Color(0xFF19243A));
      expect(scheme.surfaceContainerHigh, const Color(0xFF202D46));
      expect(scheme.surfaceContainerHighest, const Color(0xFF2B3853));
      expect(scheme.onSurface, const Color(0xFFEDF2FF));
      expect(scheme.onSurfaceVariant, const Color(0xFFAAB6CC));
      expect(scheme.outlineVariant, const Color(0xFF34415C));
    });

    test('tokens glass et champs', () {
      expect(extras.glass, const Color(0x0FFFFFFF));
      expect(extras.glassBorderStrong, const Color(0x26FFFFFF));
      expect(extras.glassEdge, const Color(0x29C3E0FF));
      expect(extras.overlay, const Color(0xCC020610));
      expect(extras.fieldBackground, const Color(0xB8080D1B));
      expect(extras.warningContainer, const Color(0xFF52450A));
      expect(extras.onWarningContainer, const Color(0xFFFFE08A));
    });

    test('typographie Inter — échelle du Web', () {
      expect(theme.textTheme.displayLarge!.fontFamily, 'Inter');
      final display = theme.textTheme.displayLarge!;
      expect(display.fontSize, 28);
      expect(display.height, closeTo(36 / 28, 0.01));
      expect(display.fontWeight, FontWeight.w600);

      final body = theme.textTheme.bodyMedium!;
      expect(body.fontSize, 14);
      expect(body.height, closeTo(20 / 14, 0.01));

      final label = theme.textTheme.labelLarge!;
      expect(label.fontSize, 14);
      expect(label.fontWeight, FontWeight.w500);

      final micro = theme.textTheme.labelSmall!;
      expect(micro.fontSize, 11);
    });
  });

  group('Thème clair « thème clair »', () {
    final theme = buildKaribuLightTheme();
    final scheme = theme.colorScheme;
    final extras = theme.extension<KaribuExtras>()!;

    test('palette et surfaces', () {
      expect(scheme.primary, const Color(0xFF2F638F));
      expect(scheme.onPrimary, const Color(0xFFFFFFFF));
      expect(scheme.secondary, const Color(0xFF186F4D));
      expect(scheme.tertiary, const Color(0xFF5D4387));
      expect(scheme.error, const Color(0xFF903A33));
      expect(theme.scaffoldBackgroundColor, const Color(0xFFE2EDF9));
      expect(scheme.surface, const Color(0xFFFBFDFF));
      expect(scheme.surfaceContainerLowest, const Color(0xFFFFFFFF));
      expect(scheme.onSurface, const Color(0xFF111C30));
      expect(scheme.onSurfaceVariant, const Color(0xFF44536D));
      expect(scheme.outlineVariant, const Color(0xFFC5D2E2));
      expect(extras.warningContainer, const Color(0xFFFFE9A2));
      expect(extras.fieldBackground, const Color(0xBFFFFFFF));
    });
  });

  test('les deux thèmes exposent les tokens Karibu', () {
    expect(buildKaribuDarkTheme().extension<KaribuExtras>(), isNotNull);
    expect(buildKaribuLightTheme().extension<KaribuExtras>(), isNotNull);
    expect(KaribuRadius.xl, 12);
    expect(KaribuRadius.xl2, 16);
    expect(KaribuRadius.xl3, 24);
    expect(AppDurations.transition, const Duration(milliseconds: 180));
  });
}
