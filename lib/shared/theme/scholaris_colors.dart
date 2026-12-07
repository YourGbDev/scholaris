// lib/shared/theme/scholaris_colors.dart
//
// Semantic color tokens with light and dark values (user-approved Nov 9,
// 2026). Read them with `context.colors.<token>` instead of the legacy
// compile-time `k*` constants, so a widget follows the active brightness.
//
// Light values equal the existing constants in app_theme.dart exactly, so a
// migrated widget looks identical in light mode. Dark values use the approved
// near-black neutral palette: #0B0B0C canvas, #161618 cards, #26262A edges,
// lightened brand green, and desaturated status colors.
//
// Migration is screen by screen. Until every surface is migrated, dark mode is
// only offered when [kDarkModeAvailable] is on (see appearance_provider.dart).

import 'package:flutter/material.dart';

@immutable
class ScholarisColors extends ThemeExtension<ScholarisColors> {
  const ScholarisColors({
    required this.brightness,
    required this.background,
    required this.canvas,
    required this.surface,
    required this.surfaceSubtle,
    required this.divider,
    required this.cardBorder,
    required this.cardShadow,
    required this.textPrimary,
    required this.textSecondary,
    required this.textSupporting,
    required this.onSurface,
    required this.brand,
    required this.brandFill,
    required this.onBrand,
    required this.brandSoft,
    required this.brandSoftInk,
    required this.goldSurface,
    required this.goldInk,
    required this.goldWash,
    required this.infoSurface,
    required this.infoInk,
    required this.urgentSurface,
    required this.urgentInk,
    required this.urgentBorder,
    required this.error,
    required this.errorSoft,
    required this.tagBackground,
    required this.tagForeground,
    required this.inverseSurface,
    required this.onInverseSurface,
  });

  final Brightness brightness;

  /// Scaffold background for screens that don't set their own canvas.
  final Color background;

  /// Page canvas (white in light mode, per the quiet-surfaces rule).
  final Color canvas;

  /// Full-size cards, sheets and dialogs.
  final Color surface;

  /// Quiet inset rows, icon wells and chips.
  final Color surfaceSubtle;
  final Color divider;

  /// The crisp neutral card and field edge.
  final Color cardBorder;
  final Color cardShadow;

  final Color textPrimary;
  final Color textSecondary;
  final Color textSupporting;
  final Color onSurface;

  /// Brand green for text, icons, links and progress.
  final Color brand;

  /// Brand green for filled primary buttons (kept dark enough for [onBrand]).
  final Color brandFill;
  final Color onBrand;

  /// Soft green well and the ink that sits on it.
  final Color brandSoft;
  final Color brandSoftInk;

  /// Gold "opportunity" well, its ink, and a fainter wash.
  final Color goldSurface;
  final Color goldInk;
  final Color goldWash;

  /// Informational navy well and ink.
  final Color infoSurface;
  final Color infoInk;

  /// Deadline urgency.
  final Color urgentSurface;
  final Color urgentInk;
  final Color urgentBorder;

  final Color error;
  final Color errorSoft;

  final Color tagBackground;
  final Color tagForeground;

  /// Snackbars and other inverted chrome.
  final Color inverseSurface;
  final Color onInverseSurface;

  bool get isDark => brightness == Brightness.dark;

  BorderSide get hairline => BorderSide(color: cardBorder, width: 0.75);

  /// The shared full-size content card (see AGENTS.md "content-card surfaces").
  BoxDecoration get cardDecoration => BoxDecoration(
    color: surface,
    borderRadius: const BorderRadius.all(Radius.circular(26)),
    border: Border.fromBorderSide(hairline),
    boxShadow: [
      BoxShadow(color: cardShadow, blurRadius: 16, offset: const Offset(0, 4)),
    ],
  );

