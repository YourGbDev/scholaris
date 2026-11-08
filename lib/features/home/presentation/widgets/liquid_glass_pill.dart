import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'student_glass_refraction.dart';

/// Rim optics sample the backdrop; navigation content stays outside the filter.
class LiquidGlassPill extends StatelessWidget {
  const LiquidGlassPill({
    super.key,
    required this.child,
    this.tintOpacity = .44,
    this.coreBlur = 6.5,
  });

  final Widget child;
  final double tintOpacity;
  final double coreBlur;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return MediaQuery.highContrastOf(context)
        ? DecoratedBox(
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF161618) : Colors.white,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: dark ? const Color(0xFFEDEDED) : const Color(0xFF1C1C1E),
                width: 1.5,
              ),
            ),
            child: child,
          )
        : DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0A000000), // tight contact anchor shadow
                  blurRadius: 3,
                  offset: Offset(0, 1.5),
                ),
                BoxShadow(
                  color: Color(0x0D000000), // ambient depth
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: StudentGlassRefraction(
                enabled: true,
                radius: 999,
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: dark
                          ? const Color(0xFF3A3A3F)
                          : const Color(0xFFD4DAD7),
                      width: .75,
                    ),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Positioned.fill(
                        top: 10,
                        bottom: 10,
                        left: 10,
                        right: 10,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: BackdropFilter(
                            filter: ui.ImageFilter.blur(
                              sigmaX: coreBlur,
                              sigmaY: coreBlur,
                            ),
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: ClipPath(
                          clipper: const _GlassRimClipper(),
                          child: BackdropFilter(
                            filter: ui.ImageFilter.blur(
                              sigmaX: 1.5,
                              sigmaY: 11,
                            ),
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: ColoredBox(
                          color: dark
                              ? const Color(0xFF1E1E21).withValues(alpha: .72)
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
                                    ? const [
                                        Color(0x14FFFFFF),
                                        Color(0x14000000),
                                      ]
                                    : const [
                                        Color(0x40FFFFFF),
                                        Color(0x08000000),
                                      ],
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

class _GlassRimClipper extends CustomClipper<Path> {
  const _GlassRimClipper();

  @override
  Path getClip(Size size) {
    final outer = Offset.zero & size;
    final inset = size.shortestSide < 20 ? size.shortestSide / 2 : 10.0;
    return Path.combine(
      PathOperation.difference,
      Path()
        ..addRRect(RRect.fromRectAndRadius(outer, const Radius.circular(999))),
      Path()..addRRect(
        RRect.fromRectAndRadius(
          outer.deflate(inset),
          const Radius.circular(999),
        ),
      ),
    );
  }

  @override
  bool shouldReclip(_GlassRimClipper oldClipper) => false;
}
