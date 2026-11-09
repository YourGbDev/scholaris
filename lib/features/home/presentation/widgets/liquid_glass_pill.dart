import 'package:flutter/material.dart';

/// Floating capsule surface for the student dock, its collapsed pill and the
/// header shortcuts.
///
/// User-approved November 9: a solid surface in both modes (no blur, sheen or
/// gradient rim). The glass effects added little on a white or near-black
/// canvas, read as a muddy gradient in dark mode and cost GPU time. With no
/// drop shadow, a clearly visible 1.2px gray outline defines the floating
/// edge. High contrast swaps in a stronger outline.
///
/// The class keeps its name and the `tintOpacity`/`coreBlur` parameters so
/// existing call sites compile; they no longer change the rendering.
class LiquidGlassPill extends StatelessWidget {
  const LiquidGlassPill({
    super.key,
    required this.child,
    this.tintOpacity = .88,
    this.coreBlur = 12,
  });

  final Widget child;

  /// Unused since the solid surface (Nov 9); kept for call-site compatibility.
  final double tintOpacity;

  /// Unused since the solid surface (Nov 9); kept for call-site compatibility.
  final double coreBlur;

  static const Color lightFill = Colors.white;
  static const Color lightEdge = Color(0xFFD3D8D6);
  static const Color darkFill = Color(0xFF1C1C1F);
  static const Color darkEdge = Color(0xFF3A3A40);

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final highContrast = MediaQuery.highContrastOf(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: highContrast
            ? (dark ? const Color(0xFF161618) : Colors.white)
            : (dark ? darkFill : lightFill),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: highContrast
              ? (dark ? const Color(0xFFEDEDED) : const Color(0xFF1C1C1E))
              : (dark ? darkEdge : lightEdge),
          width: highContrast ? 1.5 : 1.2,
        ),
      ),
      child: ClipRRect(borderRadius: BorderRadius.circular(999), child: child),
    );
  }
}