  static const light = ScholarisColors(
    brightness: Brightness.light,
    background: Color(0xFFF8FAF8),
    canvas: Color(0xFFFFFFFF),
    surface: Color(0xFFFFFFFF),
    surfaceSubtle: Color(0xFFF6F6F6),
    divider: Color(0xFFE8E8E8),
    cardBorder: Color(0xFFE2E4E3),
    cardShadow: Color(0x08000000),
    textPrimary: Color(0xFF111827),
    textSecondary: Color(0xFF404942),
    textSupporting: Color(0xFF626C65),
    onSurface: Color(0xFF161C27),
    brand: Color(0xFF0F4D2E),
    brandFill: Color(0xFF0F4D2E),
    onBrand: Color(0xFFFFFFFF),
    brandSoft: Color(0xFFB3F1C6),
    brandSoftInk: Color(0xFF0F4D2E),
    goldSurface: Color(0xFFFFDEA3),
    goldInk: Color(0xFF5D4200),
    goldWash: Color(0xFFFEF3D6),
    infoSurface: Color(0xFFD2E4FF),
    infoInk: Color(0xFF001C38),
    urgentSurface: Color(0xFFFFF0EE),
    urgentInk: Color(0xFFC62828),
    urgentBorder: Color(0xFFE8B9B3),
    error: Color(0xFFBA1A1A),
    errorSoft: Color(0x14BA1A1A),
    tagBackground: Color(0xFFEAEAEA),
    tagForeground: Color(0xFF374151),
    inverseSurface: Color(0xFF161C27),
    onInverseSurface: Color(0xFFFFFFFF),
  );

  static const dark = ScholarisColors(
    brightness: Brightness.dark,
    background: Color(0xFF0B0B0C),
    canvas: Color(0xFF0B0B0C),
    surface: Color(0xFF161618),
    surfaceSubtle: Color(0xFF1E1E21),
    divider: Color(0xFF26262A),
    cardBorder: Color(0xFF26262A),
    cardShadow: Color(0x00000000),
    textPrimary: Color(0xFFEDEDED),
    textSecondary: Color(0xFFCFCFD3),
    textSupporting: Color(0xFFA1A1A1),
    onSurface: Color(0xFFEDEDED),
    brand: Color(0xFF4CA675),
    brandFill: Color(0xFF4CA675),
    onBrand: Color(0xFF0B0B0C),
    brandSoft: Color(0xFF173A28),
    brandSoftInk: Color(0xFF8FD3AC),
    goldSurface: Color(0xFF3A2C0A),
    goldInk: Color(0xFFF3C766),
    goldWash: Color(0xFF2A2210),
    infoSurface: Color(0xFF15253A),
    infoInk: Color(0xFFA9C8F0),
    urgentSurface: Color(0xFF3A1614),
    urgentInk: Color(0xFFFF8A80),
    urgentBorder: Color(0xFF5C2A26),
    error: Color(0xFFFFB4AB),
    errorSoft: Color(0x29FFB4AB),
    tagBackground: Color(0xFF2A2A2E),
    tagForeground: Color(0xFFD4D4D8),
    inverseSurface: Color(0xFFEDEDED),
    onInverseSurface: Color(0xFF111827),
  );

  @override
  ScholarisColors copyWith() => this;

  @override
  ScholarisColors lerp(ScholarisColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return ScholarisColors(
      brightness: t < 0.5 ? brightness : other.brightness,
      background: l(background, other.background),
      canvas: l(canvas, other.canvas),
      surface: l(surface, other.surface),
      surfaceSubtle: l(surfaceSubtle, other.surfaceSubtle),
      divider: l(divider, other.divider),
      cardBorder: l(cardBorder, other.cardBorder),
      cardShadow: l(cardShadow, other.cardShadow),
      textPrimary: l(textPrimary, other.textPrimary),
      textSecondary: l(textSecondary, other.textSecondary),
      textSupporting: l(textSupporting, other.textSupporting),
      onSurface: l(onSurface, other.onSurface),
      brand: l(brand, other.brand),
      brandFill: l(brandFill, other.brandFill),
      onBrand: l(onBrand, other.onBrand),
      brandSoft: l(brandSoft, other.brandSoft),
      brandSoftInk: l(brandSoftInk, other.brandSoftInk),
      goldSurface: l(goldSurface, other.goldSurface),
      goldInk: l(goldInk, other.goldInk),
      goldWash: l(goldWash, other.goldWash),
      infoSurface: l(infoSurface, other.infoSurface),
      infoInk: l(infoInk, other.infoInk),
      urgentSurface: l(urgentSurface, other.urgentSurface),
      urgentInk: l(urgentInk, other.urgentInk),
      urgentBorder: l(urgentBorder, other.urgentBorder),
      error: l(error, other.error),
      errorSoft: l(errorSoft, other.errorSoft),
      tagBackground: l(tagBackground, other.tagBackground),
      tagForeground: l(tagForeground, other.tagForeground),
      inverseSurface: l(inverseSurface, other.inverseSurface),
      onInverseSurface: l(onInverseSurface, other.onInverseSurface),
    );
  }
}

