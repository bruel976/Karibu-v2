import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Design system « Karibu Dagoni » — portage exact des tokens de la version Web
/// (Karibu-client/src/styles.css). Dark = thème natif « deep water »,
/// Light = thème « thème clair ».
///
/// Mapping typographique (Inter, identique au Web) :
///   displayLarge  28/36 w600  ← display-lg   (titres de page)
///   headlineLarge 22/30 w600  ← headline-lg  (titres de modale)
///   headlineMedium 18/26 w500 ← headline-md  (titres de carte/section)
///   bodyLarge     16/24 w400  ← body-lg
///   bodyMedium    14/20 w400  ← body-md      (corps, listes)
///   bodySmall     13/18 w400  ← body-sm
///   labelLarge    14/20 w500  ← label-md     (boutons, labels, nav)
///   labelMedium   12/16 w500  ← caption (w500 pour chips)
///   labelSmall    11/14 w400  ← micro        (mini-badges)

const String kInterFont = 'Inter';

/// Tokens Karibu Dagoni absents du [ColorScheme] standard.
@immutable
class KaribuExtras extends ThemeExtension<KaribuExtras> {
  const KaribuExtras({
    required this.primaryFixed,
    required this.secondaryFixed,
    required this.tertiaryFixed,
    required this.warningContainer,
    required this.onWarningContainer,
    required this.glassFaint,
    required this.glass,
    required this.glassStrong,
    required this.glassHover,
    required this.glassHoverStrong,
    required this.glassBorder,
    required this.glassBorderStrong,
    required this.glassEdge,
    required this.overlay,
    required this.fieldBackground,
    required this.fieldBorder,
    required this.fieldFocusBorder,
    required this.focusRing,
    required this.washTop,
    required this.washMiddle,
    required this.washBottom,
    required this.gridLine,
    required this.chartGrid,
    required this.chartTooltipBackground,
  });

  /// fixed (badges haute visibilité)
  final Color primaryFixed; // dark #c3e0ff / light #c9e2ff
  final Color secondaryFixed; // dark #a5f5cb / light #a7f3cd
  final Color tertiaryFixed; // dark #eadcff / light #e9dcff

  /// warning (bannières, badges « suspendu »)
  final Color warningContainer; // dark #52450a / light #ffe9a2
  final Color onWarningContainer; // dark #ffe08a / light #241a00

  /// Échelle « verre aquatique »
  final Color glassFaint;
  final Color glass;
  final Color glassStrong;
  final Color glassHover;
  final Color glassHoverStrong;
  final Color glassBorder;
  final Color glassBorderStrong;

  /// Liseré 1px des surfaces glass
  final Color glassEdge;

  /// Scrim des modales
  final Color overlay;

  /// Champs de formulaire (surcharge globale des inputs, cf. Web)
  final Color fieldBackground;
  final Color fieldBorder;
  final Color fieldFocusBorder;
  final Color focusRing;

  /// Dégradé « wash » 135° des cartes glass (3 arrêts, cf. Web)
  final Color washTop;
  final Color washMiddle;
  final Color washBottom;

  /// Grille de fond (72px) — reprise atténuée de l'AnimatedGridBackground Web
  final Color gridLine;

  /// Charts
  final Color chartGrid;
  final Color chartTooltipBackground;

