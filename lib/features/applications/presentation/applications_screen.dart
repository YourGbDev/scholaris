import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:scholaris/features/home/presentation/widgets/student_tab_entrance.dart';
// lib/features/applications/presentation/applications_screen.dart
//
// "Application Tracker" — the student's dedicated tracking surface rebuilt to 100%
// visual, structural, and literal fidelity against Stitch V2 specifications:
// - `scholaris_application_tracker/code.html`
// - `scholaris_no_applications_yet_tracker_initial_state/code.html`
//
// Features:
// - Top warm context header with "My Applications" eyebrow & "Application Tracker" title
// - Potential Award Metric Card with Bridge Green ambient gradient and active breakdown
// - Status Filter Bar with live per-status counts and horizontal scroll
// - Urgent Deadline Alert Banner when actions are pending before deadline
// - 4 distinct card variants (Under Review with stepper, Approved with celebration & next steps,
//   Draft with checklist & resume CTA, Submitted with verified receipt proof)
// - Bottom Admissions Momentum motivation card linking to Discover
// - Rich Empty State with halo graphic, 3-step educational roadmap, document prep tip,
//   and matched opportunity preview card.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:scholaris/features/applications/models/application.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/applications/services/application_filters.dart';
import 'package:scholaris/features/home/presentation/home_screen.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/shared/theme/app_motion.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/utils/constants.dart';
import 'package:scholaris/shared/widgets/mascot_pose_view.dart';
import 'package:scholaris/shared/widgets/responsive_container.dart';
import 'package:scholaris/shared/widgets/state_views.dart';

import 'application_detail_screen.dart';
import 'application_status_chip.dart';

class ApplicationsScreen extends ConsumerWidget {
  const ApplicationsScreen({super.key, this.embedded = false});

  /// True when this screen is rendered as a Home tab body (no own Scaffold or
  /// AppBar); false when pushed as a standalone screen.
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final body = _buildTrackingBody(context, ref);

