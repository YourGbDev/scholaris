// lib/features/dashboard/presentation/widgets/student_notifications_sheet.dart
//
// Apple HIG-compliant student notification bottom sheet.
// Derives live notifications from real student applications and profile status,
// completely eliminating mock/fake notifications while remaining actionable.

import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../auth/controllers/auth_controller.dart';

import 'package:scholaris/features/account/presentation/account_settings_screen.dart';
import 'package:scholaris/features/applications/models/application.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/home/presentation/home_screen.dart';
import 'package:scholaris/features/profile/models/student_profile.dart';
import 'package:scholaris/features/profile/presentation/widgets/scholarship_invitations_section.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/shared/theme/app_motion.dart';
import 'package:scholaris/shared/theme/app_theme.dart';

const Color _kSubmittedBlue = Color(0xFF0058BC);
const Color _kSubmittedBlueSoft = Color(0xFFE8F0FC);
const Color _kWaitingAmber = Color(0xFF8A5300);
const Color _kWaitingAmberSoft = Color(0xFFFEF7E6);

Future<void> showStudentNotificationsSheet(BuildContext context) {
  HapticFeedback.lightImpact();
  ProviderScope.containerOf(
    context,
    listen: false,
  ).invalidate(applicationsProvider);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: context.adapt(Colors.white),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => const StudentNotificationsSheet(),
  );
}

/// Where a saved notification row leads. Sponsor invitations point at a
/// scholarship; every other notification targets an application.
String? notificationTargetRoute({String? type, String? targetId}) {
  if (targetId == null) return null;
  return type == 'scholarship_invitation'
      ? '/scholarship/$targetId'
      : '/application/$targetId';
}

final studentNotificationsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
      final userId = ref.watch(currentUserIdProvider);
      if (userId == null) return [];
      return Supabase.instance.client
          .from('notifications')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false);
    });

class StudentNotificationItem {
  const StudentNotificationItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconColor,
    required this.iconBgColor,
    this.badgeText,
    this.onTap,
  });

  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconColor;
  final Color iconBgColor;
  final String? badgeText;
  final VoidCallback? onTap;
}

class StudentNotificationsSheet extends ConsumerWidget {
  const StudentNotificationsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mediaQuery = MediaQuery.of(context);
    final appsAsync = ref.watch(applicationsProvider);
    final scholarshipsAsync = ref.watch(scholarshipsProvider);
    final profileAsync = ref.watch(currentProfileProvider);
    final savedNotifications = ref.watch(studentNotificationsProvider);

    final apps = appsAsync.valueOrNull ?? [];
    final scholarships = scholarshipsAsync.valueOrNull ?? [];
    final profile = profileAsync.valueOrNull;