  @override
  KaribuExtras copyWith({
    Color? primaryFixed,
    Color? secondaryFixed,
    Color? tertiaryFixed,
    Color? warningContainer,
    Color? onWarningContainer,
    Color? glassFaint,
    Color? glass,
    Color? glassStrong,
    Color? glassHover,
    Color? glassHoverStrong,
    Color? glassBorder,
    Color? glassBorderStrong,
    Color? glassEdge,
    Color? overlay,
    Color? fieldBackground,
    Color? fieldBorder,
    Color? fieldFocusBorder,
    Color? focusRing,
    Color? washTop,
    Color? washMiddle,
    Color? washBottom,
    Color? gridLine,
    Color? chartGrid,
    Color? chartTooltipBackground,
  }) {
    return KaribuExtras(
      primaryFixed: primaryFixed ?? this.primaryFixed,
      secondaryFixed: secondaryFixed ?? this.secondaryFixed,
      tertiaryFixed: tertiaryFixed ?? this.tertiaryFixed,
      warningContainer: warningContainer ?? this.warningContainer,
      onWarningContainer: onWarningContainer ?? this.onWarningContainer,
      glassFaint: glassFaint ?? this.glassFaint,
      glass: glass ?? this.glass,
      glassStrong: glassStrong ?? this.glassStrong,
      glassHover: glassHover ?? this.glassHover,
      glassHoverStrong: glassHoverStrong ?? this.glassHoverStrong,
      glassBorder: glassBorder ?? this.glassBorder,
      glassBorderStrong: glassBorderStrong ?? this.glassBorderStrong,
      glassEdge: glassEdge ?? this.glassEdge,
      overlay: overlay ?? this.overlay,
      fieldBackground: fieldBackground ?? this.fieldBackground,
      fieldBorder: fieldBorder ?? this.fieldBorder,
      fieldFocusBorder: fieldFocusBorder ?? this.fieldFocusBorder,
      focusRing: focusRing ?? this.focusRing,
      washTop: washTop ?? this.washTop,
      washMiddle: washMiddle ?? this.washMiddle,
      washBottom: washBottom ?? this.washBottom,
      gridLine: gridLine ?? this.gridLine,
      chartGrid: chartGrid ?? this.chartGrid,
      chartTooltipBackground: chartTooltipBackground ?? this.chartTooltipBackground,
    );
  }

  @override
  KaribuExtras lerp(KaribuExtras? other, double t) {
    if (other == null) return this;
    return KaribuExtras(
      primaryFixed: Color.lerp(primaryFixed, other.primaryFixed, t)!,
      secondaryFixed: Color.lerp(secondaryFixed, other.secondaryFixed, t)!,
      tertiaryFixed: Color.lerp(tertiaryFixed, other.tertiaryFixed, t)!,
      warningContainer: Color.lerp(warningContainer, other.warningContainer, t)!,
      onWarningContainer: Color.lerp(onWarningContainer, other.onWarningContainer, t)!,
      glassFaint: Color.lerp(glassFaint, other.glassFaint, t)!,
      glass: Color.lerp(glass, other.glass, t)!,
      glassStrong: Color.lerp(glassStrong, other.glassStrong, t)!,
      glassHover: Color.lerp(glassHover, other.glassHover, t)!,
      glassHoverStrong: Color.lerp(glassHoverStrong, other.glassHoverStrong, t)!,
      glassBorder: Color.lerp(glassBorder, other.glassBorder, t)!,
      glassBorderStrong: Color.lerp(glassBorderStrong, other.glassBorderStrong, t)!,
      glassEdge: Color.lerp(glassEdge, other.glassEdge, t)!,
      overlay: Color.lerp(overlay, other.overlay, t)!,
      fieldBackground: Color.lerp(fieldBackground, other.fieldBackground, t)!,
      fieldBorder: Color.lerp(fieldBorder, other.fieldBorder, t)!,
      fieldFocusBorder: Color.lerp(fieldFocusBorder, other.fieldFocusBorder, t)!,
      focusRing: Color.lerp(focusRing, other.focusRing, t)!,
      washTop: Color.lerp(washTop, other.washTop, t)!,
      washMiddle: Color.lerp(washMiddle, other.washMiddle, t)!,
      washBottom: Color.lerp(washBottom, other.washBottom, t)!,
      gridLine: Color.lerp(gridLine, other.gridLine, t)!,
      chartGrid: Color.lerp(chartGrid, other.chartGrid, t)!,
      chartTooltipBackground: Color.lerp(chartTooltipBackground, other.chartTooltipBackground, t)!,
    );
  }
}

