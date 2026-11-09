import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Roles describe meaning, independently of screen, size, color or platform.
enum AppTextRole {
  display,
  screenTitle,
  sectionTitle,
  cardTitle,
  subtitle,
  body,
  bodyEmphasis,
  label,
  caption,
  button,
  navigation,
  /// Floating student tab-bar labels on glass (user-approved Nov 9): one step
  /// heavier than navigation so they stay crisp over the translucent material.
  tabBar,
  metric,
  badge,
  input,
  placeholder,
}

/// The single authority for app-owned font families and default role weights.
///
/// Owner-approved November 6, 2026: native iOS uses the system San Francisco
/// faces (SF Pro Text below 20pt, SF Pro Display at 20pt and above, the same
/// optical-size switch iOS itself makes). Every other target, including web on
/// iPhone, uses the bundled Inter, which shares SF Pro's proportions.
abstract final class AppTypography {
  /// Bundled family for Android, web and desktop.
  static const String kInterFontFamily = 'Inter';

  /// Flutter's iOS aliases for the system SF Pro Text / Display faces.
  static const String kIosTextFontFamily = 'CupertinoSystemText';
  static const String kIosDisplayFontFamily = 'CupertinoSystemDisplay';

  /// Point size where iOS switches from SF Pro Text to SF Pro Display.
  static const double kIosDisplayThreshold = 20;

  static String resolveFontFamily({
    required bool isWeb,
    required TargetPlatform platform,
    double? fontSize,
  }) {
    if (isWeb || platform != TargetPlatform.iOS) return kInterFontFamily;
    return (fontSize ?? 14) >= kIosDisplayThreshold
        ? kIosDisplayFontFamily
        : kIosTextFontFamily;
  }

  static String familyFor(double? fontSize) => resolveFontFamily(
    isWeb: kIsWeb,
    platform: defaultTargetPlatform,
    fontSize: fontSize,
  );

  // Missing glyphs and emoji continue through Flutter's platform fallback.
  static List<String> get fallback => const [];

  // Title-led hierarchy (user-approved Nov 9, supersedes the Nov 6 semibold
  // cap): page titles and card titles (e.g. scholarship names) are bold so
  // they lead; section titles, figures and tab-bar labels stay semibold so
  // amounts and section labels never outshine the title they belong to.
  static FontWeight weightFor(AppTextRole role) => switch (role) {
    AppTextRole.display ||
    AppTextRole.screenTitle ||
    AppTextRole.cardTitle => FontWeight.w700,
    AppTextRole.metric ||
    AppTextRole.sectionTitle ||
    AppTextRole.tabBar => FontWeight.w600,
    AppTextRole.button ||
    AppTextRole.bodyEmphasis ||
    AppTextRole.label ||
    AppTextRole.navigation ||
    AppTextRole.badge => FontWeight.w500,
    AppTextRole.subtitle ||
    AppTextRole.body ||
    AppTextRole.caption ||
    AppTextRole.input ||
    AppTextRole.placeholder => FontWeight.w400,
  };

  /// Fill even the Material slots that individual screens don't override.
  static TextTheme textTheme(TextTheme base) => base.copyWith(
    displayLarge: style(AppTextRole.display, base: base.displayLarge),
    displayMedium: style(AppTextRole.display, base: base.displayMedium),
    displaySmall: style(AppTextRole.display, base: base.displaySmall),
    headlineLarge: style(AppTextRole.screenTitle, base: base.headlineLarge),
    headlineMedium: style(AppTextRole.sectionTitle, base: base.headlineMedium),
    headlineSmall: style(AppTextRole.sectionTitle, base: base.headlineSmall),
    titleLarge: style(AppTextRole.screenTitle, base: base.titleLarge),
    titleMedium: style(AppTextRole.cardTitle, base: base.titleMedium),
    titleSmall: style(AppTextRole.cardTitle, base: base.titleSmall),
    bodyLarge: style(AppTextRole.body, base: base.bodyLarge),
    bodyMedium: style(AppTextRole.body, base: base.bodyMedium),
    bodySmall: style(AppTextRole.caption, base: base.bodySmall),
    labelLarge: style(AppTextRole.label, base: base.labelLarge),
    labelMedium: style(AppTextRole.label, base: base.labelMedium),
    labelSmall: style(AppTextRole.label, base: base.labelSmall),
  );

  /// Apply semantics while retaining the caller's existing visual geometry.
  /// No fontWeight/fontFamily argument: changes to those belong in this file.
  static TextStyle style(
    AppTextRole role, {
    TextStyle? base,
    Color? color,
    Color? backgroundColor,
    double? fontSize,
    FontStyle? fontStyle,
    double? letterSpacing,
    double? wordSpacing,
    TextBaseline? textBaseline,
    double? height,
    Locale? locale,
    Paint? foreground,
    Paint? background,
    List<Shadow>? shadows,
    List<FontFeature>? fontFeatures,
    TextDecoration? decoration,
    Color? decorationColor,
    TextDecorationStyle? decorationStyle,
    double? decorationThickness,
  }) => (base ?? const TextStyle()).copyWith(
    fontFamily: familyFor(fontSize ?? base?.fontSize),
    fontFamilyFallback: fallback,
    fontWeight: weightFor(role),
    color: color,
    backgroundColor: backgroundColor,
    fontSize: fontSize,
    fontStyle: fontStyle,
    letterSpacing:
        letterSpacing ??
        _defaultTracking(role, fontSize ?? base?.fontSize, base?.letterSpacing),
    wordSpacing: wordSpacing,
    textBaseline: textBaseline,
    height: height,
    locale: locale,
    foreground: foreground,
    background: background,
    shadows: shadows,
    fontFeatures:
        fontFeatures ??
        (role == AppTextRole.metric && base?.fontFeatures == null
            ? const [FontFeature.tabularFigures()]
            : null),
    decoration: decoration,
    decorationColor: decorationColor,
    decorationStyle: decorationStyle,
    decorationThickness: decorationThickness,
  );

  /// Large headings and figures get slightly tighter tracking (about -0.02em)
  /// so semibold reads crisp at size. Only applied when the caller and base
  /// style leave tracking unset.
  static double? _defaultTracking(
    AppTextRole role,
    double? fontSize,
    double? baseSpacing,
  ) {
    if (baseSpacing != null || fontSize == null || fontSize < 20) return null;
    return switch (role) {
      AppTextRole.display ||
      AppTextRole.screenTitle ||
      AppTextRole.sectionTitle ||
      AppTextRole.metric => -0.02 * fontSize,
      _ => null,
    };
  }
}
