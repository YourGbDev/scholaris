// lib/features/provider/presentation/individual/individual_applications_tab.dart
//
// Mobile-first review feed for Individual Benefactors.
// Features a compact "My Impact" card at the top, followed by a
// streamlined single-column applicant review feed.

import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../applications/models/application.dart';
import '../../../applications/providers/applications_provider.dart';
import '../../../profile/models/applicant_profile.dart';
import '../../../scholarships/models/scholarship.dart';
import '../../providers/provider_scholarships_provider.dart';
import '../../models/support_ledger.dart';
import '../../repositories/support_repository.dart';

import 'package:scholaris/shared/theme/app_motion.dart';

import '../org/org_provider_theme.dart';
import '../../../../shared/theme/app_theme.dart' show kSoftCardDecoration;
import '../widgets/org_summary_disclosure.dart';
import '../widgets/org_metric_count.dart';
import '../widgets/applicant_review_drawer.dart';

class IndividualApplicationsTab extends ConsumerStatefulWidget {
  const IndividualApplicationsTab({
    super.key,
    this.initialAwaitingReview = false,
  });
  final bool initialAwaitingReview;

  @override
  ConsumerState<IndividualApplicationsTab> createState() =>
      _IndividualApplicationsTabState();
}

class _IndividualApplicationsTabState
    extends ConsumerState<IndividualApplicationsTab> {
  ApplicationStatus? _selectedStatus;
  late bool _awaitingReview;

  @override
  void initState() {
    super.initState();
    _awaitingReview = widget.initialAwaitingReview;
  }

  int _getAwardAmount(dynamic s) {
    if (s is Scholarship) {
      return s.awardAmount;
    }
    return 50000;
  }

  String _formatCurrency(int amount) {
    return '₱${amount.toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},')}';
  }

  @override
  Widget build(BuildContext context) {
    final incomingAppsAsync = ref.watch(incomingApplicationsProvider);
    final scholarshipsAsync = ref.watch(providerScholarshipsProvider);
    final supportAsync = ref.watch(supportLedgerProvider);

    return Container(
      color: kOrgCanvas,
      child: CrossFadeLoading(
        isLoading: incomingAppsAsync.isLoading,
        skeleton: _buildSkeletonLoader(),
        child: incomingAppsAsync.when(
          loading: () => _buildSkeletonLoader(),
          error: (err, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 40,
                    color: kOrgError,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Error loading applicants',
                    style: AppTypography.style(
                      AppTextRole.cardTitle,
                      fontSize: 16,
                      height: 1.2,
                      color: kOrgTextPrimary,
                      letterSpacing: -0.15,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Check your connection and try again.',
                    style: AppTypography.style(
                      AppTextRole.body,
                      fontSize: 12,
                      color: kOrgTextSecondary,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kOrgPrimary,
                    ),
                    onPressed: () =>
                        ref.refresh(incomingApplicationsProvider.future),
                    child: const Text(
                      'Retry',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
          data: (apps) {
            final profiles =
                ref.watch(providerApplicantProfilesProvider).valueOrNull ??
                <String, ApplicantProfile>{};
            final scholarshipsMap = {
              for (final Scholarship s
                  in (scholarshipsAsync.valueOrNull ?? <Scholarship>[]))
                s.id: s,
            };

            final approvedApps = apps
                .where(
                  (a) =>
                      a.status == ApplicationStatus.approved ||
                      a.status == ApplicationStatus.awarded,
                )
                .toList();
            final commitments = [
              for (final app in approvedApps)
                supportAsync.valueOrNull?.commitment(app.id),
            ];
            final committedCents = commitments.fold<int>(
              0,
              (total, record) =>
                  total + ((record?['amount_cents'] as num?)?.toInt() ?? 0),
            );
            final missing = commitments
                .where((record) => record == null)
                .length;

            final filteredApps = _awaitingReview
                ? apps
                      .where(
                        (a) =>
                            a.status == ApplicationStatus.submitted ||
                            a.status == ApplicationStatus.underReview,
                      )
                      .toList()
                : _selectedStatus == null
                ? apps
                : _selectedStatus == ApplicationStatus.approved
                ? approvedApps
                : apps.where((a) => a.status == _selectedStatus).toList();

            return RefreshIndicator(
              color: kOrgPrimary,
              onRefresh: () async {
                ref.invalidate(incomingApplicationsProvider);
                ref.invalidate(supportLedgerProvider);
                try {
                  await Future.wait([
                    ref.read(incomingApplicationsProvider.future),
                    ref.read(supportLedgerProvider.future),
                  ]);
                } catch (_) {
                  // Each provider exposes its retry state in the page.
                }
              },
              child: ListView(
                physics: const AppleBouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  Text(
                    'Applications',
                    style: AppTypography.style(
                      AppTextRole.screenTitle,
                      fontSize: MediaQuery.sizeOf(context).width >= 900
                          ? 24
                          : 20,
                      height: 1.2,
                      color: kOrgTextPrimary,
                      letterSpacing:
                          ((MediaQuery.sizeOf(context).width >= 900
                                  ? 24
                                  : 20) >=
                              20
                          ? -.3
                          : -.15),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Get to know your applicants and review their requirements.',
                    style: AppTypography.style(
                      AppTextRole.subtitle,
                      fontSize: 14,
                      color: kOrgTextSecondary,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 24),
                  // Compact "My Impact" Summary Card (collapsed from full Analytics)
                  OrgSummaryDisclosure(
                    title: 'Your support summary',
                    summary: '${approvedApps.length} approved applications',
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: kSoftCardDecoration,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 16,
                            runSpacing: 8,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: kWorkspaceSubtle,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.favorite_rounded,
                                      size: 13,
                                      color: kOrgTextPrimary,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Your support',
                                      style: AppTypography.style(
                                        AppTextRole.badge,
                                        color: kOrgTextPrimary,
                                        fontSize: 10,
                                        height: 1.3,
                                        letterSpacing: 0,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                'Recorded activity',
                                style: AppTypography.style(
                                  AppTextRole.badge,
                                  color: kOrgTextSecondary,
                                  fontSize: 10,
                                  height: 1.3,
                                  letterSpacing: 0,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Recorded commitments',
                                      style: AppTypography.style(
                                        AppTextRole.label,
                                        color: kOrgTextSecondary,
                                        fontSize: 10,
                                        height: 1.3,
                                        letterSpacing: 0,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    supportAsync.when(
                                      skipLoadingOnRefresh: false,
                                      loading: () => const Text(
                                        'Checking support totals…',
                                        style: TextStyle(
                                          color: kOrgTextPrimary,
                                        ),
                                      ),
                                      error: (_, _) => const Text(
                                        'Support totals unavailable',
                                        style: TextStyle(
                                          color: kOrgTextPrimary,
                                        ),
                                      ),
                                      data: (_) => Text(
                                        supportMoney(committedCents),
                                        style: AppTypography.style(
                                          AppTextRole.metric,
                                          fontSize: 18,
                                          color: kOrgTextPrimary,
                                          height: 1.2,
                                          letterSpacing: -0.15,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                width: 1,
                                height: 32,
                                color: kOrgBorder,
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Approved applications',
                                      style: AppTypography.style(
                                        AppTextRole.label,
                                        color: kOrgTextSecondary,
                                        fontSize: 10,
                                        height: 1.3,
                                        letterSpacing: 0,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Wrap(
                                      spacing: 4,
                                      runSpacing: 4,
                                      children: [
                                        OrgMetricCount(
                                          motionId: 'individual-applications.approved',
                                          targetValue: approvedApps.length,
                                          style: AppTypography.style(
                                            AppTextRole.metric,
                                            fontSize: 18,
                                            color: kOrgTextPrimary,
                                            height: 1.2,
                                            letterSpacing: -0.15,
                                          ),
                                        ),
                                        Text(
                                          ' Student${approvedApps.length == 1 ? '' : 's'}',
                                          style: AppTypography.style(
                                            AppTextRole.caption,
                                            fontSize: 18,
                                            color: kOrgTextPrimary,
                                            height: 1.2,
                                            letterSpacing: -0.15,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (supportAsync.hasError)
                            TextButton(
                              onPressed: () =>
                                  ref.invalidate(supportLedgerProvider),
                              style: TextButton.styleFrom(
                                foregroundColor: kOrgPrimary,
                              ),
                              child: const Text('Retry support totals'),
                            ),
                          if (supportAsync.hasValue &&
                              !supportAsync.isLoading &&
                              !supportAsync.hasError) ...[
                            const SizedBox(height: 12),
                            Text(
                              missing > 0
                                  ? '$missing approved ${missing == 1 ? 'application has' : 'applications have'} no recorded commitment. Totals are incomplete; record agreed amounts in Budget & support.'
                                  : 'Agreed amounts are fixed records. Approval does not send money.',
                              style: AppTypography.style(
                                AppTextRole.body,
                                fontSize: 12,
                                color: kOrgTextPrimary,
                                height: 1.4,
                                letterSpacing: 0,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Review Queue Header & Status Filter Chips
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      Text(
                        'Review queue',
                        style: AppTypography.style(
                          AppTextRole.sectionTitle,
                          fontSize: 16,
                          height: 1.2,
                          color: kOrgTextPrimary,
                          letterSpacing: -0.15,
                        ),
                      ),
                      Text(
                        '${apps.length} Total Candidates',
                        style: AppTypography.style(
                          AppTextRole.label,
                          fontSize: 11,
                          color: kOrgTextMuted,
                          height: 1.3,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  SingleChildScrollView(
                    physics: const AppleBouncingScrollPhysics(),
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildChip(
                          'All',
                          apps.length,
                          !_awaitingReview && _selectedStatus == null,
                          () => setState(() {
                            _awaitingReview = false;
                            _selectedStatus = null;
                          }),
                        ),
                        const SizedBox(width: 6),
                        _buildChip(
                          'Awaiting review',
                          apps
                              .where(
                                (a) =>
                                    a.status == ApplicationStatus.submitted ||
                                    a.status == ApplicationStatus.underReview,
                              )
                              .length,
                          _awaitingReview,
                          () => setState(() {
                            _awaitingReview = true;
                            _selectedStatus = null;
                          }),
                        ),
                        const SizedBox(width: 6),
                        _buildChip(
                          'Submitted',
                          apps
                              .where(
                                (a) => a.status == ApplicationStatus.submitted,
                              )
                              .length,
                          !_awaitingReview &&
                              _selectedStatus == ApplicationStatus.submitted,
                          () => setState(() {
                            _awaitingReview = false;
                            _selectedStatus = ApplicationStatus.submitted;
                          }),
                        ),
                        const SizedBox(width: 6),
                        _buildChip(
                          'Under Review',
                          apps
                              .where(
                                (a) =>
                                    a.status == ApplicationStatus.underReview,
                              )
                              .length,
                          !_awaitingReview &&
                              _selectedStatus == ApplicationStatus.underReview,
                          () => setState(() {
                            _awaitingReview = false;
                            _selectedStatus = ApplicationStatus.underReview;
                          }),
                        ),
                        const SizedBox(width: 6),
                        _buildChip(
                          'Approved',
                          approvedApps.length,
                          !_awaitingReview &&
                              _selectedStatus == ApplicationStatus.approved,
                          () => setState(() {
                            _awaitingReview = false;
                            _selectedStatus = ApplicationStatus.approved;
                          }),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Applications List
                  if (filteredApps.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(32),
                      decoration: kSoftCardDecoration,
                      child: Column(
                        children: [
                          const Icon(
                            Icons.inbox_outlined,
                            size: 40,
                            color: kOrgTextMuted,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'No candidates in this queue',
                            style: AppTypography.style(
                              AppTextRole.cardTitle,
                              fontSize: 14,
                              height: 1.2,
                              color: kOrgTextPrimary,
                              letterSpacing: -0.15,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'New student applications to your grants will appear here.',
                            style: AppTypography.style(
                              AppTextRole.body,
                              fontSize: 12,
                              color: kOrgTextSecondary,
                              height: 1.4,
                              letterSpacing: 0,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    )
                  else
                    Container(
                      decoration: kSoftCardDecoration,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final wide =
                              constraints.maxWidth >= 700 &&
                              MediaQuery.textScalerOf(context).scale(1) <= 1.3;
                          return Column(
                            children: [
                              if (wide)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        flex: 4,
                                        child: Text(
                                          'Applicant',
                                          style: AppTypography.style(
                                            AppTextRole.label,
                                            fontSize: 12,
                                            color: kOrgTextSecondary,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        flex: 3,
                                        child: Text(
                                          'Program',
                                          style: AppTypography.style(
                                            AppTextRole.label,
                                            fontSize: 12,
                                            color: kOrgTextSecondary,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        flex: 2,
                                        child: Text(
                                          'Status',
                                          style: AppTypography.style(
                                            AppTextRole.label,
                                            fontSize: 12,
                                            color: kOrgTextSecondary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 108),
                                    ],
                                  ),
                                ),
                              for (final app in filteredApps) ...[
                                if (wide || app != filteredApps.first)
                                  const Divider(height: 1, color: kOrgBorder),
                                _applicationRecord(
                                  context,
                                  app,
                                  profiles[app.userId],
                                  scholarshipsMap[app.scholarshipId],
                                  wide,
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _applicationRecord(
    BuildContext context,
    Application app,
    ApplicantProfile? profile,
    Scholarship? scholarship,
    bool wide,
  ) {
    final name = profile?.fullName.isNotEmpty == true
        ? profile!.fullName
        : 'Applicant #${app.id.substring(0, app.id.length.clamp(0, 5)).toUpperCase()}';
    final applicant = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name,
          style: AppTypography.style(
            AppTextRole.cardTitle,
            fontSize: 14,
            height: 1.2,
            color: kOrgTextPrimary,
            letterSpacing: -.15,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          [
            if (profile?.course.isNotEmpty == true) profile!.course,
            if (profile?.school?.isNotEmpty == true) profile!.school!,
          ].join(' • '),
          style: AppTypography.style(
            AppTextRole.caption,
            fontSize: 11,
            height: 1.4,
            color: kOrgTextSecondary,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          profile != null && profile.gpa > 0
              ? 'GWA ${profile.gpa.toStringAsFixed(2)}'
              : 'GWA Pending',
          style: AppTypography.style(
            AppTextRole.badge,
            fontSize: 10,
            height: 1.3,
            color: kOrgTextSecondary,
            letterSpacing: 0,
          ),
        ),
      ],
    );
    final program = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          scholarship?.title ?? 'Program unavailable',
          style: AppTypography.style(
            AppTextRole.body,
            fontSize: 12,
            height: 1.4,
            color: kOrgTextPrimary,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          scholarship == null
              ? 'Grant pending'
              : _formatCurrency(_getAwardAmount(scholarship)),
          style: AppTypography.style(
            AppTextRole.metric,
            fontSize: 13,
            height: 1.2,
            color: kOrgPrimary,
            letterSpacing: -.15,
          ),
        ),
      ],
    );
    final approved =
        app.status == ApplicationStatus.approved ||
        app.status == ApplicationStatus.awarded;
    final status = Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: approved ? kOrgBadgeApprovedBg : kOrgBadgePendingBg,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          _statusLabel(app.status),
          style: AppTypography.style(
            AppTextRole.badge,
            fontSize: 10,
            height: 1.3,
            color: approved ? kOrgBadgeApprovedText : kOrgBadgePendingText,
            letterSpacing: 0,
          ),
        ),
      ),
    );
    final action = Semantics(
      label: 'Review application from $name',
      child: FilledButton.icon(
        onPressed: () {
          ApplicantReviewDrawer.show(
            context,
            application: app,
            scholarship: scholarship,
            applicantProfile: profile,
            onStatusChanged: () {
              ref.read(incomingApplicationsProvider.notifier).refresh();
            },
          );
        },
        icon: const Icon(Icons.rate_review_outlined, size: 15),
        label: const Text('Review'),
        style: FilledButton.styleFrom(
          backgroundColor: kOrgPrimary,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 44),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  flex: 4,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: applicant,
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: program,
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: status,
                  ),
                ),
                SizedBox(width: 108, child: action),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                applicant,
                const SizedBox(height: 12),
                program,
                const SizedBox(height: 12),
                status,
                if (app.notes?.isNotEmpty == true) ...[
                  const SizedBox(height: 10),
                  Text(
                    app.notes!.trim(),
                    style: AppTypography.style(
                      AppTextRole.body,
                      fontSize: 11,
                      height: 1.4,
                      color: kOrgTextSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                action,
              ],
            ),
    );
  }

  Widget _buildSkeletonLoader() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SkeletonBand(height: 120, borderRadius: 16),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: const [
            SkeletonBand(width: 140, height: 20, borderRadius: 6),
            SkeletonBand(width: 90, height: 16, borderRadius: 6),
          ],
        ),
        const SizedBox(height: 14),
        ...List.generate(
          3,
          (_) => const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: SkeletonBand(height: 130, borderRadius: 12),
          ),
        ),
      ],
    );
  }

  Widget _buildChip(
    String label,
    int count,
    bool isSelected,
    VoidCallback onTap,
  ) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: ChoiceChip(
        selected: isSelected,
        onSelected: (_) => onTap(),
        selectedColor: kWorkspaceSelected,
        backgroundColor: Colors.white,
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: AppTypography.style(
                AppTextRole.badge,
                fontSize: 12,
                color: isSelected ? Colors.white : kWorkspaceInk,
                height: 1.3,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '($count)',
              style: AppTypography.style(
                AppTextRole.badge,
                fontSize: 12,
                color: isSelected ? Colors.white : kWorkspaceMuted,
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _statusLabel(ApplicationStatus status) {
  switch (status) {
    case ApplicationStatus.draft:
      return 'Draft';
    case ApplicationStatus.submitted:
      return 'Submitted';
    case ApplicationStatus.underReview:
      return 'Under Review';
    case ApplicationStatus.approved:
      return 'Approved';
    case ApplicationStatus.rejected:
      return 'Rejected';
    case ApplicationStatus.withdrawn:
      return 'Withdrawn';
    case ApplicationStatus.awarded:
      return 'Awarded';
  }
}