/// Rayons du design system Web : sm 4 · md 6 (contrôles) · lg 8 (cards shadcn)
/// · xl 12 (cards / champs) · xl2 16 (glass cards / modales) · xl3 24 (rail /
/// panneaux) · full (pills, badges).
class KaribuRadius {
  static const double sm = 4;
  static const double md = 6;
  static const double lg = 8;
  static const double xl = 12;
  static const double xl2 = 16;
  static const double xl3 = 24;
  static const BorderRadius full = BorderRadius.all(Radius.circular(999));
  static final BorderRadius rMd = BorderRadius.circular(md);
  static final BorderRadius rLg = BorderRadius.circular(lg);
  static final BorderRadius rXl = BorderRadius.circular(xl);
  static final BorderRadius rXl2 = BorderRadius.circular(xl2);
  static final BorderRadius rXl3 = BorderRadius.circular(xl3);
}

/// Ombres « glass » du Web.
class KaribuShadows {
  static List<BoxShadow> card(Brightness brightness) => [
        BoxShadow(
          color: brightness == Brightness.dark
              ? const Color(0x38000000) // 0 18px 45px rgba(0,0,0,0.22)
              : const Color(0x29172A47), // 0 18px 45px rgba(23,42,71,0.16)
          blurRadius: 45,
          offset: const Offset(0, 18),
        ),
      ];

  static List<BoxShadow> raised(Brightness brightness) => [
        BoxShadow(
          color: brightness == Brightness.dark
              ? const Color(0x38000000)
              : const Color(0x2E172A47),
          blurRadius: 60,
          offset: const Offset(0, 24),
        ),
      ];

  /// Halo des items de navigation actifs (glow 24px primary/24 %).
  static List<BoxShadow> glow(Color primary) => [
        BoxShadow(
          color: primary.withValues(alpha: 0.24),
          blurRadius: 24,
          spreadRadius: 0,
        ),
      ];
}

/// Durées/ courbes d'animation alignées sur le Web (transitions 180 ms ease,
/// dialogues 200 ms, sheets 320 ms, skeletons pulse 2 s).
class AppDurations {
  static const pressIn = Duration(milliseconds: 120);
  static const pressOut = Duration(milliseconds: 180);
  static const transition = Duration(milliseconds: 180);
  static const tooltip = Duration(milliseconds: 160);
  static const dropdown = Duration(milliseconds: 220);
  static const dialog = Duration(milliseconds: 200);
  static const sheet = Duration(milliseconds: 320);
  static const pageIn = Duration(milliseconds: 260);
  static const pulse = Duration(milliseconds: 2000);
}

class AppCurves {
  static const easeOut = Cubic(0.23, 1, 0.32, 1);
  static const easeInOut = Cubic(0.77, 0, 0.175, 1);
  static const drawer = Cubic(0.32, 0.72, 0, 1);
}

// ---------------------------------------------------------------------------
// DARK — « deep water » (thème natif du Web)
// ---------------------------------------------------------------------------

