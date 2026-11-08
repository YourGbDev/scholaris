import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:scholaris/shared/theme/app_typography.dart';

import 'individual_support_summary.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../applications/models/application.dart';
import '../../../applications/providers/applications_provider.dart';
import '../../../scholarships/models/scholarship.dart';
import '../../providers/provider_scholarships_provider.dart';
import '../../providers/provider_sub_role_provider.dart';
import '../org/org_provider_theme.dart';
import 'org_overview_workspace.dart';
import 'provider_overview_card.dart';
import '../workspace/ws_overview.dart';

/// Uses the existing provider-scoped repositories; no new writes or permissions.
class ProviderOverview extends ConsumerWidget {
  const ProviderOverview({
    super.key,
    required this.individual,
    required this.onApplications,
    required this.onScholarships,
    this.onTeam,
    this.onActivity,
    this.onAnalytics,
    this.onSupport,
    this.onPendingApplications,
    this.onProgram,
    this.onNewProgram,
  });
  final ValueChanged<String>? onProgram;
  final VoidCallback? onNewProgram;
  final bool individual;
  final VoidCallback onApplications;
  final VoidCallback onScholarships;
  final VoidCallback? onTeam;
  final VoidCallback? onActivity;
  final VoidCallback? onAnalytics;
  final VoidCallback? onSupport;
  final VoidCallback? onPendingApplications;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!individual) {
      return WsOverview(
        individual: false,
        onApplications: onApplications,
        onPrograms: onScholarships,
        onProgram: onProgram,
        onNewProgram: onNewProgram,
        onActivity: onActivity,
      );
    }
    final scholarships = ref.watch(providerScholarshipsProvider);
    final applications = ref.watch(incomingApplicationsProvider);
    final identity = ref.watch(providerSubRoleProvider);
    if (scholarships.isLoading || applications.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (scholarships.hasError || applications.hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Your workspace could not load.',
                style: AppTypography.style(
                  AppTextRole.cardTitle,
                  fontSize: 20,
                  height: 1.2,
                  color: context.adapt(kOrgTextPrimary),
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 12),
              const Text('Check your connection and try again.'),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () {
                  ref.invalidate(providerScholarshipsProvider);
                  ref.invalidate(incomingApplicationsProvider);
                },
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }
    final apps = applications.valueOrNull ?? [];
    final pending = apps
        .where(
          (a) =>
              a.status == ApplicationStatus.submitted ||
              a.status == ApplicationStatus.underReview,
        )
        .length;
    return ProviderOverviewPanel(
      reviewContext: individual
          ? _reviewContext(ref, apps, scholarships.valueOrNull ?? [])
          : null,
      name: identity.name,
      individual: individual,
      scholarships: scholarships.valueOrNull ?? [],
      applicationCount: apps
          .where((a) => a.status != ApplicationStatus.draft)
          .length,
      decidedCount: apps
          .where(
            (a) => [
              ApplicationStatus.approved,
              ApplicationStatus.rejected,
              ApplicationStatus.awarded,
            ].contains(a.status),
          )
          .length,
      pendingCount: pending,
      onApplications: onApplications,
      onScholarships: onScholarships,
      onTeam: onTeam,
      onActivity: onActivity,
      onAnalytics: onAnalytics,
      onSupport: onSupport,
      onPendingApplications: onPendingApplications,
    );
  }
}

String? _reviewContext(
  WidgetRef ref,
  List<Application> apps,
  List<Scholarship> scholarships,
) {
  final pending = apps.where(
    (a) =>
        a.status == ApplicationStatus.submitted ||
        a.status == ApplicationStatus.underReview,
  );
  if (pending.isEmpty) return null;
  final next = pending.first;
  final profiles = ref.watch(providerApplicantProfilesProvider).valueOrNull;
  final name = profiles?[next.userId]?.fullName;
  final program = scholarships
      .where((s) => s.id == next.scholarshipId)
      .firstOrNull;
  return [
    if (name != null && name.isNotEmpty) name,
    if (program != null) program.title,
  ].join(' • ');
}

