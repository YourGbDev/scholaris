import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/app_typography.dart';

/// A calm "this is on the way" notice for features that are visible in the
/// app but not live yet (owner, Nov 10: QR scanning and document upload).
Future<void> showComingSoonDialog(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String message,
}) => showDialog<void>(
  context: context,
  builder: (dialogContext) {
    final colors = dialogContext.colors;
    return AlertDialog(
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      icon: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: colors.brandSoft,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(icon, color: colors.brandSoftInk, size: 26),
      ),
      title: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: colors.surfaceSubtle,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              'Coming soon',
              style: AppTypography.style(
                AppTextRole.badge,
                fontSize: 12,
                color: colors.textSupporting,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTypography.style(
              AppTextRole.sectionTitle,
              fontSize: 19,
              height: 1.3,
              color: colors.textPrimary,
            ),
          ),
        ],
      ),
      content: Text(
        message,
        textAlign: TextAlign.center,
        style: AppTypography.style(
          AppTextRole.body,
          fontSize: 15,
          height: 1.5,
          color: colors.textSupporting,
        ),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          style: FilledButton.styleFrom(
            backgroundColor: colors.brandFill,
            foregroundColor: colors.onBrand,
            minimumSize: const Size(140, 46),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          child: Text(
            'Got it',
            style: AppTypography.style(
              AppTextRole.button,
              fontSize: 15,
              color: colors.onBrand,
            ),
          ),
        ),
      ],
    );
  },
);
