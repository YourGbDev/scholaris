import 'package:scholaris/shared/theme/app_typography.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../shared/theme/app_motion.dart';
import '../../../../shared/theme/app_theme.dart';
import '../student_chat_screen.dart';
import '../../../community/presentation/community_feed_screen.dart';
import '../../../applications/presentation/widgets/document_upload_sheet.dart';
import '../../../scholarships/presentation/scholarship_qr_scanner_screen.dart';

enum StudentQuickAction { chat, scan, upload, community }

/// Retains the existing entry point while presenting a compact menu above the dock.
Future<void> showStudentActionSheet(
  BuildContext context, {
  double bottomOffset = 100,
}) async {
  final action = await showGeneralDialog<StudentQuickAction>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close quick actions',
    barrierColor: Colors.transparent,
    transitionDuration: isReducedMotion(context)
        ? Duration.zero
        : const Duration(milliseconds: 180),
    pageBuilder: (menuContext, _, _) => SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => Align(
          alignment: Alignment.bottomRight,
          child: Padding(
            padding: EdgeInsets.only(
              right: 16,
              left: 16,
              bottom: math.min(bottomOffset, constraints.maxHeight * .45),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.textScalerOf(context).scale(16) > 22
                    ? 288
                    : 240,
                maxHeight: math.max(
                  80,
                  constraints.maxHeight -
                      math.min(bottomOffset, constraints.maxHeight * .45) -
                      16,
                ),
              ),
              child: const StudentActionSheet(),
            ),
          ),
        ),
      ),
    ),
    transitionBuilder: (_, animation, _, child) {
      final eased = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOut,
        reverseCurve: Curves.easeOut,
      );
      return FadeTransition(
        opacity: eased,
        child: ScaleTransition(
          alignment: Alignment.bottomRight,
          scale: Tween<double>(begin: 0.96, end: 1).animate(eased),
          child: child,
        ),
      );
    },
  );
  if (!context.mounted || action == null) return;
  HapticFeedback.lightImpact();
  switch (action) {
    case StudentQuickAction.chat:
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const StudentChatScreen()),
      );
    case StudentQuickAction.scan:
      ScholarshipQrScannerScreen.show(context);
    case StudentQuickAction.upload:
      showDocumentUploadSheet(context);
    case StudentQuickAction.community:
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const CommunityFeedScreen()),
      );
  }
}

class StudentActionSheet extends StatelessWidget {
  const StudentActionSheet({super.key, this.onSelect});
  final ValueChanged<StudentQuickAction>? onSelect;

  @override
  Widget build(BuildContext context) => Material(
    color: context.adapt(Colors.white),
    elevation: 8,
    shadowColor: const Color(0x20000000),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: context.colors.hairline,
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Quick actions',
                    style: AppTypography.style(
                      AppTextRole.sectionTitle,
                      fontSize: 13,
                      color: context.colors.textSupporting,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close quick actions',
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _action(
                    context,
                    StudentQuickAction.chat,
                    Icons.chat_bubble_outline_rounded,
                    'Chat',
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Divider(height: 1, color: context.colors.divider),
                  ),
                  _action(
                    context,
                    StudentQuickAction.scan,
                    Icons.qr_code_scanner_rounded,
                    'Scan QR code',
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Divider(height: 1, color: context.colors.divider),
                  ),
                  _action(
                    context,
                    StudentQuickAction.upload,
                    Icons.upload_file_outlined,
                    'Upload document',
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Divider(height: 1, color: context.colors.divider),
                  ),
                  _action(
                    context,
                    StudentQuickAction.community,
                    Icons.forum_outlined,
                    'Community tips',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _action(
    BuildContext context,
    StudentQuickAction action,
    IconData icon,
    String title,
  ) => InkWell(
    borderRadius: BorderRadius.circular(18),
    onTap: () => onSelect != null
        ? onSelect!(action)
        : Navigator.of(context).pop(action),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, color: context.colors.brand, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.style(
                    AppTextRole.button,
                    fontSize: 15,
                    color: context.colors.onSurface,
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
