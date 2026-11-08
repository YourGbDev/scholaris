import 'package:flutter/material.dart';

import '../../features/home/presentation/widgets/liquid_glass_pill.dart';
import '../../features/account/presentation/account_settings_screen.dart';
import '../../features/dashboard/presentation/widgets/student_notifications_sheet.dart';
import '../theme/app_theme.dart';

/// Shared header shortcuts; Profile remains a top-level dock destination.
class StudentHeaderActions extends StatelessWidget {
  const StudentHeaderActions({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 12),
    child: SizedBox(
      width: 108,
      height: 48,
      child: LiquidGlassPill(
        child: Material(
          color: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Notifications',
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  icon: Icon(
                    Icons.notifications_none_rounded,
                    color: context.colors.brand,
                    size: 24,
                  ),
                  onPressed: () => showStudentNotificationsSheet(context),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Settings',
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  icon: Icon(
                    Icons.settings_outlined,
                    color: context.colors.brand,
                    size: 24,
                  ),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AccountSettingsScreen(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
