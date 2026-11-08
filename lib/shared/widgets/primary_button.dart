// lib/shared/widgets/primary_button.dart
//
// The primary Scholaris action button. Presents a loading spinner while
// [onPressed] is in flight, matching the auth/setup screens' existing look.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: loading ? null : onPressed,
      child: loading
          ? SizedBox(
              height: 20,
              width: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: context.adapt(Colors.white),
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20, color: context.adapt(Colors.white)),
                  const SizedBox(width: 8),
                ],
                Text(
                  label,
                  style: AppTypography.style(
                    AppTextRole.button,
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
    );
  }
}