const ColorScheme _darkScheme = ColorScheme(
  brightness: Brightness.dark,
  primary: Color(0xFF9CC8FF),
  onPrimary: Color(0xFF06213C),
  primaryContainer: Color(0xFF1D4F80),
  onPrimaryContainer: Color(0xFFD2E8FF),
  secondary: Color(0xFF8BE6BD),
  onSecondary: Color(0xFF062117),
  secondaryContainer: Color(0xFF176B4A),
  onSecondaryContainer: Color(0xFFB6F8D3),
  tertiary: Color(0xFFD3B5FF),
  onTertiary: Color(0xFF24133E),
  tertiaryContainer: Color(0xFF5B3F85),
  onTertiaryContainer: Color(0xFFF0E5FF),
  error: Color(0xFFFFB4AB),
  onError: Color(0xFF3F0000),
  errorContainer: Color(0xFF7F2D2D),
  onErrorContainer: Color(0xFFFFD9D4),
  surface: Color(0xFF101729),
  onSurface: Color(0xFFEDF2FF),
  onSurfaceVariant: Color(0xFFAAB6CC),
  outline: Color(0xFF7F8CA6),
  outlineVariant: Color(0xFF34415C),
  surfaceDim: Color(0xFF080C17),
  surfaceBright: Color(0xFF1B2741),
  surfaceContainerLowest: Color(0xFF151D31),
  surfaceContainerLow: Color(0xFF111A2D),
  surfaceContainer: Color(0xFF19243A),
  surfaceContainerHigh: Color(0xFF202D46),
  surfaceContainerHighest: Color(0xFF2B3853),
  inverseSurface: Color(0xFFE1E8F7),
  onInverseSurface: Color(0xFF1A2233),
  inversePrimary: Color(0xFF2F638F),
  surfaceTint: Color(0xFF9CC8FF),
  shadow: Color(0xFF000000),
);

const KaribuExtras _darkExtras = KaribuExtras(
  primaryFixed: Color(0xFFC3E0FF),
  secondaryFixed: Color(0xFFA5F5CB),
  tertiaryFixed: Color(0xFFEADCFF),
  warningContainer: Color(0xFF52450A),
  onWarningContainer: Color(0xFFFFE08A),
  glassFaint: Color(0x0AFFFFFF), // rgba(255,255,255,0.04)
  glass: Color(0x0FFFFFFF), // rgba(255,255,255,0.06)
  glassStrong: Color(0x1AFFFFFF), // rgba(255,255,255,0.10)
  glassHover: Color(0x0DFFFFFF), // rgba(255,255,255,0.05)
  glassHoverStrong: Color(0x1AFFFFFF),
  glassBorder: Color(0x1AFFFFFF),
  glassBorderStrong: Color(0x26FFFFFF), // rgba(255,255,255,0.15)
  glassEdge: Color(0x29C3E0FF), // rgba(195,224,255,0.16)
  overlay: Color(0xCC020610), // rgba(2,6,16,0.8)
  fieldBackground: Color(0xB8080D1B), // rgba(8,13,27,0.72)
  fieldBorder: Color(0x47C3E0FF), // rgba(195,224,255,0.28)
  fieldFocusBorder: Color(0xCC9CC8FF), // rgba(156,200,255,0.8)
  focusRing: Color(0x249CC8FF), // rgba(156,200,255,0.14)
  washTop: Color(0x12FFFFFF), // blanc 7 % sur surface
  washMiddle: Color(0x06FFFFFF),
  washBottom: Color(0x0F6DA4D6), // bleu lagon 6 %
  gridLine: Color(0x1B9FC4FF), // rgba(159,196,255,0.105)
  chartGrid: Color(0xFF34415C),
  chartTooltipBackground: Color(0xFF17223A),
);

// ---------------------------------------------------------------------------
// LIGHT — « thème clair »
// ---------------------------------------------------------------------------

