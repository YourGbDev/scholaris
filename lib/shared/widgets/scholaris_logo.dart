// lib/shared/widgets/scholaris_logo.dart
//
// The official Scholaris brand header logo:
// A brand-green rounded-square badge holding the ScholarisMark (cap + gold
// tassel, Nov 9), paired with the Scholaris wordmark.
// Used consistently across every screen.

import 'package:scholaris/shared/widgets/scholaris_mark.dart';
import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class ScholarisLogo extends StatelessWidget {
  const ScholarisLogo({
    super.key,
    this.badgeSize = 34.0,
    this.iconSize = 20.0,
    this.fontSize = 22.0,
    this.badgeRadius = 8.0,
    this.showWordmark = true,
    this.textColor,
    this.compact = false,
  });

  /// The dimension (width/height) of the rounded-square badge.
  final double badgeSize;

  /// Unused since the Nov 9 mark (sized from [badgeSize]); kept so existing
  /// callers compile.
  final double iconSize;

  /// Font size of the Scholaris wordmark.
  final double fontSize;

  /// Corner radius of the badge.
  final double badgeRadius;

  /// Whether to show the Scholaris text next to the badge.
  final bool showWordmark;

  /// Wordmark text color (defaults to kPrimary).
  final Color? textColor;

  /// Compact header presentation variant.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final effectiveBadgeSize = compact ? 28.0 : badgeSize;
    final effectiveFontSize = compact ? 18.0 : fontSize;
    final effectiveRadius = compact ? 7.0 : badgeRadius;

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: effectiveBadgeSize,
          height: effectiveBadgeSize,
          decoration: BoxDecoration(
            color: context.colors.brand,
            borderRadius: BorderRadius.circular(effectiveRadius),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1A0F4D2E),
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          alignment: Alignment.center,
          // Nov 9 brand mark: cap with a gold tassel.
          child: ExcludeSemantics(
            child: ScholarisMark(
              color: context.colors.onBrand,
              size: effectiveBadgeSize * .78,
            ),
          ),
        ),
        if (showWordmark) ...[
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              'Scholaris',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.style(
                AppTextRole.label,
                fontSize: effectiveFontSize,
                color: textColor ?? context.colors.brand,
                height: 1.1,
                letterSpacing: ((effectiveFontSize) >= 24 ? -.4 : -.15),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