    final items = _deriveNotifications(
      context: context,
      ref: ref,
      apps: apps,
      scholarships: scholarships,
      profile: profile,
    );
    for (final row in (savedNotifications.valueOrNull ?? []).reversed) {
      items.insert(
        0,
        StudentNotificationItem(
          id: row['id'] as String,
          title: row['title'] as String,
          subtitle: row['message'] as String,
          icon: Icons.notifications_active_outlined,
          iconColor: context.colors.brand,
          iconBgColor: context.colors.divider,
          badgeText: row['is_read'] == true ? 'Read' : 'New',
          onTap: () async {
            try {
              await Supabase.instance.client
                  .from('notifications')
                  .update({'is_read': true})
                  .eq('id', row['id'] as String)
                  .select('id')
                  .single();
              ref.invalidate(studentNotificationsProvider);
              if (!context.mounted) return;
              Navigator.of(context).pop();
              final route = notificationTargetRoute(
                type: row['type'] as String?,
                targetId: row['target_id'] as String?,
              );
              if (route != null) context.push(route);
            } catch (_) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Could not mark notification as read. Please retry.',
                    ),
                  ),
                );
              }
            }
          },
        ),
      );
    }
    if (savedNotifications.hasError) {
      items.insert(
        0,
        StudentNotificationItem(
          id: 'load_error',
          title: 'Could not load notifications',
          subtitle: 'Tap to retry.',
          icon: Icons.refresh,
          iconColor: context.colors.brand,
          iconBgColor: context.colors.divider,
          onTap: () => ref.invalidate(studentNotificationsProvider),
        ),
      );
    }

    return Container(
      constraints: BoxConstraints(maxHeight: mediaQuery.size.height * 0.75),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 8,
        bottom: mediaQuery.viewPadding.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Bar
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: context.colors.brand.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.notifications_active_outlined,
                  color: context.colors.brand,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 4,
                  children: [
                    Text(
                      'Notifications',
                      style: AppTypography.style(
                        AppTextRole.sectionTitle,
                        fontSize: 18,
                        color: context.colors.onSurface,
                        height: 1.25,
                        letterSpacing: -0.15,
                      ),
                    ),
                    if (items.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: context.adapt(kPrimarySoft),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${items.length} active',
                          style: AppTypography.style(
                            AppTextRole.badge,
                            fontSize: 11,
                            color: context.colors.brand,
                            height: 1.25,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              PressableScale(
                child: IconButton(
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  padding: const EdgeInsets.all(10),
                  icon: Icon(
                    Icons.tune_rounded,
                    color: context.adapt(Color(0xFF707971)),
                    size: 20,
                  ),
                  tooltip: 'Notification preferences',
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    Navigator.of(context).pop();
                    Navigator.of(context).push(
                      ScholarisPageRoute(
                        builder: (_) => const AccountSettingsScreen(),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Content Area
          if (savedNotifications.isLoading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            Flexible(
              child: ListView(
                shrinkWrap: true,
                physics: const AppleBouncingScrollPhysics(),
                children: [
                  ScholarshipInvitationsSection(
                    onOpenScholarship: (scholarshipId) {
                      Navigator.of(context).pop();
                      context.push('/scholarship/$scholarshipId');
                    },
                  ),
                  if (items.isEmpty)
                    _buildEmptyState(context)
                  else
                    for (var i = 0; i < items.length; i++) ...[
                      if (i > 0) Divider(height: 1, color: context.colors.divider),
                      _buildNotificationCard(context, items[i]),
                    ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  List<StudentNotificationItem> _deriveNotifications({
    required BuildContext context,
    required WidgetRef ref,
    required List<Application> apps,
    required List<Scholarship> scholarships,
    required StudentProfile? profile,
  }) {
    final list = <StudentNotificationItem>[];

    // 1. Incomplete Profile Notice
    if (profile != null) {
      final isGpaMissing = profile.gpa <= 0;
      final isSchoolMissing = profile.school?.isEmpty ?? true;
      if (isGpaMissing || isSchoolMissing) {
        list.add(
          StudentNotificationItem(
            id: 'profile_incomplete',
            title: 'Complete your academic profile',
            subtitle: isGpaMissing && isSchoolMissing
                ? 'Add your current GWA & institution to unlock high-fit scholarships.'
                : (isGpaMissing
                      ? 'Add your GWA to improve matches'
                      : 'Add your school/university to find campus-specific grants.'),
            icon: Icons.person_outline_rounded,
            iconColor: context.colors.brand,
            iconBgColor: context.colors.divider,
            badgeText: 'Action required',
            onTap: () {
              HapticFeedback.lightImpact();
              Navigator.of(context).pop();
              ref.read(homeTabIndexProvider.notifier).selectTab(3);
            },
          ),
        );
      }
    }

    // 2. Live Application Status Notices
    for (final app in apps) {
      // Final decision messages must come from the committed notification row.
      if (app.status == ApplicationStatus.approved ||
          app.status == ApplicationStatus.rejected ||
          app.status == ApplicationStatus.awarded) {
        continue;
      }
      final sch = scholarships.cast<Scholarship?>().firstWhere(
        (s) => s?.id == app.scholarshipId,
        orElse: () => null,
      );
      final schTitle = sch?.title ?? 'Grant application';

      switch (app.status) {
        case ApplicationStatus.approved:
        case ApplicationStatus.awarded:
          final isAwarded = app.status == ApplicationStatus.awarded;
          list.add(
            StudentNotificationItem(
              id: 'app_approved_${app.id}',
              title: isAwarded ? 'Grant awarded' : 'Application approved',
              subtitle:
                  'Congratulations! Your submission for $schTitle has been ${isAwarded ? "awarded" : "approved"}. Tap to view award package.',
              icon: Icons.celebration_rounded,
              iconColor: context.adapt(Color(0xFF0F4D2E)),
              iconBgColor: context.adapt(Color(0xFFDCF3E5)),
              badgeText: isAwarded ? 'Awarded' : 'Approved',
              onTap: () {
                HapticFeedback.lightImpact();
                Navigator.of(context).pop();
                context.push('/application/${app.id}');
              },
            ),
          );
        case ApplicationStatus.submitted:
          list.add(
            StudentNotificationItem(
              id: 'app_submitted_${app.id}',
              title: 'Application submitted',
              subtitle:
                  '$schTitle • Dossier is queued for provider evaluation.',
              icon: Icons.send_rounded,
              iconColor: context.adapt(_kSubmittedBlue),
              iconBgColor: context.adapt(_kSubmittedBlueSoft),
              badgeText: 'Submitted',
              onTap: () {
                HapticFeedback.lightImpact();
                Navigator.of(context).pop();
                context.push('/application/${app.id}');
              },
            ),
          );
        case ApplicationStatus.underReview:
          list.add(
            StudentNotificationItem(
              id: 'app_evaluating_${app.id}',
              title: 'Application under review',
              subtitle: '$schTitle • Under review by the provider.',
              icon: Icons.hourglass_top_rounded,
              iconColor: context.adapt(_kWaitingAmber),
              iconBgColor: context.adapt(_kWaitingAmberSoft),
              badgeText: 'Under review',
              onTap: () {
                HapticFeedback.lightImpact();
                Navigator.of(context).pop();
                context.push('/application/${app.id}');
              },
            ),
          );
        case ApplicationStatus.rejected:
          list.add(
            StudentNotificationItem(
              id: 'app_declined_${app.id}',
              title: 'Application decision',
              subtitle:
                  '$schTitle • Review completed. Tap to view provider remarks and alternatives.',
              icon: Icons.info_outline_rounded,
              iconColor: context.colors.textSupporting,
              iconBgColor: context.colors.divider,
              badgeText: 'Not selected',
              onTap: () {
                HapticFeedback.lightImpact();
                Navigator.of(context).pop();
                context.push('/application/${app.id}');
              },
            ),
          );
        case ApplicationStatus.draft:
        case ApplicationStatus.withdrawn:
          // Drafts and withdrawn applications do not create active notifications.
          break;
      }
    }

    return list;
  }

  Widget _buildNotificationCard(BuildContext context, StudentNotificationItem item) {
    return Material(
      color: context.colors.surfaceSubtle,
      child: InkWell(
        onTap: item.onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: item.iconBgColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(item.icon, color: item.iconColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          item.title,
                          style: AppTypography.style(
                            AppTextRole.cardTitle,
                            fontSize: 13.5,
                            color: context.colors.onSurface,
                            height: 1.25,
                            letterSpacing: 0,
                          ),
                        ),
                        if (item.badgeText != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: item.iconBgColor,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              item.badgeText!,
                              style: AppTypography.style(
                                AppTextRole.badge,
                                fontSize: 10,
                                color: item.iconColor,
                                height: 1.25,
                                letterSpacing: 0,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.subtitle,
                      style: AppTypography.style(
                        AppTextRole.subtitle,
                        fontSize: 12,
                        color: context.colors.textSupporting,
                        height: 1.35,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
              if (item.onTap != null) ...[
                const SizedBox(width: 8),
                Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 13,
                    color: context.colors.textSupporting,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: context.colors.divider,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(
              Icons.notifications_none_rounded,
              color: context.colors.brand,
              size: 28,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            "You're all caught up",
            style: AppTypography.style(
              AppTextRole.sectionTitle,
              fontSize: 16.5,
              color: context.colors.onSurface,
              height: 1.25,
              letterSpacing: -0.15,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            "You have no unread alerts. You'll receive real-time notifications here when providers update your applications or request documentation.",
            textAlign: TextAlign.center,
            style: AppTypography.style(
              AppTextRole.body,
              fontSize: 12.5,
              color: context.colors.textSupporting,
              height: 1.45,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 20),
          PressableScale(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: context.colors.brand,
                side: BorderSide(color: context.adapt(Color(0xFFB3F1C6)), width: 1.2),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
              ),
              onPressed: () {
                HapticFeedback.lightImpact();
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  ScholarisPageRoute(
                    builder: (_) => const AccountSettingsScreen(),
                  ),
                );
              },
              icon: const Icon(Icons.settings_outlined, size: 16),
              label: Text(
                'Notification preferences',
                style: AppTypography.style(
                  AppTextRole.button,
                  fontSize: 12.5,
                  height: 1.25,
                  letterSpacing: 0,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