const ColorScheme _lightScheme = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFF2F638F),
  onPrimary: Color(0xFFFFFFFF),
  primaryContainer: Color(0xFFC9E2FF),
  onPrimaryContainer: Color(0xFF002E52),
  secondary: Color(0xFF186F4D),
  onSecondary: Color(0xFFFFFFFF),
  secondaryContainer: Color(0xFFA7F3CD),
  onSecondaryContainer: Color(0xFF032719),
  tertiary: Color(0xFF5D4387),
  onTertiary: Color(0xFFFFFFFF),
  tertiaryContainer: Color(0xFFE9DCFF),
  onTertiaryContainer: Color(0xFF251341),
  error: Color(0xFF903A33),
  onError: Color(0xFFFFFFFF),
  errorContainer: Color(0xFFFFDAD6),
  onErrorContainer: Color(0xFF38070A),
  surface: Color(0xFFFBFDFF),
  onSurface: Color(0xFF111C30),
  onSurfaceVariant: Color(0xFF44536D),
  outline: Color(0xFF73829C),
  outlineVariant: Color(0xFFC5D2E2),
  surfaceDim: Color(0xFFD8E2EE),
  surfaceBright: Color(0xFFFFFFFF),
  surfaceContainerLowest: Color(0xFFFFFFFF),
  surfaceContainerLow: Color(0xFFF5F9FD),
  surfaceContainer: Color(0xFFEEF4FA),
  surfaceContainerHigh: Color(0xFFE8EFF7),
  surfaceContainerHighest: Color(0xFFE2EAF3),
  inverseSurface: Color(0xFF2B3648),
  onInverseSurface: Color(0xFFF0F4FB),
  inversePrimary: Color(0xFF9CC8FF),
  surfaceTint: Color(0xFF2F638F),
  shadow: Color(0xFF000000),
);

const KaribuExtras _lightExtras = KaribuExtras(
  primaryFixed: Color(0xFFC9E2FF),
  secondaryFixed: Color(0xFFA7F3CD),
  tertiaryFixed: Color(0xFFE9DCFF),
  warningContainer: Color(0xFFFFE9A2),
  onWarningContainer: Color(0xFF241A00),
  glassFaint: Color(0x6BFFFFFF), // rgba(255,255,255,0.42)
  glass: Color(0x94FFFFFF), // rgba(255,255,255,0.58)
  glassStrong: Color(0xC7FFFFFF), // rgba(255,255,255,0.78)
  glassHover: Color(0x0D1C3A5E), // rgba(28,58,94,0.05)
  glassHoverStrong: Color(0x171C3A5E), // rgba(28,58,94,0.09)
  glassBorder: Color(0x2426466E), // rgba(38,70,110,0.14)
  glassBorderStrong: Color(0x3826466E), // rgba(38,70,110,0.22)
  glassEdge: Color(0x33203E64), // rgba(32,62,100,0.2)
  overlay: Color(0x6B101C30), // rgba(16,28,48,0.42)
  fieldBackground: Color(0xBFFFFFFF), // rgba(255,255,255,0.75)
  fieldBorder: Color(0x4026466E), // rgba(38,70,110,0.25)
  fieldFocusBorder: Color(0xD92F638F), // rgba(47,99,143,0.85)
  focusRing: Color(0x2E2F638F), // rgba(47,99,143,0.18)
  washTop: Color(0x80FFFFFF), // rgba(255,255,255,0.5)
  washMiddle: Color(0x42FFFFFF), // rgba(255,255,255,0.26)
  washBottom: Color(0x38BAD6F6), // rgba(186,214,246,0.22)
  gridLine: Color(0x1226466E), // rgba(38,70,110,0.07)
  chartGrid: Color(0xFFC5D2E2),
  chartTooltipBackground: Color(0xFFFFFFFF),
);

// ---------------------------------------------------------------------------
// Thèmes
// ---------------------------------------------------------------------------