    if (embedded) {
      return SafeArea(
        bottom: false,
        child: ResponsiveContainer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StudentTabReveal(
                order: 0,
                immediate: true,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: StudentTabReveal(
                          order: 0,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'My applications',
                                style: AppTypography.style(
                                  AppTextRole.label,
                                  fontSize: 12,
                                  color: context.adapt(kSecondary),
                                  letterSpacing: 0.2,
                                  height: 1.25,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Application tracker',
                                style: AppTypography.style(
                                  AppTextRole.screenTitle,
                                  fontSize: 20,
                                  color: context.colors.onSurface,
                                  letterSpacing: -0.3,
                                  height: 1.25,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Track deadlines, submission proofs, and award decisions.',
                                style: AppTypography.style(
                                  AppTextRole.subtitle,
                                  fontSize: 12.5,
                                  color: context.adapt(kOnSurfaceVariant),
                                  height: 1.4,
                                  letterSpacing: 0,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(child: body),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'My applications',
              style: AppTypography.style(
                AppTextRole.label,
                fontSize: 12,
                color: context.adapt(kSecondary),
                letterSpacing: 0.2,
                height: 1.25,
              ),
            ),
            Text(
              'Application tracker',
              style: AppTypography.style(
                AppTextRole.screenTitle,
                fontSize: 17,
                color: context.colors.onSurface,
                height: 1.25,
                letterSpacing: -0.15,
              ),
            ),
          ],
        ),
      ),
      body: ResponsiveContainer(child: body),
    );
  }

  Widget _buildTrackingBody(BuildContext context, WidgetRef ref) {
    final applicationsAsync = ref.watch(applicationsProvider);
    final scholarshipsAsync = ref.watch(scholarshipsProvider);
    final filteredAsync = ref.watch(filteredApplicationsProvider);

    return applicationsAsync.when(
      loading: () => StudentTabReveal(
        order: 3,
        child: CrossFadeLoading(
          key: const Key('loading-indicator'),
          isLoading: true,
          skeleton: _buildTrackerSkeleton(),
          child: const SizedBox.shrink(),
        ),
      ),
      error: (_, _) => StudentTabReveal(
        order: 3,
        child: ErrorView(
          message: 'Could not load your applications.',
          onRetry: () => ref.invalidate(applicationsProvider),
        ),
      ),
      data: (applications) {
        if (applications.isEmpty) {
          return RefreshIndicator(
            color: context.colors.brand,
            onRefresh: () async {
              ref.invalidate(applicationsProvider);
              ref.invalidate(scholarshipsProvider);
              await ref.read(applicationsProvider.future);
            },
            child: const StudentTabReveal(
              order: 3,
              child: _EmptyApplicationsState(),
            ),
          );
        }

        final counts = ApplicationFilters.statusCounts(applications);
        final status = ref.watch(applicationFilterProvider).status;
        final filtered = filteredAsync.valueOrNull ?? const <Application>[];

        final allScholarships =
            scholarshipsAsync.valueOrNull ?? const <Scholarship>[];
        final byId = <String, Scholarship>{
          for (final s in allScholarships) s.id: s,
        };

        // Calculate total potential value: sum of estimated scholarship grant values
        double totalPotential = 0;
        for (final app in applications) {
          // Only active applications count; withdrawn and rejected ones are
          // history, not potential.
          if (app.status == ApplicationStatus.withdrawn ||
              app.status == ApplicationStatus.rejected) {
            continue;
          }
          final s = byId[app.scholarshipId];
          totalPotential += _scholarshipAmountValue(s);
        }

        // Check for urgent upcoming deadline (within 7 days) for draft applications
        Application? urgentApp;
        Scholarship? urgentScholarship;
        for (final app in applications) {
          if (app.status == ApplicationStatus.draft) {
            final s = byId[app.scholarshipId];
            if (s != null) {
              final diff = s.deadline.difference(DateTime.now()).inDays;
              if (diff >= 0 && diff <= 7) {
                urgentApp = app;
                urgentScholarship = s;
                break;
              }
            }
          }
        }

        final compactTextLayout =
            MediaQuery.sizeOf(context).width < 380 &&
            MediaQuery.textScalerOf(context).scale(14) > 16;
        if (compactTextLayout) {
          return RefreshIndicator(
            color: context.colors.brand,
            onRefresh: () async {
              ref.invalidate(applicationsProvider);
              ref.invalidate(scholarshipsProvider);
              await ref.read(applicationsProvider.future);
            },
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: AppleBouncingScrollPhysics(),
              ),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 4),
                        StudentTabReveal(
                          order: 1,
                          structural: true,
                          child: _PotentialAwardCard(
                            totalPotential: totalPotential,
                            applications: applications,
                            counts: counts,
                            immediate: embedded,
                          ),
                        ),
                        const SizedBox(height: 10),
                        StudentTabReveal(
                          order: 1,
                          structural: true,
                          child: _SummaryBar(applications: applications),
                        ),
                        const SizedBox(height: 10),
                        StudentTabReveal(
                          order: 2,
                          structural: true,
                          child: _StatusFilterBar(
                            counts: counts,
                            selected: status,
                            onSelect: (s) => ref
                                .read(applicationFilterProvider.notifier)
                                .select(s),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    0,
                    20,
                    MediaQuery.of(context).padding.bottom + 120,
                  ),
                  sliver: filtered.isEmpty
                      ? SliverToBoxAdapter(
                          child: StudentTabReveal(
                            order: 3,
                            child: _buildFilteredEmpty(context, ref, status),
                          ),
                        )
                      : scholarshipsAsync.when(
                          loading: () => const SliverToBoxAdapter(
                            child: StudentTabReveal(
                              order: 3,
                              child: LoadingView(),
                            ),
                          ),
                          error: (_, _) => SliverToBoxAdapter(
                            child: StudentTabReveal(
                              order: 3,
                              child: ErrorView(
                                message: 'Could not load scholarship details.',
                                onRetry: () =>
                                    ref.invalidate(scholarshipsProvider),
                              ),
                            ),
                          ),
                          data: (_) => SliverList.builder(
                            itemCount:
                                filtered.length + (urgentApp != null ? 1 : 0),
                            itemBuilder: (context, index) {
                              final order = index + 1;
                              if (urgentApp != null &&
                                  urgentScholarship != null) {
                                if (index == 0) {
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: StudentTabReveal(
                                      order: order,
                                      child: _UrgentDeadlineBanner(
                                        application: urgentApp,
                                        scholarship: urgentScholarship,
                                      ),
                                    ),
                                  );
                                }
                                index--;
                              }
                              return StudentTabReveal(
                                order: order,
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: _ApplicationCard(
                                    application: filtered[index],
                                    scholarship:
                                        byId[filtered[index].scholarshipId],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                ),
              ],
            ),
          );
        }
        final trackingContent = Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 4),
              StudentTabReveal(
                order: 1,
                structural: true,
                child: _PotentialAwardCard(
                  totalPotential: totalPotential,
                  applications: applications,
                  counts: counts,
                  immediate: embedded,
                ),
              ),
              const SizedBox(height: 10),
              StudentTabReveal(
                order: 1,
                structural: true,
                child: _SummaryBar(applications: applications),
              ),
              const SizedBox(height: 10),
              StudentTabReveal(
                order: 2,
                structural: true,
                child: _StatusFilterBar(
                  counts: counts,
                  selected: status,
                  onSelect: (s) =>
                      ref.read(applicationFilterProvider.notifier).select(s),
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: RefreshIndicator(
                  color: context.colors.brand,
                  onRefresh: () async {
                    ref.invalidate(applicationsProvider);
                    ref.invalidate(scholarshipsProvider);
                    await ref.read(applicationsProvider.future);
                  },
                  child: filtered.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(
                            parent: AppleBouncingScrollPhysics(),
                          ),
                          children: [
                            SizedBox(
                              height: 360,
                              child: StudentTabReveal(
                                order: 3,
                                child: _buildFilteredEmpty(
                                  context,
                                  ref,
                                  status,
                                ),
                              ),
                            ),
                          ],
                        )
                      : scholarshipsAsync.when(
                          loading: () => const StudentTabReveal(
                            order: 3,
                            child: LoadingView(),
                          ),
                          error: (_, _) => StudentTabReveal(
                            order: 3,
                            child: ErrorView(
                              message: 'Could not load scholarship details.',
                              onRetry: () =>
                                  ref.invalidate(scholarshipsProvider),
                            ),
                          ),
                          data: (_) {
                            return ListView.builder(
                              physics: const AlwaysScrollableScrollPhysics(
                                parent: AppleBouncingScrollPhysics(),
                              ),
                              // ignore: deprecated_member_use
                              cacheExtent: 1500.0,
                              // Clear the floating + button, even at 200% text.
                              padding: EdgeInsets.only(
                                bottom:
                                    MediaQuery.of(context).padding.bottom + 120,
                              ),
                              itemCount:
                                  filtered.length + (urgentApp != null ? 1 : 0),
                              itemBuilder: (context, index) {
                                final revealOrder = index + 1;
                                // If urgent banner exists, render it at index 0
                                if (urgentApp != null &&
                                    urgentScholarship != null) {
                                  if (index == 0) {
                                    return Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 12,
                                      ),
                                      child: StudentTabReveal(
                                        order: revealOrder,
                                        child: _UrgentDeadlineBanner(
                                          application: urgentApp,
                                          scholarship: urgentScholarship,
                                        ),
                                      ),
                                    );
                                  }
                                  index--;
                                }

                                final app = filtered[index];
                                return StudentTabReveal(
                                  order: revealOrder,
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: _ApplicationCard(
                                      application: app,
                                      scholarship: byId[app.scholarshipId],
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                ),
              ),
            ],
          ),
        );
        return trackingContent;
      },
    );
  }

  Widget _buildFilteredEmpty(
    BuildContext context,
    WidgetRef ref,
    ApplicationStatus? status,
  ) {
    final label = status == null
        ? 'this status'
        : ApplicationStatusUi.of(status).label.toLowerCase();

    return Center(
      child: EmptyView(
        icon: Icons.filter_alt_off_rounded,
        title: 'No $label applications',
        message:
            'You have no applications with this status yet. Tap another '
            'status or show all applications to keep tracking.',
        actionLabel: 'Show all applications',
        onAction: () => ref.read(applicationFilterProvider.notifier).reset(),
      ),
    );
  }

  Widget _buildTrackerSkeleton() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          SizedBox(height: 4),
          SkeletonBand(height: 104, borderRadius: kRadiusCard),
          SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              SkeletonBand(width: 80, height: 28, borderRadius: 20),
              SkeletonBand(width: 90, height: 28, borderRadius: 20),
              SkeletonBand(width: 100, height: 28, borderRadius: 20),
            ],
          ),
          SizedBox(height: 10),
          Row(
            children: [
              SkeletonBand(width: 60, height: 32, borderRadius: 20),
              SizedBox(width: 6),
              SkeletonBand(width: 100, height: 32, borderRadius: 20),
              SizedBox(width: 6),
              SkeletonBand(width: 90, height: 32, borderRadius: 20),
            ],
          ),
          SizedBox(height: 14),
          SkeletonBand(height: 130, borderRadius: kRadiusCard),
          SizedBox(height: 12),
          SkeletonBand(height: 130, borderRadius: kRadiusCard),
        ],
      ),
    );
  }
}

