// lib/features/applications/presentation/application_status_chip.dart
//
// Renders an application's lifecycle status as a clear, color-coded chip matching
// the Stitch design system. Presentation metadata (label, colors, icon) is centralized
// in [ApplicationStatusUi] so the tracking surface and any future surface share one
// consistent rendering.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';

import 'package:scholaris/features/applications/models/application.dart';

/// Adapts [light] to the active brightness when a [context] is available.
Color _a(BuildContext? context, Color light) =>
    context == null ? light : context.adapt(light);

/// Per-status presentation metadata for the supported application lifecycle statuses.
class ApplicationStatusUi {
  const ApplicationStatusUi({
    required this.label,
    required this.foreground,
    required this.background,
    required this.icon,
  });

  final String label;
  final Color foreground;
  final Color background;
  final IconData icon;

  static ApplicationStatusUi of(ApplicationStatus status, {BuildContext? context}) {
    switch (status) {
      case ApplicationStatus.draft:
        return ApplicationStatusUi(
          label: 'Draft',
          foreground: _a(context, Color(0xFF5D4200)),
          background: _a(context, Color(0xFFFFDEA3)),
          icon: Icons.edit_note_rounded,
        );
      case ApplicationStatus.submitted:
        return ApplicationStatusUi(
          label: 'Submitted',
          foreground: _a(context, Color(0xFF1B3A5C)),
          background: _a(context, Color(0xFFD2E4FF)),
          icon: Icons.send_rounded,
        );
      case ApplicationStatus.underReview:
        return ApplicationStatusUi(
          label: 'Under review',
          foreground: _a(context, Color(0xFF001C38)),
          background: _a(context, Color(0xFFD2E4FF)),
          icon: Icons.schedule_rounded,
        );
      case ApplicationStatus.approved:
        return ApplicationStatusUi(
          label: 'Approved',
          foreground: _a(context, Color(0xFF145131)),
          background: _a(context, Color(0xFFB3F1C6)),
          icon: Icons.celebration_rounded,
        );
      case ApplicationStatus.rejected:
        return ApplicationStatusUi(
          label: 'Rejected',
          foreground: _a(context, Color(0xFFBA1A1A)),
          background: _a(context, Color(0xFFFFDAD6)),
          icon: Icons.cancel_outlined,
        );
      case ApplicationStatus.withdrawn:
        return ApplicationStatusUi(
          label: 'Withdrawn',
          foreground: _a(context, Color(0xFF5F6368)),
          background: _a(context, Color(0xFFE9EAEE)),
          icon: Icons.unsubscribe_rounded,
        );
      case ApplicationStatus.awarded:
        return ApplicationStatusUi(
          label: 'Awarded',
          foreground: _a(context, Color(0xFF145131)),
          background: _a(context, Color(0xFFB3F1C6)),
          icon: Icons.workspace_premium_rounded,
        );
    }
  }
}

class ApplicationStatusChip extends StatelessWidget {
  const ApplicationStatusChip({super.key, required this.status});

  final ApplicationStatus status;

  @override
  Widget build(BuildContext context) {
    final ui = ApplicationStatusUi.of(status, context: context);
    return Semantics(
      label: 'Status: ${ui.label}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
        decoration: BoxDecoration(
          color: ui.background,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (status == ApplicationStatus.underReview) ...[
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: ui.foreground,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 4),
            ] else ...[
              Icon(ui.icon, size: 13, color: ui.foreground),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                ui.label,
                style: AppTypography.style(
                  AppTextRole.badge,
                  fontSize: 11,
                  letterSpacing: 0.1,
                  color: ui.foreground,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