TextTheme _karibuTextTheme(ColorScheme scheme) {
  final onSurface = scheme.onSurface;
  final onSurfaceVariant = scheme.onSurfaceVariant;
  return TextTheme(
    displayLarge: TextStyle(fontSize: 28, height: 36 / 28, fontWeight: FontWeight.w600, color: onSurface),
    displayMedium: TextStyle(fontSize: 26, height: 34 / 26, fontWeight: FontWeight.w600, color: onSurface),
    displaySmall: TextStyle(fontSize: 24, height: 32 / 24, fontWeight: FontWeight.w600, color: onSurface),
    headlineLarge: TextStyle(fontSize: 22, height: 30 / 22, fontWeight: FontWeight.w600, color: onSurface),
    headlineMedium: TextStyle(fontSize: 20, height: 28 / 20, fontWeight: FontWeight.w600, color: onSurface),
    headlineSmall: TextStyle(fontSize: 18, height: 26 / 18, fontWeight: FontWeight.w600, color: onSurface),
    titleLarge: TextStyle(fontSize: 18, height: 26 / 18, fontWeight: FontWeight.w500, color: onSurface),
    titleMedium: TextStyle(fontSize: 16, height: 24 / 16, fontWeight: FontWeight.w600, color: onSurface),
    titleSmall: TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: onSurface),
    bodyLarge: TextStyle(fontSize: 16, height: 24 / 16, fontWeight: FontWeight.w400, color: onSurface),
    bodyMedium: TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w400, color: onSurface),
    bodySmall: TextStyle(fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w400, color: onSurfaceVariant),
    labelLarge: TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500, color: onSurface),
    labelMedium: TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w500, color: onSurfaceVariant),
    labelSmall: TextStyle(fontSize: 11, height: 14 / 11, fontWeight: FontWeight.w400, color: onSurfaceVariant),
  );
}