/// Potential Award Metric Card with Soft Ambient Gradient matching Stitch design.
class _PotentialAwardCard extends StatelessWidget {
  const _PotentialAwardCard({
    required this.totalPotential,
    required this.applications,
    required this.counts,
    this.immediate = false,
  });

  final double totalPotential;
  final List<Application> applications;
  final Map<ApplicationStatus, int> counts;
  final bool immediate;

  @override
  Widget build(BuildContext context) {
    final activeCount = applications
        .where(
          (a) =>
              a.status != ApplicationStatus.rejected &&
              a.status != ApplicationStatus.withdrawn,
        )
        .length;

    // Let enlarged text use the card width instead of splitting an amount.
    final stackAward =
        MediaQuery.textScalerOf(context).scale(21) > 28 &&
        MediaQuery.sizeOf(context).width < 480;
    final approvedCount = counts[ApplicationStatus.approved] ?? 0;
    final underReviewCount = counts[ApplicationStatus.underReview] ?? 0;

    return PressableScale(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              context.adapt(Color(0xFF00351C)), // Deep Bridge Green Primary
              context.adapt(Color(0xFF0F4D2E)), // Primary Container
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(kRadiusCard),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1A0F4D2E),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Stack(
          children: [
            // Background geometric circle watermark
            Positioned(
              right: -20,
              bottom: -20,
              child: Opacity(
                opacity: 0.08,
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: context.adapt(Colors.white),
                  ),
                ),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Flex(
                  direction: stackAward ? Axis.vertical : Axis.horizontal,
                  crossAxisAlignment: stackAward
                      ? CrossAxisAlignment.start
                      : CrossAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      flex: stackAward ? 0 : 1,
                      fit: FlexFit.tight,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Total potential awards',
                            style: AppTypography.style(
                              AppTextRole.label,
                              fontSize: 12,
                              letterSpacing: 0.2,
                              color: context.adapt(Color(0xFFB3F1C6)),
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              CountUpAnimation(
                                targetValue: totalPotential.toInt(),
                                prefix: '₱',
                                immediate: immediate,
                                style: AppTypography.style(
                                  AppTextRole.metric,
                                  fontSize: 18,
                                  color: context.adapt(Colors.white),
                                  letterSpacing: -0.5,
                                  height: 1.25,
                                ),
                              ),
                              Text(
                                'applied value',
                                style: AppTypography.style(
                                  AppTextRole.caption,
                                  fontSize: 12,
                                  color: context.adapt(Color(0xFF98D4AB)),
                                  height: 1.4,
                                  letterSpacing: 0,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8, height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: context.adapt(Colors.white).withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: context.adapt(Color(0xFFB3F1C6)), // Neutral light dot
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '$activeCount Active',
                            style: AppTypography.style(
                              AppTextRole.metric,
                              fontSize: 12,
                              color: context.adapt(Colors.white),
                              height: 1.25,
                              letterSpacing: 0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '$approvedCount Approved • $underReviewCount Under review',
                  style: AppTypography.style(
                    AppTextRole.caption,
                    fontSize: 12,
                    color: context.adapt(Color(0xFFB3F1C6)),
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryBar extends StatelessWidget {
  const _SummaryBar({required this.applications});

  final List<Application> applications;

  @override
  Widget build(BuildContext context) {
    final total = applications.length;
    final pending = ApplicationFilters.pendingCount(applications);
    final approved = ApplicationFilters.approvedCount(applications);

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        _SummaryPill(
          key: const ValueKey('application-summary-total'),
          icon: Icons.send_outlined,
          label: '$total Total',
        ),
        _SummaryPill(
          key: const ValueKey('application-summary-pending'),
          icon: Icons.schedule_rounded,
          label: '$pending Submitted',
        ),
        _SummaryPill(
          key: const ValueKey('application-summary-approved'),
          icon: Icons.check_circle_outline_rounded,
          label: '$approved Approved',
        ),
      ],
    );
  }
}

class _SummaryPill extends StatelessWidget {
  const _SummaryPill({super.key, required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: context.colors.tagBackground,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: context.colors.tagForeground),
            const SizedBox(width: 5),
            Text(
              label,
              style: AppTypography.style(
                AppTextRole.label,
                fontSize: 12,
                color: context.colors.tagForeground,
                height: 1.25,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusFilterBar extends StatelessWidget {
  const _StatusFilterBar({
    required this.counts,
    required this.selected,
    required this.onSelect,
  });

  final Map<ApplicationStatus, int> counts;
  final ApplicationStatus? selected;
  final ValueChanged<ApplicationStatus?> onSelect;

  @override
  Widget build(BuildContext context) {
    final total = counts.values.fold<int>(0, (sum, count) => sum + count);

    return SingleChildScrollView(
      physics: const AppleBouncingScrollPhysics(),
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _StatusFilterChip(
            key: const ValueKey('application-filter-all'),
            label: 'All',
            count: total,
            selected: selected == null,
            onTap: () => onSelect(null),
          ),
          for (final status in ApplicationStatus.values) ...[
            const SizedBox(width: 6),
            _StatusFilterChip(
              key: ValueKey('application-filter-${status.dbValue}'),
              label: ApplicationStatusUi.of(status).label,
              count: counts[status] ?? 0,
              selected: selected == status,
              onTap: () => onSelect(status),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusFilterChip extends StatelessWidget {
  const _StatusFilterChip({
    super.key,
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? context.adapt(Colors.white) : context.adapt(Color(0xFF161C27));
    final background = selected ? context.colors.brand : context.adapt(Color(0xFFF0F0F0));
    final border = selected ? context.colors.brand : context.adapt(Color(0xFFE2E8E5));

    return PressableScale(
      child: Semantics(
        button: true,
        selected: selected,
        label: '$label ($count)',
        child: Material(
          color: background,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            borderRadius: BorderRadius.circular(20),
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
              decoration: BoxDecoration(
                border: Border.all(color: border, width: 1.0),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (label == 'Approved') ...[
                    Icon(
                      Icons.verified_rounded,
                      size: 13,
                      color: selected ? context.adapt(Colors.white) : context.adapt(Color(0xFF0F4D2E)),
                    ),
                    const SizedBox(width: 4),
                  ] else if (label == 'Under review' && selected) ...[
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: context.adapt(Color(0xFFD2E4FF)),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                  ],
                  Text(
                    '$label ($count)',
                    style: AppTypography.style(
                      AppTextRole.badge,
                      fontSize: 12,
                      color: foreground,
                      height: 1.25,
                      letterSpacing: 0,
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
}

/// Urgent Deadline Alert Banner (Stitch lines 38-60)
class _UrgentDeadlineBanner extends StatelessWidget {
  const _UrgentDeadlineBanner({
    required this.application,
    required this.scholarship,
  });

  final Application application;
  final Scholarship scholarship;

  @override
  Widget build(BuildContext context) {
    final daysLeft = scholarship.deadline.difference(DateTime.now()).inDays;
    final timeLabel = daysLeft <= 1
        ? 'Due in 24 hours'
        : 'Due in $daysLeft days';

    return PressableScale(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: context.adapt(Color(0xFFFFDAD6)).withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(kRadiusCard),
          border: Border.all(
            color: context.adapt(Color(0xFFBA1A1A)).withValues(alpha: 0.3),
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x08BA1A1A),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: context.adapt(Color(0xFFBA1A1A)),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.alarm_rounded,
                size: 18,
                color: context.adapt(Colors.white),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          timeLabel,
                          style: AppTypography.style(
                            AppTextRole.label,
                            fontSize: 12,
                            color: context.adapt(Color(0xFFBA1A1A)),
                            letterSpacing: 0.2,
                            height: 1.25,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '1 action needed',
                        style: AppTypography.style(
                          AppTextRole.cardTitle,
                          fontSize: 12,
                          color: context.adapt(Color(0xFF93000A)),
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${scholarship.title} requires completing your application before the deadline.',
                    style: AppTypography.style(
                      AppTextRole.caption,
                      fontSize: 12.5,
                      color: context.adapt(Color(0xFF93000A)),
                      height: 1.35,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 8),
                  InkWell(
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ApplicationDetailScreen(
                            applicationId: application.id,
                            initial: application,
                          ),
                        ),
                      );
                    },
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            application.status == ApplicationStatus.draft
                                ? 'Resume draft'
                                : 'View submission',
                            style: AppTypography.style(
                              AppTextRole.button,
                              fontSize: 12.5,
                              color: context.adapt(Color(0xFFBA1A1A)),
                              height: 1.25,
                              letterSpacing: 0,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 14,
                            color: context.adapt(Color(0xFFBA1A1A)),
                          ),
                        ],
                      ),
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
}

/// Application Card: Renders 4 distinct Stitch V2 card variants based on status
class _ApplicationCard extends StatelessWidget {
  const _ApplicationCard({
    required this.application,
    required this.scholarship,
  });

  final Application application;
  final Scholarship? scholarship;

  @override
  Widget build(BuildContext context) {
    final scholarshipKnown = scholarship != null;
    final isApproved =
        application.status == ApplicationStatus.approved ||
        application.status == ApplicationStatus.awarded;
    final isDraft = application.status == ApplicationStatus.draft;

    final formattedAmount = _grantValue(scholarship);
    final amountStyle = AppTypography.style(
      AppTextRole.metric,
      fontSize: 15,
      color: isApproved
          ? context.adapt(Color(0xFF00351C))
          : context.colors.onSurface,
      height: 1.25,
      letterSpacing: 0,
    );

    return PressableScale(
      child: Semantics(
        button: true,
        label: scholarshipKnown
            ? 'Open application for ${scholarship!.title}'
            : 'Open application',
        child: Material(
          color: context.adapt(Colors.white),
          borderRadius: BorderRadius.circular(kRadiusCard),
          child: InkWell(
            borderRadius: BorderRadius.circular(kRadiusCard),
            onTap: () => _openApplicationDetail(context),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: context.colors.cardDecoration.copyWith(
                border: isApproved
                    ? Border.all(color: context.colors.brand, width: 1)
                    : Border.fromBorderSide(context.colors.hairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top Row: Status chip + Amount. A very large amount cannot
                  // wrap, so when it would take most of the width it drops
                  // under the chips instead of squeezing them (no overflow).
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final amountPainter = TextPainter(
                        text: TextSpan(text: formattedAmount, style: amountStyle),
                        textDirection: Directionality.of(context),
                        textScaler: MediaQuery.textScalerOf(context),
                      )..layout();
                      final stacked =
                          amountPainter.width + 8 > constraints.maxWidth * 0.62;
                      amountPainter.dispose();
                      final chips = Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        children: [
                          ApplicationStatusChip(status: application.status),
                          if (application.appliedAt != null)
                            Text(
                              _formatDate(application.appliedAt!),
                              style: AppTypography.style(
                                AppTextRole.caption,
                                fontSize: 12,
                                color: context.adapt(Color(0xFF404942)),
                                height: 1.4,
                                letterSpacing: 0,
                              ),
                            ),
                        ],
                      );
                      final amount = Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(formattedAmount, style: amountStyle),
                          Text(
                            'Per annum',
                            style: AppTypography.style(
                              AppTextRole.caption,
                              fontSize: 12,
                              color: context.adapt(kOnSurfaceVariant),
                              letterSpacing: 0,
                              height: 1.25,
                            ),
                          ),
                        ],
                      );
                      if (stacked) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            chips,
                            const SizedBox(height: 6),
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: amount,
                            ),
                          ],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(child: chips),
                          const SizedBox(width: 8),
                          amount,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 10),

                  // Scholarship Title
                  Text(
                    scholarship?.title ?? 'Scholarship unavailable',
                    style: AppTypography.style(
                      AppTextRole.cardTitle,
                      fontSize: 15,
                      color: context.adapt(Color(0xFF161C27)),
                      letterSpacing: -0.2,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 2),

                  // Provider & Proof ID
                  Text.rich(
                    TextSpan(
                      text:
                          '${scholarship?.provider ?? "National Scholarship Council"} ',
                      style: AppTypography.style(
                        AppTextRole.caption,
                        fontSize: 12,
                        color: context.adapt(Color(0xFF404942)),
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                      children: [
                        const TextSpan(text: '• Proof: '),
                        TextSpan(
                          text:
                              '#REC-${application.id.substring(0, application.id.length.clamp(0, 6)).toUpperCase()}',
                          style: AppTypography.style(
                            AppTextRole.caption,
                            fontSize: 12,
                            color: context.adapt(kSecondary),
                            height: 1.25,
                            letterSpacing: 0,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Status-Specific Body Content
                  if (application.status == ApplicationStatus.underReview) ...[
                    _buildUnderReviewSection(context),
                  ] else if (isApproved) ...[
                    _buildApprovedSection(context),
                  ] else if (isDraft) ...[
                    _buildDraftSection(context),
                  ] else ...[
                    _buildDefaultSection(context, scholarshipKnown),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUnderReviewSection(BuildContext context) {
    return Column(
      children: [
        _ApplicationTimelineStepper(status: application.status),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.tonal(
            style: FilledButton.styleFrom(
              backgroundColor: context.adapt(Color(0xFFF0F0F0)),
              foregroundColor: context.adapt(Color(0xFF161C27)),
              minimumSize: const Size(44, 44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            onPressed: () => _openApplicationDetail(context),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.description_outlined,
                  size: 16,
                  color: context.adapt(kSecondary),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'View submission PDF',
                    textAlign: TextAlign.center,
                    style: AppTypography.style(
                      AppTextRole.button,
                      fontSize: 12,
                      height: 1.25,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Approved / Won Celebration Card Section
  Widget _buildApprovedSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: context.adapt(Color(0xFFF0F0F0)),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: context.adapt(Color(0xFFB3F1C6))),
          ),
          child: Row(
            children: [
              Icon(
                Icons.event_available_rounded,
                size: 18,
                color: context.adapt(Color(0xFF583F00)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Next step required',
                      style: AppTypography.style(
                        AppTextRole.badge,
                        fontSize: 12,
                        color: context.adapt(Color(0xFF583F00)),
                        letterSpacing: 0,
                        height: 1.25,
                      ),
                    ),
                    Text(
                      'Accept award package before Nov 15, 2026',
                      style: AppTypography.style(
                        AppTextRole.caption,
                        fontSize: 12,
                        color: context.adapt(Color(0xFF161C27)),
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            key: const ValueKey('accept-award-package-btn'),
            style: FilledButton.styleFrom(
              backgroundColor: context.adapt(Color(0xFF0F4D2E)),
              foregroundColor: context.adapt(Colors.white),
              minimumSize: const Size(44, 44),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => _openApplicationDetail(context),
            icon: const Icon(Icons.celebration_rounded, size: 18),
            label: Text(
              'Accept & sign award package',
              textAlign: TextAlign.center,
              style: AppTypography.style(
                AppTextRole.button,
                fontSize: 13,
                height: 1.25,
                letterSpacing: 0,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Draft Card Section with Checklist
  Widget _buildDraftSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: context.adapt(Color(0xFFF0F0F0)),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            'Review your draft and attached documents.',
            style: AppTypography.style(
              AppTextRole.body,
              fontSize: 12,
              color: context.adapt(Color(0xFF161C27)),
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.timelapse_rounded,
                    size: 15,
                    color: context.adapt(Color(0xFFBA1A1A)),
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      scholarship != null
                          ? deadlineLabel(scholarship!.deadline)
                          : 'Deadline unavailable',
                      style: AppTypography.style(
                        AppTextRole.caption,
                        fontSize: 12,
                        color: context.adapt(Color(0xFFBA1A1A)),
                        height: 1.25,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                backgroundColor: context.adapt(Color(0xFFF0F0F0)),
                foregroundColor: context.adapt(Color(0xFF161C27)),
                minimumSize: const Size(44, 44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
              ),
              onPressed: () => _openApplicationDetail(context),
              icon: const Icon(Icons.arrow_forward_rounded, size: 15),
              label: Text(
                'Continue',
                style: AppTypography.style(
                  AppTextRole.button,
                  fontSize: 12,
                  height: 1.25,
                  letterSpacing: 0,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Default / Submitted / Withdrawn / Rejected Section
  Widget _buildDefaultSection(BuildContext context, bool scholarshipKnown) {
    // Deadlines only matter while the application is still in flight.
    final showDeadline = scholarshipKnown && application.status.isPending;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            if (showDeadline)
              _MetaChip(
                icon: Icons.event_rounded,
                label: deadlineLabel(scholarship!.deadline),
              ),
            if (application.appliedAt != null)
              _MetaChip(
                icon: Icons.send_rounded,
                label: 'Applied ${_formatDate(application.appliedAt!)}',
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Review rounds commence in 8 days',
                style: AppTypography.style(
                  AppTextRole.caption,
                  fontSize: 12,
                  color: context.adapt(kOnSurfaceVariant),
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: () => _openApplicationDetail(context),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'View packet',
                      style: AppTypography.style(
                        AppTextRole.button,
                        fontSize: 12,
                        color: context.adapt(kSecondary),
                        height: 1.25,
                        letterSpacing: 0,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.open_in_new_rounded,
                      size: 14,
                      color: context.adapt(kSecondary),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _openApplicationDetail(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ApplicationDetailScreen(
          applicationId: application.id,
          initial: application,
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }
}

/// 4-Step Application Progress Stepper matching Stitch timeline.
class _ApplicationTimelineStepper extends StatelessWidget {
  const _ApplicationTimelineStepper({required this.status});

  final ApplicationStatus status;

  int _currentStepIndex() {
    switch (status) {
      case ApplicationStatus.draft:
        return 0;
      case ApplicationStatus.submitted:
        return 1;
      case ApplicationStatus.underReview:
        return 2;
      case ApplicationStatus.approved:
      case ApplicationStatus.awarded:
      case ApplicationStatus.rejected:
      case ApplicationStatus.withdrawn:
        return 3;
    }
  }

  String _microStatusText() {
    switch (status) {
      case ApplicationStatus.draft:
        return 'Draft in progress';
      case ApplicationStatus.submitted:
        return 'Application received & logged';
      case ApplicationStatus.underReview:
        return 'Committee deliberating';
      case ApplicationStatus.approved:
      case ApplicationStatus.awarded:
        return 'Application approved! Award verified.';
      case ApplicationStatus.rejected:
        return 'Evaluation concluded';
      case ApplicationStatus.withdrawn:
        return 'Application withdrawn';
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentIndex = _currentStepIndex();
    const steps = ['Draft', 'Submitted', 'Review', 'Decision'];
    // At enlarged text a step label no longer fits its 52px column without
    // splitting mid-word, so the steps wrap as icon + label pairs instead.
    final stackSteps = MediaQuery.textScalerOf(context).scale(12) > 15;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: context.adapt(Color(0xFFF0F0F0)).withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          if (stackSteps)
            Wrap(
              spacing: 14,
              runSpacing: 8,
              children: [
                for (int i = 0; i < steps.length; i++)
                  _StepNode(
                    label: steps[i],
                    isCompleted: i < currentIndex,
                    isActive: i == currentIndex,
                    horizontal: true,
                  ),
              ],
            )
          else
            Row(
              children: [
                for (int i = 0; i < steps.length; i++) ...[
                  if (i > 0)
                    Expanded(
                      child: Container(
                        height: 2.5,
                        margin: const EdgeInsets.only(bottom: 16),
                        color: i <= currentIndex
                            ? context.colors.brand
                            : context.adapt(Color(0xFFC0C9C0)),
                      ),
                    ),
                  _StepNode(
                    label: steps[i],
                    isCompleted: i < currentIndex,
                    isActive: i == currentIndex,
                  ),
                ],
              ],
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    status == ApplicationStatus.underReview
                        ? Icons.hourglass_top_rounded
                        : Icons.info_outline_rounded,
                    size: 14,
                    color: context.adapt(Color(0xFF436084)),
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      _microStatusText(),
                      style: AppTypography.style(
                        AppTextRole.caption,
                        fontSize: 12,
                        color: context.adapt(Color(0xFF404942)),
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                status == ApplicationStatus.underReview
                    ? 'Est. decision: Oct 20'
                    : 'Step ${currentIndex + 1} of 4',
                style: AppTypography.style(
                  AppTextRole.caption,
                  fontSize: 12,
                  color: context.adapt(Color(0xFF161C27)),
                  height: 1.25,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepNode extends StatelessWidget {
  const _StepNode({
    required this.label,
    required this.isCompleted,
    required this.isActive,
    this.horizontal = false,
  });

  final bool horizontal;
  final String label;
  final bool isCompleted;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    Color circleColor;
    Widget child;

    if (isCompleted) {
      circleColor = context.colors.brand;
      child = Icon(Icons.check, size: 14, color: context.adapt(Colors.white));
    } else if (isActive) {
      circleColor = context.adapt(Color(0xFF436084)); // Stitch secondary
      child = Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          color: context.adapt(Colors.white),
          shape: BoxShape.circle,
        ),
      );
    } else {
      circleColor = context.adapt(kSurfaceContainerHigh);
      child = Container(
        width: 5,
        height: 5,
        decoration: BoxDecoration(
          color: context.adapt(Color(0xFF707971)),
          shape: BoxShape.circle,
        ),
      );
    }

    if (horizontal) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: circleColor,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: child,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: AppTypography.style(
                AppTextRole.label,
                fontSize: 12,
                color: isActive
                    ? context.adapt(Color(0xFF161C27))
                    : context.adapt(Color(0xFF707971)),
                height: 1.25,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      );
    }

    return SizedBox(
      width: 52,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: circleColor,
              shape: BoxShape.circle,
              boxShadow: isActive
                  ? const [
                      BoxShadow(
                        color: Color(0x66ABC9F2),
                        blurRadius: 0,
                        spreadRadius: 3,
                      ),
                    ]
                  : null,
            ),
            alignment: Alignment.center,
            child: child,
          ),
          const SizedBox(height: 4),
          Text(
            '$label\u200B',
            textAlign: TextAlign.center,
            style: AppTypography.style(
              AppTextRole.label,
              fontSize: 12,
              color: isActive
                  ? context.adapt(Color(0xFF161C27))
                  : context.adapt(Color(0xFF707971)),
              height: 1.25,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: context.colors.tagBackground,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: context.colors.tagForeground),
          const SizedBox(width: 4.5),
          Flexible(
            child: Text(
              label,
              style: AppTypography.style(
                AppTextRole.label,
                fontSize: 12,
                color: context.colors.tagForeground,
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Stitch Initial Empty State (`scholaris_no_applications_yet_tracker_initial_state`)
class _EmptyApplicationsState extends ConsumerWidget {
  const _EmptyApplicationsState();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scholarshipsAsync = ref.watch(scholarshipsProvider);
    final count = scholarshipsAsync.valueOrNull?.length ?? 38;

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: AppleBouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Hero Empty State Card
          Container(
            padding: const EdgeInsets.all(24),
            decoration: context.colors.cardDecoration,
            child: Column(
              children: [
                // Consoling Mascot Hero
                const MascotPoseView(pose: MascotPose.consoling, height: 110),
                const SizedBox(height: 16),
                Text(
                  'No applications yet',
                  textAlign: TextAlign.center,
                  style: AppTypography.style(
                    AppTextRole.sectionTitle,
                    fontSize: 20,
                    color: context.adapt(Color(0xFF161C27)),
                    height: 1.25,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  "You haven't applied to anything yet",
                  textAlign: TextAlign.center,
                  style: AppTypography.style(
                    AppTextRole.sectionTitle,
                    fontSize: 13,
                    color: context.adapt(Color(0xFF0F4D2E)),
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Your scholarship journey starts with your first application! Students who submit to at least 4 to 6 matched programs have an 83% higher chance of securing college funding.',
                  textAlign: TextAlign.center,
                  style: AppTypography.style(
                    AppTextRole.body,
                    fontSize: 13,
                    color: context.adapt(Color(0xFF404942)),
                    height: 1.45,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: PressableScale(
                    child: ElevatedButton(
                      onPressed: () {
                        ref.read(homeTabIndexProvider.notifier).selectTab(1);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: context.colors.brand,
                        foregroundColor: context.adapt(Colors.white),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        elevation: 0,
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Start applying',
                            style: AppTypography.style(
                              AppTextRole.button,
                              fontSize: 13,
                              height: 1.25,
                              letterSpacing: 0,
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Icon(Icons.arrow_forward_rounded, size: 16),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Icon(
                      Icons.verified_rounded,
                      size: 16,
                      color: context.adapt(Color(0xFF0F4D2E)),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '$count grants eligible for your profile',
                      style: AppTypography.style(
                        AppTextRole.badge,
                        fontSize: 12,
                        color: context.adapt(kSecondary),
                        height: 1.25,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          // Educational Roadmap: What happens when you apply
          Row(
            children: [
              Icon(
                Icons.flag_rounded,
                size: 20,
                color: context.adapt(Color(0xFF0F4D2E)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'What happens when you apply',
                  style: AppTypography.style(
                    AppTextRole.sectionTitle,
                    fontSize: 15,
                    color: context.adapt(Color(0xFF161C27)),
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.adapt(Color(0xFFF0F0F0)),
              borderRadius: BorderRadius.circular(kRadiusCard),
              border: Border.all(color: context.adapt(Color(0xFFE2E8E5)), width: 1.0),
            ),
            child: Column(
              children: [
                _RoadmapStep(
                  number: '1',
                  color: context.adapt(Color(0xFF00351C)),
                  title: 'Browse matched Philippine grants',
                  description: 'Discover government & private awards from DOST-SEI, CHED Merit, and regional LGU subsidies matched to your field.',
                ),
                Container(
                  width: 2,
                  height: 16,
                  margin: const EdgeInsets.only(left: 14),
                  color: context.adapt(Color(0xFFC0C9C0)),
                ),
                _RoadmapStep(
                  number: '2',
                  color: context.adapt(Color(0xFF0F4D2E)),
                  title: 'One-tap credential submission',
                  description: 'Fast-track applications using your verified Philippine university credentials, authenticated CRS grades, and uploaded TCG.',
                ),
                Container(
                  width: 2,
                  height: 16,
                  margin: const EdgeInsets.only(left: 14),
                  color: context.adapt(Color(0xFFC0C9C0)),
                ),
                _RoadmapStep(
                  number: '3',
                  color: context.adapt(Color(0xFF436084)),
                  title: 'Track live review deliberation',
                  description: 'Receive real-time timestamp updates as evaluation committees screen requirements, schedule interviews, and release stipends.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // Document Preparation Tip Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: context.colors.cardDecoration,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: context.adapt(Color(0xFFF0F0F0)),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.fact_check_rounded,
                    size: 20,
                    color: context.adapt(Color(0xFF0F4D2E)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Document preparation',
                        style: AppTypography.style(
                          AppTextRole.label,
                          fontSize: 12,
                          color: context.adapt(Color(0xFF436084)),
                          letterSpacing: 0,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Preparing grades & certs?',
                        style: AppTypography.style(
                          AppTextRole.cardTitle,
                          fontSize: 13,
                          color: context.adapt(Color(0xFF161C27)),
                          height: 1.25,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Need tips on requesting your True Copy of Grades (TCG) or PSA birth certificate? Check requirements before deadlines arrive.',
                        style: AppTypography.style(
                          AppTextRole.caption,
                          fontSize: 12,
                          color: context.adapt(Color(0xFF404942)),
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // Suggested For You Preview Card (Stitch lines 135-164)
          Wrap(
            spacing: 12,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                'Suggested for you',
                style: AppTypography.style(
                  AppTextRole.sectionTitle,
                  fontSize: 15,
                  color: context.adapt(Color(0xFF161C27)),
                  height: 1.25,
                  letterSpacing: 0,
                ),
              ),
              GestureDetector(
                onTap: () {
                  ref.read(homeTabIndexProvider.notifier).selectTab(1);
                },
                child: Text(
                  'View all ($count)',
                  style: AppTypography.style(
                    AppTextRole.button,
                    fontSize: 12,
                    color: context.colors.brand,
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: context.colors.cardDecoration,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text.rich(
                      TextSpan(
                        text: '₱40,000',
                        style: AppTypography.style(
                          AppTextRole.metric,
                          fontSize: 17,
                          color: context.adapt(Color(0xFF0F4D2E)),
                          height: 1.25,
                          letterSpacing: -0.15,
                        ),
                        children: [
                          TextSpan(
                            text: ' / sem',
                            style: AppTypography.style(
                              AppTextRole.caption,
                              fontSize: 12,
                              color: context.adapt(kOnSurfaceVariant),
                              height: 1.4,
                              letterSpacing: 0,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: context.adapt(Color(0xFFF0F0F0)),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: context.adapt(Color(0xFF0F4D2E)),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '98% fit',
                            style: AppTypography.style(
                              AppTextRole.badge,
                              fontSize: 12,
                              color: context.adapt(Color(0xFF0F4D2E)),
                              height: 1.25,
                              letterSpacing: 0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'DOST-SEI Merit Scholarship 2025',
                  style: AppTypography.style(
                    AppTextRole.cardTitle,
                    fontSize: 15,
                    color: context.adapt(Color(0xFF161C27)),
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Department of Science and Technology',
                  style: AppTypography.style(
                    AppTextRole.caption,
                    fontSize: 12,
                    color: context.adapt(Color(0xFF404942)),
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 14,
                          color: context.adapt(Color(0xFFBA1A1A)),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'Closes in 6 days',
                            style: AppTypography.style(
                              AppTextRole.badge,
                              fontSize: 12,
                              color: context.adapt(Color(0xFFBA1A1A)),
                              height: 1.25,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                      ],
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: context.adapt(Color(0xFFF0F0F0)),
                        foregroundColor: context.adapt(Color(0xFF0F4D2E)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                      ),
                      onPressed: () {
                        ref.read(homeTabIndexProvider.notifier).selectTab(1);
                      },
                      child: Text(
                        'Draft application',
                        style: AppTypography.style(
                          AppTextRole.button,
                          fontSize: 12,
                          height: 1.25,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RoadmapStep extends StatelessWidget {
  const _RoadmapStep({
    required this.number,
    required this.color,
    required this.title,
    required this.description,
  });

  final String number;
  final Color color;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: Text(
            number,
            style: AppTypography.style(
              AppTextRole.label,
              fontSize: 13,
              color: context.adapt(Colors.white),
              height: 1.25,
              letterSpacing: 0,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTypography.style(
                  AppTextRole.cardTitle,
                  fontSize: 13,
                  color: context.adapt(Color(0xFF161C27)),
                  height: 1.25,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: AppTypography.style(
                  AppTextRole.body,
                  fontSize: 12,
                  color: context.adapt(Color(0xFF404942)),
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

double _scholarshipAmountValue(Scholarship? scholarship) {
  if (scholarship == null) return 50000;
  return scholarship.amount;
}

String _grantValue(Scholarship? scholarship) {
  if (scholarship == null) return '₱50,000';
  return scholarship.formattedAmount;
}
