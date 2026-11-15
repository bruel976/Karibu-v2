import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Mode de thème de l'app, aligné sur le Web (dark par défaut, light
/// « lagon clair », system suit l'OS). Persisté dans SharedPreferences sous
/// la clé `karibu.themeMode` — équivalent du localStorage `karibu-theme`.
enum KaribuThemeMode { system, light, dark }

class ThemeModeController extends Notifier<KaribuThemeMode> {
  static const _prefKey = 'karibu.themeMode';

  @override
  KaribuThemeMode build() {
    _load();
    return KaribuThemeMode.system;
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefKey);
    final mode = switch (raw) {
      'light' => KaribuThemeMode.light,
      'dark' => KaribuThemeMode.dark,
      _ => KaribuThemeMode.system,
    };
    state = mode;
  }

  Future<void> set(KaribuThemeMode mode) async {
    state = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, mode.name);
  }

  /// Bascule dark ↔ light (le toggle du header Web).
  Future<void> toggle() async {
    final current = state == KaribuThemeMode.system
        ? (WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark
            ? KaribuThemeMode.dark
            : KaribuThemeMode.light)
        : state;
    await set(current == KaribuThemeMode.dark ? KaribuThemeMode.light : KaribuThemeMode.dark);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeController, KaribuThemeMode>(ThemeModeController.new);

ThemeMode toMaterialThemeMode(KaribuThemeMode mode) => switch (mode) {
      KaribuThemeMode.system => ThemeMode.system,
      KaribuThemeMode.light => ThemeMode.light,
      KaribuThemeMode.dark => ThemeMode.dark,
    };