ThemeData _buildKaribuTheme(ColorScheme scheme, KaribuExtras extras) {
  final isDark = scheme.brightness == Brightness.dark;
  final base = ThemeData(
    useMaterial3: true,
    brightness: scheme.brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: isDark ? const Color(0xFF090D1A) : const Color(0xFFE2EDF9),
    fontFamily: kInterFont,
    fontFamilyFallback: const ['Inter', 'Roboto', 'system-ui'],
    textTheme: _karibuTextTheme(scheme),
    splashFactory: InkSparkle.splashFactory,
    extensions: [extras],
  );

  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: kInterFont,
        fontSize: 18,
        height: 26 / 18,
        fontWeight: FontWeight.w600,
        color: scheme.onSurface,
      ),
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: KaribuRadius.rXl,
        side: BorderSide(color: extras.glassEdge),
      ),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant.withValues(alpha: 0.2), thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: extras.fieldBackground,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: TextStyle(color: scheme.onSurfaceVariant.withValues(alpha: 0.8)),
      labelStyle: TextStyle(color: scheme.onSurfaceVariant, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500),
      floatingLabelStyle: TextStyle(color: scheme.primary, fontSize: 14, fontWeight: FontWeight.w500),
      errorStyle: TextStyle(color: scheme.error, fontSize: 12, height: 16 / 12),
      border: OutlineInputBorder(
        borderRadius: KaribuRadius.rXl,
        borderSide: BorderSide(color: extras.fieldBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: KaribuRadius.rXl,
        borderSide: BorderSide(color: extras.fieldBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: KaribuRadius.rXl,
        borderSide: BorderSide(color: extras.fieldFocusBorder, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: KaribuRadius.rXl,
        borderSide: BorderSide(color: scheme.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: KaribuRadius.rXl,
        borderSide: BorderSide(color: scheme.error, width: 1.5),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: KaribuRadius.rXl,
        borderSide: BorderSide(color: extras.fieldBorder.withValues(alpha: 0.5)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        disabledBackgroundColor: scheme.primary.withValues(alpha: 0.12),
        disabledForegroundColor: scheme.onSurfaceVariant.withValues(alpha: 0.4),
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        shape: const RoundedRectangleBorder(borderRadius: KaribuRadius.full),
        textStyle: TextStyle(fontFamily: kInterFont, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        disabledBackgroundColor: scheme.primary.withValues(alpha: 0.12),
        disabledForegroundColor: scheme.onSurfaceVariant.withValues(alpha: 0.4),
        elevation: 0,
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        shape: const RoundedRectangleBorder(borderRadius: KaribuRadius.full),
        textStyle: TextStyle(fontFamily: kInterFont, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: scheme.onSurface,
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        shape: const RoundedRectangleBorder(borderRadius: KaribuRadius.full),
        side: BorderSide(color: extras.glassBorderStrong),
        backgroundColor: extras.glass,
        textStyle: TextStyle(fontFamily: kInterFont, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: scheme.primary,
        textStyle: TextStyle(fontFamily: kInterFont, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: scheme.onSurfaceVariant,
        minimumSize: const Size(44, 44),
        tapTargetSize: MaterialTapTargetSize.padded,
        shape: const RoundedRectangleBorder(borderRadius: KaribuRadius.full),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return scheme.outlineVariant;
        return scheme.surface;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return scheme.surfaceContainerHighest;
        if (states.contains(WidgetState.selected)) return scheme.primary;
        return scheme.outlineVariant;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) => Colors.transparent),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return scheme.primary;
        return Colors.transparent;
      }),
      side: BorderSide(color: scheme.primary, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(KaribuRadius.sm)),
      checkColor: WidgetStatePropertyAll(scheme.onPrimary),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return scheme.primary;
        return scheme.outline;
      }),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary, linearTrackColor: scheme.primary.withValues(alpha: 0.2)),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: KaribuRadius.rXl3,
        side: BorderSide(color: extras.glassEdge),
      ),
      titleTextStyle: TextStyle(fontFamily: kInterFont, fontSize: 22, height: 30 / 22, fontWeight: FontWeight.w600, color: scheme.onSurface),
      contentTextStyle: TextStyle(fontFamily: kInterFont, fontSize: 14, height: 20 / 14, color: scheme.onSurface),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      modalBarrierColor: extras.overlay,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(KaribuRadius.xl3)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: KaribuRadius.rMd,
        side: BorderSide(color: extras.glassEdge),
      ),
      labelTextStyle: WidgetStatePropertyAll(TextStyle(fontFamily: kInterFont, fontSize: 14, color: scheme.onSurface)),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      menuStyle: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(0),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: KaribuRadius.rMd, side: BorderSide(color: extras.glassEdge))),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: scheme.primary, borderRadius: KaribuRadius.rMd),
      textStyle: TextStyle(fontFamily: kInterFont, fontSize: 12, color: scheme.onPrimary),
      waitDuration: const Duration(milliseconds: 400),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: TextStyle(fontFamily: kInterFont, fontSize: 14, height: 20 / 14, color: scheme.onInverseSurface),
      actionTextColor: scheme.inversePrimary,
      shape: RoundedRectangleBorder(borderRadius: KaribuRadius.rLg),
      elevation: 0,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: extras.glass,
      selectedColor: scheme.primary.withValues(alpha: 0.15),
      labelStyle: TextStyle(fontFamily: kInterFont, fontSize: 12, height: 16 / 12, color: scheme.onSurface),
      side: BorderSide(color: extras.glassBorder),
      shape: const RoundedRectangleBorder(borderRadius: KaribuRadius.full),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: scheme.onSurface,
      unselectedLabelColor: scheme.onSurfaceVariant,
      indicator: BoxDecoration(
        color: scheme.surface,
        borderRadius: KaribuRadius.rMd,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08), blurRadius: 8)],
      ),
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.tab,
    ),
    textSelectionTheme: TextSelectionThemeData(cursorColor: scheme.primary, selectionColor: scheme.primary.withValues(alpha: 0.32), selectionHandleColor: scheme.primary),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}

ThemeData buildKaribuDarkTheme() => _buildKaribuTheme(_darkScheme, _darkExtras);
ThemeData buildKaribuLightTheme() => _buildKaribuTheme(_lightScheme, _lightExtras);

/// Alias conservé pour compatibilité : le Web est dark par défaut.
ThemeData buildAppTheme() => buildKaribuDarkTheme();

extension KaribuContext on BuildContext {
  /// Tokens Karibu Dagoni additionnels du thème actif.
  KaribuExtras get karibu => Theme.of(this).extension<KaribuExtras>()!;
}
