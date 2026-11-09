import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'student_glass_refraction.dart';

/// Floating liquid-glass material for the student dock and header shortcuts.
///
/// User-approved November 9 refresh (Apple materials guidance): the whole
/// surface blurs and slightly saturates what scrolls underneath, a light tint
/// keeps it a functional layer, and a bright top rim reads as light catching
/// the material. A neutral outer edge keeps it visible on white canvases.
/// High contrast swaps in a solid, outlined surface.
class LiquidGlassPill extends StatelessWidget {
  const LiquidGlassPill({
    super.key,
    required this.child,
    this.tintOpacity = .88,
    this.coreBlur = 12,
  });

  final Widget child;
  final double tintOpacity;
  final double coreBlur;

  static const List<double> _saturate = [
    // Saturation 1.5 keeps colors behind the glass lively rather than muddy.
    1.3891, -.3577, -.0314, 0, 0,
    -.1109, 1.1423, -.0314, 0, 0,
    -.1109, -.3577, 1.4686, 0, 0,
    0, 0, 0, 1, 0,
  ];

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (MediaQuery.highContrastOf(context)) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF161618) : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: dark ? const Color(0xFFEDEDED) : const Color(0xFF1C1C1E),
            width: 1.5,
          ),
        ),
        child: child,
      );
    }
    return DecoratedBox(
      // No drop shadow (user-approved Nov 9): a bright surface and a soft
      // gray outline separate the bar from the canvas.
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(999)),
      child: CustomPaint(
        foregroundPainter: _GlassRimPainter(dark: dark),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: StudentGlassRefraction(
            enabled: true,
            radius: 999,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: BackdropFilter(
                    filter: ui.ImageFilter.compose(
                      outer: const ui.ColorFilter.matrix(_saturate),
                      inner: ui.ImageFilter.blur(
                        sigmaX: coreBlur,
                        sigmaY: coreBlur,
                        tileMode: TileMode.mirror,
                      ),
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
                Positioned.fill(
                  child: ColoredBox(
                    color: dark
                        ? const Color(0xFF1C1C1F).withValues(alpha: .6)
                        : Colors.white.withValues(alpha: tintOpacity),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: dark
                              ? const [Color(0x1FFFFFFF), Color(0x00FFFFFF)]
                              : const [Color(0x66FFFFFF), Color(0x00FFFFFF)],
                        ),
                      ),
                    ),
                  ),
                ),
                child,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Neutral outer edge plus an inner specular rim that is brightest on top.
class _GlassRimPainter extends CustomPainter {
  const _GlassRimPainter({required this.dark});

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final radius = Radius.circular(size.shortestSide / 2);
    final outer = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(.5),
      radius,
    );
    canvas.drawRRect(
      outer,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        // Soft gray outline, still visible on white (AGENTS: glass keeps a rim).
        ..color = dark ? const Color(0xFF333338) : const Color(0xFFE2E5E4),
    );
    final inner = outer.deflate(1);
    canvas.drawRRect(
      inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark
              ? const [Color(0x47FFFFFF), Color(0x00FFFFFF), Color(0x14FFFFFF)]
              : const [Color(0xF2FFFFFF), Color(0x33FFFFFF), Color(0x80FFFFFF)],
          stops: const [0, .55, 1],
        ).createShader(inner.outerRect),
    );
  }

  @override
  bool shouldRepaint(_GlassRimPainter old) => old.dark != dark;
}