extension ScholarisColorsContext on BuildContext {
  /// The active semantic palette. Falls back to light for widgets built
  /// outside a Scholaris theme (for example isolated widget tests).
  ScholarisColors get colors =>
      Theme.of(this).extension<ScholarisColors>() ?? ScholarisColors.light;

  /// A legacy one-off light color, adapted to the active brightness.
  ///
  /// Returns [light] unchanged in light mode. In dark mode it returns
  /// [scholarisDarkVariant], which keeps foreground/background pairs readable.
  /// Prefer a named [ScholarisColors] token for anything shared.
  Color adapt(Color light) => colors.isDark ? scholarisDarkVariant(light) : light;
}

final Map<int, Color> _darkVariants = {};

/// Dark-mode counterpart of a light-mode color (approved near-black palette).
///
/// - Neutrals flip lightness: white → card `#161618`, light grays → inset and
///   edge grays, dark text → light text.
/// - Brand green inks/fills become the dark-mode brand green.
/// - Saturated dark and mid colors (inks, status dots) get lighter and calmer.
/// - Pale tints become muted dark tints of the same hue.
/// - Translucent black (shadows, scrims) is kept; other alphas are preserved.
Color scholarisDarkVariant(Color light) {
  final key = light.toARGB32();
  return _darkVariants[key] ??= _computeDarkVariant(light);
}

// Slightly above 4.5 to absorb 8-bit rounding in toColor().
const double _inkMinContrast = 4.55;

double _contrastRatio(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

Color _computeDarkVariant(Color c) {
  final a = c.a;
  if (a == 0) return c;
  final rgb = c.withValues(alpha: 1).toARGB32() & 0xFFFFFF;
  // Translucent black is depth (shadows/scrims), which stays black.
  if (rgb == 0 && a < 1) return c;
  const dark = ScholarisColors.dark;
  const brandInks = {0x0F4D2E, 0x00351C, 0x145131, 0x1F6338, 0x2A7A4F};
  if (brandInks.contains(rgb)) return dark.brand.withValues(alpha: a);

  final hsl = HSLColor.fromColor(c.withValues(alpha: 1));
  final l = hsl.lightness;
  final s = hsl.saturation;
  final neutral = s < 0.18 || l > 0.97 || l < 0.03;

  double flip(double l) {
    // Light-mode lightness → dark-mode lightness, matched to the palette:
    // white→card, #F6F6F6→inset, #E8E8E8→edge, mid gray→supporting text,
    // dark gray→secondary text, near-black→primary text.
    const points = <(double, double)>[
      (0.0, 0.94),
      (0.11, 0.92),
      (0.27, 0.81),
      (0.46, 0.64),
      (0.64, 0.42),
      (0.83, 0.22),
      (0.91, 0.16),
      (0.965, 0.12),
      (1.0, 0.09),
    ];
    for (var i = 1; i < points.length; i++) {
      final (x0, y0) = points[i - 1];
      final (x1, y1) = points[i];
      if (l <= x1) return y0 + (y1 - y0) * ((l - x0) / (x1 - x0));
    }
    return points.last.$2;
  }

  final HSLColor out;
  if (neutral) {
    out = hsl.withLightness(flip(l)).withSaturation(s * 0.5);
  } else if (l < 0.62) {
    // Saturated ink or status color: lift it so it reads on dark surfaces.
    var lifted = hsl
        .withLightness((0.60 + (0.5 - l) * 0.2).clamp(0.52, 0.72))
        .withSaturation((s * 0.75).clamp(0.0, 0.85));
    // Blue/violet hues are perceptually darker at equal HSL lightness, so keep
    // lifting until the ink clears WCAG AA (4.5:1) on the dark card.
    while (lifted.lightness < 0.95 &&
        _contrastRatio(lifted.toColor(), dark.surface) < _inkMinContrast) {
      lifted = lifted.withLightness((lifted.lightness + 0.01).clamp(0.0, 1.0));
    }
    out = lifted;
  } else {
    // Pale tint: a muted dark well of the same hue.
    out = hsl.withLightness(flip(l)).withSaturation((s * 0.45).clamp(0.0, 0.5));
  }
  return out.toColor().withValues(alpha: a);
}
