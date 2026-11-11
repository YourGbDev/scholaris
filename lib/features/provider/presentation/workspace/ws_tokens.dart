// Provider workspace design tokens.
//
// Translated from the owner-approved "Scholarship Team Workspace" prototype
// (November 6, 2026): neutral canvas, hairline structure, one green for
// primary actions, color only where it carries status.

import 'package:flutter/material.dart';
import 'package:scholaris/shared/theme/scholaris_colors.dart';

/// Neutral ramp (matches the prototype's neutral-50..950).
abstract final class WsColors {
  static const n50 = Color(0xFFFAFAFA);
  static const n100 = Color(0xFFF5F5F5);
  static const n200 = Color(0xFFE5E5E5);
  static const n300 = Color(0xFFD4D4D4);
  static const n400 = Color(0xFFA3A3A3);
  static const n500 = Color(0xFF737373);
  static const n600 = Color(0xFF525252);
  static const n700 = Color(0xFF404040);
  static const n800 = Color(0xFF262626);
  static const n900 = Color(0xFF171717);
  static const n950 = Color(0xFF0A0A0A);

  // Scholaris Bridge Green (#0F4D2E, app + landing) and its tints.
  static const brand50 = Color(0xFFEEF5F0);
  static const brand100 = Color(0xFFDCEBE1);
  static const brand200 = Color(0xFFB9D7C4);
  static const brand500 = Color(0xFF2A7A4F); // dots, progress fills
  static const brand600 = Color(0xFF0F4D2E); // primary actions
  static const brand700 = Color(0xFF00351C); // primary hover, success text

  static const amber500 = Color(0xFFF59E0B);
  static const amber50 = Color(0xFFFFFBEB);
  static const amber700 = Color(0xFFB45309);
  static const sky500 = Color(0xFF0EA5E9);
  static const sky50 = Color(0xFFF0F9FF);
  static const sky600 = Color(0xFF0284C7);
  static const violet500 = Color(0xFF8B5CF6);
  static const red50 = Color(0xFFFEF2F2);
  static const red200 = Color(0xFFFECACA);
  static const red600 = Color(0xFFDC2626);
  static const red700 = Color(0xFFB91C1C);

  /// Sidebar canvas (neutral-50 at 60% over white).
  static const sidebar = Color(0xFFFCFCFC);

  /// Avatar tints: soft background + readable ink, picked by name hash.
  static const avatarTints = <(Color, Color)>[
    (Color(0xFFE8F0EC), Color(0xFF2F5A45)),
    (Color(0xFFECEBF5), Color(0xFF45407A)),
    (Color(0xFFF5ECE6), Color(0xFF7A4A2F)),
    (Color(0xFFE7EEF5), Color(0xFF2F4D7A)),
    (Color(0xFFF3EEE2), Color(0xFF6B5A2A)),
    (Color(0xFFF2E8EE), Color(0xFF6E3A57)),
  ];

  /// Program identity dots, assigned by stable index.
  static const programDots = <Color>[
    brand500,
    Color(0xFF3B82F6),
    Color(0xFFEA580C),
    violet500,
    Color(0xFF0D9488),
    Color(0xFFDB2777),
  ];
}

/// 4-pt spacing scale.
abstract final class WsSpace {
  static const double x1 = 4;
  static const double x2 = 8;
  static const double x3 = 12;
  static const double x4 = 16;
  static const double x5 = 20;
  static const double x6 = 24;
  static const double x8 = 32;
  static const double x10 = 40;

  /// Page gutters (prototype: px-10 pt-9).
  static const pageH = 40.0;
  static const pageTop = 36.0;
  static const pageHCompact = 20.0;
}

abstract final class WsRadius {
  static const control = 8.0; // buttons, inputs
  static const panel = 12.0; // bordered containers
  static const dialog = 16.0;
  static const pill = 999.0;
}

abstract final class WsMotion {
  /// Strong ease-out for UI responses (emil-design-eng).
  static const easeOut = Cubic(0.23, 1, 0.32, 1);

  /// Hover / color changes.
  static const hover = Duration(milliseconds: 120);

  /// Curve for hover color changes (emil-design-eng: color changes use ease).
  static const hoverCurve = Curves.ease;

  /// Button press scale.
  static const press = Duration(milliseconds: 120);

  /// Icon/card press scale (slightly slower than [press]).
  static const iconPress = Duration(milliseconds: 140);

  /// Route and view fades.
  static const quick = Duration(milliseconds: 180);

  /// Reverse of [quick].
  static const quickOut = Duration(milliseconds: 120);

  /// Programmatic scroll jumps.
  static const scroll = Duration(milliseconds: 240);
}

/// [c] fully transparent. Fade hover backgrounds from this instead of
/// [Colors.transparent], which is transparent *black*: lerping from it passes
/// through a darker gray mid-fade, which reads as a flicker.
Color wsClear(Color c) => c.withAlpha(0);

/// Hairline border used for every structural edge.
const kWsHairline = BorderSide(color: WsColors.n200);

/// Bordered panel: the prototype's `rounded-xl border border-neutral-200`.
///
/// Pass [context] so the default white fill and the hairline follow dark
/// mode. A caller-supplied [color] is used as is (callers adapt their own).
BoxDecoration wsPanel({Color? color, BuildContext? context}) {
  Color a(Color c) => context == null ? c : context.adapt(c);
  return BoxDecoration(
    color: color ?? a(Colors.white),
    borderRadius: BorderRadius.circular(WsRadius.panel),
    border: Border.fromBorderSide(BorderSide(color: a(WsColors.n200))),
  );
}

/// Subtle 1px lift for raised controls (secondary buttons, selected nav).
const kWsControlShadow = [
  BoxShadow(color: Color(0x0A000000), blurRadius: 2, offset: Offset(0, 1)),
];

const kWsSelectedShadow = [
  BoxShadow(color: Color(0x0F000000), spreadRadius: 1),
  BoxShadow(color: Color(0x0A000000), blurRadius: 2, offset: Offset(0, 1)),
];

/// Width at which the workspace switches to compact gutters.
const kWsCompactWidth = 1024.0;

double wsPageGutter(BuildContext context) =>
    MediaQuery.sizeOf(context).width < kWsCompactWidth
    ? WsSpace.pageHCompact
    : WsSpace.pageH;