class ProviderOverviewPanel extends StatelessWidget {
  const ProviderOverviewPanel({
    super.key,
    required this.name,
    required this.individual,
    required this.scholarships,
    required this.applicationCount,
    required this.pendingCount,
    required this.onApplications,
    required this.onScholarships,
    this.onTeam,
    this.onActivity,
    this.onAnalytics,
    this.onSupport,
    this.onPendingApplications,
    this.decidedCount = 0,
    this.reviewContext,
  });
  final String name;
  final String? reviewContext;
  final bool individual;
  final List<Scholarship> scholarships;
  final int applicationCount;
  final int pendingCount;
  final VoidCallback onApplications;
  final VoidCallback onScholarships;
  final VoidCallback? onTeam;
  final VoidCallback? onActivity;
  final VoidCallback? onAnalytics;
  final VoidCallback? onSupport;
  final VoidCallback? onPendingApplications;
  final int decidedCount;

  @override
  Widget build(BuildContext context) {
    if (!individual) {
      return OrgOverviewWorkspace(
        name: name,
        scholarships: scholarships,
        applicationCount: applicationCount,
        pendingCount: pendingCount,
        decidedCount: decidedCount,
        onApplications: onApplications,
        onScholarships: onScholarships,
        onAnalytics: onAnalytics,
        onTeam: onTeam,
        onActivity: onActivity,
      );
    }
    final firstName = name.trim().isEmpty
        ? 'there'
        : name.trim().split(RegExp(r'\s+')).first;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 650;
        final hasActiveScholarship = scholarships.any((s) => s.isActive);
        final heroCard = Container(
          width: double.infinity,
          padding: EdgeInsets.all(compact ? 18 : 20),
          decoration: context.colors.cardDecoration,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: context.adapt(kWorkspaceSubtle),
                    child: Icon(
                      Icons.school_rounded,
                      size: 19,
                      color: context.adapt(kOrgPrimary),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      pendingCount > 0
                          ? 'APPLICATIONS TO REVIEW'
                          : hasActiveScholarship
                          ? 'YOUR IMPACT'
                          : 'GET STARTED',
                      style: AppTypography.style(
                        AppTextRole.badge,
                        fontSize: 11,
                        color: context.adapt(kOrgPrimary),
                        letterSpacing: 1,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                pendingCount > 0
                    ? '$pendingCount ${pendingCount == 1 ? 'application' : 'applications'} to review'
                    : hasActiveScholarship
                    ? 'You’re all caught up'
                    : 'Start your first scholarship',
                style: AppTypography.style(
                  AppTextRole.cardTitle,
                  fontSize: 17,
                  color: context.adapt(kOrgPrimary),
                  height: 1.2,
                  letterSpacing: -0.15,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                reviewContext?.isNotEmpty == true
                    ? reviewContext!
                    : pendingCount == 0
                    ? hasActiveScholarship
                          ? 'There are no applications awaiting review.'
                          : 'Visit your scholarships to create an opportunity for students.'
                    : '$pendingCount ${pendingCount == 1 ? 'application needs' : 'applications need'} a closer look. Take them one at a time.',
                style: AppTypography.style(
                  AppTextRole.body,
                  fontSize: 14,
                  color: context.adapt(kOrgTextSecondary),
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: pendingCount == 0
                    ? onScholarships
                    : (onPendingApplications ?? onApplications),
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: Text(
                  pendingCount == 0
                      ? 'View scholarships'
                      : 'Review applications',
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: context.adapt(kOrgPrimary),
                  foregroundColor: context.adapt(Colors.white),
                  minimumSize: const Size(0, 44),
                ),
              ),
            ],
          ),
        );
        return SingleChildScrollView(
          padding: EdgeInsets.all(compact ? 20 : 40),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LayoutBuilder(
                    builder: (context, header) {
                      final copy = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'YOUR INDIVIDUAL PROVIDER WORKSPACE',
                            style: AppTypography.style(
                              AppTextRole.label,
                              fontSize: 10,
                              color: context.adapt(kOrgTextSecondary),
                              letterSpacing: 1,
                              height: 1.3,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Hi, $firstName',
                            style: AppTypography.style(
                              AppTextRole.screenTitle,
                              fontSize: compact ? 20 : 24,
                              height: 1.2,
                              color: context.adapt(kOrgTextPrimary),
                              letterSpacing: ((compact ? 20 : 24) >= 20
                                  ? -.3
                                  : -.15),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Your applications, programs and recorded support.',
                            style: AppTypography.style(
                              AppTextRole.subtitle,
                              fontSize: 14,
                              color: context.adapt(kOrgTextSecondary),
                              height: 1.4,
                              letterSpacing: 0,
                            ),
                          ),
                        ],
                      );
                      return copy;
                    },
                  ),
                  const SizedBox(height: 24),
                  heroCard,
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: onApplications,
                    child: Text(
                      '$applicationCount received · $decidedCount decided · ${scholarships.where((s) => s.isActive).length} active programs',
                    ),
                  ),
                  const SizedBox(height: 36),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 24,
                    runSpacing: 12,
                    children: [
                      Text(
                        'Your scholarship programs',
                        style: AppTypography.style(
                          AppTextRole.sectionTitle,
                          fontSize: 17,
                          height: 1.2,
                          color: context.adapt(kOrgTextPrimary),
                          letterSpacing: -0.15,
                        ),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: context.adapt(kOrgPrimary),
                        ),
                        onPressed: onScholarships,
                        icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                        label: const Text('Manage scholarships'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  if (scholarships.isEmpty)
                    ProviderOverviewCard(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Your first opportunity starts here.',
                            style: AppTypography.style(
                              AppTextRole.cardTitle,
                              fontSize: 17,
                              height: 1.2,
                              color: context.adapt(kOrgTextPrimary),
                              letterSpacing: -0.15,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Set your support, requirements, and application deadline in your scholarship workspace.',
                            style: AppTypography.style(
                              AppTextRole.caption,
                              color: context.adapt(kOrgTextSecondary),
                              fontSize: 13.5,
                              height: 1.4,
                              letterSpacing: 0,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    ...scholarships.map(
                      (scholarship) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: ProviderOverviewCard(
                          padding: const EdgeInsets.all(22),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 12,
                                runSpacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    scholarship.title,
                                    style: AppTypography.style(
                                      AppTextRole.cardTitle,
                                      fontSize: 15,
                                      height: 1.2,
                                      color: context.adapt(kOrgTextPrimary),
                                      letterSpacing: -.15,
                                    ),
                                  ),
                                  Text(
                                    !scholarship.isActive
                                        ? 'Closed'
                                        : scholarship.deadline.isBefore(
                                            DateTime.now(),
                                          )
                                        ? 'Expired'
                                        : 'Active',
                                    style: AppTypography.style(
                                      AppTextRole.badge,
                                      fontSize: 12,
                                      height: 1.3,
                                      color: scholarship.isActive
                                          ? context.adapt(kOrgPrimary)
                                          : context.adapt(kOrgTextSecondary),
                                      letterSpacing: 0,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${scholarship.formattedAmount} ${scholarship.formattedFrequency}',
                                style: AppTypography.style(
                                  AppTextRole.metric,
                                  fontSize: 13.5,
                                  height: 1.4,
                                  color: context.adapt(kOrgTextSecondary),
                                  letterSpacing: 0,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Deadline ${scholarship.deadline.month}/${scholarship.deadline.day}/${scholarship.deadline.year}',
                                style: AppTypography.style(
                                  AppTextRole.caption,
                                  fontSize: 13.5,
                                  height: 1.4,
                                  color: context.adapt(kOrgTextSecondary),
                                  letterSpacing: 0,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (onSupport != null) ...[
                    const SizedBox(height: 24),
                    IndividualSupportSummary(onOpen: onSupport!),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
