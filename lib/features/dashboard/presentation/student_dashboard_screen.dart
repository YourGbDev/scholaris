import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:scholaris/features/home/presentation/widgets/student_tab_entrance.dart';
// lib/features/dashboard/presentation/student_dashboard_screen.dart
//
// Scholaris student overview: current application, saved work and opportunities.
//
// Features:
// - Sticky header with Scholaris logo, notifications, and account settings
// - Personalized greeting with student name & daily opportunities counter
// - Contextual application progress or a compact introduction to matches
// - 3 Quick-Stat tactile tiles: Saved, In progress, Closing soon / Up to date
// - Recommended for you section with scholarship cards and a See all action
// - A quiet "Pro tip" inset row
//
// Owner-approved November 9 visual pass: 24px between blocks and 12px inside
// a block, calm charcoal section titles, sentence case, and one meaning per
// color (green = actions/success, red = deadline urgency, decorative = gray).

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:scholaris/features/applications/models/application.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/applications/services/application_filters.dart';
import 'package:scholaris/features/bookmarks/providers/bookmarks_provider.dart';
import 'package:scholaris/features/home/presentation/home_screen.dart';
import 'package:scholaris/features/profile/models/student_profile.dart';
import 'package:scholaris/shared/widgets/student_header_actions.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/features/scholarships/providers/dashboard_provider.dart';
import 'package:scholaris/features/scholarships/providers/discovery_provider.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/features/scholarships/screens/saved_screen.dart';
import 'package:scholaris/features/scholarships/services/match_reasons.dart';
import 'package:scholaris/shared/theme/app_motion.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/widgets/responsive_container.dart';
import 'package:scholaris/shared/widgets/scholaris_mark.dart';
import 'package:scholaris/shared/widgets/scholarship_card.dart';
import 'package:scholaris/shared/widgets/mascot_pose_view.dart';
import 'package:scholaris/shared/widgets/greeting_mascot.dart';
import 'package:scholaris/shared/widgets/typography_diagnostics.dart';

class StudentDashboardScreen extends ConsumerStatefulWidget {
  const StudentDashboardScreen({
    super.key,
    this.savedGuideKey,
    this.progressGuideKey,
    this.scrollController,
    this.recommendationsGuideKey,
    this.detailsGuideKey,
  });
  final GlobalKey? savedGuideKey;
  final GlobalKey? progressGuideKey;
  final ScrollController? scrollController;
  final GlobalKey? recommendationsGuideKey;
  final GlobalKey? detailsGuideKey;

  @override
  ConsumerState<StudentDashboardScreen> createState() =>
      _StudentDashboardScreenState();
}

class _StudentDashboardScreenState
    extends ConsumerState<StudentDashboardScreen> {
  Widget _wrapSection({required int index, required Widget child}) =>
      StudentTabReveal(
        order: const [0, 1, 2, 3, 4, 5][index.clamp(0, 5)],
        structural: index < 5,
        immediate: index <= 2,
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(currentProfileProvider);
    final profile = profileAsync.valueOrNull;
    final dashboardAsync = ref.watch(dashboardProvider);
    final matchesAsync = ref.watch(matchesProvider);
    final matches = matchesAsync.valueOrNull ?? const <Scholarship>[];
    final bookmarkIds =
        ref.watch(bookmarksProvider).valueOrNull ?? const <String>{};
    final appliedIds = ApplicationFilters.activeAppliedScholarshipIds(
      ref.watch(applicationsProvider).valueOrNull ?? const <Application>[],
    );

    // A saved-set update briefly recomputes the aggregate. Keep its existing
    // layout while the source data is ready, but hide retained data when an
    // auth transition or real source refresh is still loading.
    final sourcesReady = [
      profileAsync,
      matchesAsync,
      ref.watch(scholarshipsProvider),
      ref.watch(applicationsProvider),
      ref.watch(bookmarksProvider),
    ].every((value) => value.hasValue && !value.isLoading && !value.hasError);
    final summaryReady =
        dashboardAsync.hasValue &&
        !dashboardAsync.hasError &&
        (!dashboardAsync.isLoading || sourcesReady);
    final info =
        (summaryReady ? dashboardAsync.valueOrNull : null) ??
        const DashboardInfo(
          matchCount: 0,
          closingSoonCount: 0,
          savedCount: 0,
          appliedCount: 0,
          pendingApplicationCount: 0,
          closingSoonScholarships: [],
        );

    final firstName = profile?.fullName.trim().split(' ').first;
    final greetingName = (firstName != null && firstName.isNotEmpty)
        ? firstName
        : 'Student';

    // Calculate total matched value in Philippine Peso for downstream recommendations
    final opportunitiesCount = info.matchCount > 0
        ? info.matchCount
        : matches.length;
    final effectiveOpportunityCount = opportunitiesCount;

    final rawApps =
        ref.watch(applicationsProvider).valueOrNull ?? const <Application>[];
    Application? activeApp;
    for (final app in rawApps) {
      if (ApplicationFilters.isActive(app)) {
        activeApp = app;
        break;
      }
    }

    return Scaffold(
      backgroundColor: context.colors.canvas,
      body: SafeArea(
        bottom: false,
        child: ResponsiveContainer(
          child: RefreshIndicator(
            color: context.colors.brand,
            onRefresh: () async {
              ref.invalidate(dashboardReferenceNowProvider);
              ref.invalidate(dashboardProvider);
              ref.invalidate(currentProfileProvider);
              ref.invalidate(matchesProvider);
              ref.invalidate(scholarshipsProvider);
              ref.invalidate(applicationsProvider);
              ref.invalidate(bookmarksProvider);
            },
            child: ListView(
              controller: widget.scrollController,
              physics: const AppleBouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              padding: EdgeInsets.fromLTRB(
                20,
                4,
                20,
                MediaQuery.of(context).padding.bottom + 64 + 16,
              ),
              children: [
                // 1. Sticky Header
                _wrapSection(index: 0, child: _buildHeader(context)),
                // Nov 9: Home spacing tightened so the first scholarship card
                // (with its actions) sits fully above the lowered dock.
                const SizedBox(height: 12),

                // 2. Date & Dynamic Tagalog Greeting
                _wrapSection(
                  index: 1,
                  child: _buildDateAndGreeting(
                    greetingName,
                    profile: profile,
                    profileLoading: profileAsync.isLoading,
                    matchCount: matchesAsync.valueOrNull?.length,
                    matchesFailed: matchesAsync.hasError,
                  ),
                ),
                const SizedBox(height: 16),
                if (activeApp != null) ...[
                  _wrapSection(
                    index: 2,
                    child: _buildActiveAppBanner(context, ref, activeApp),
                  ),
                  const SizedBox(height: 12),
                ],

                // 4. Quick-Stat 3-Tile Grid
                _wrapSection(
                  index: 4,
                  child: _buildQuickStatGrid(context, ref, info, summaryReady),
                ),
                // The 44px section-header row adds its own air above titles.
                const SizedBox(height: 12),

                // 4b. Deadline Alert & Urgency Sections (when closing soon)
                if (info.closingSoonScholarships.isNotEmpty) ...[
                  _buildClosingSoonSection(
                    context,
                    ref,
                    info,
                    bookmarkIds,
                    appliedIds,
                    profile,
                  ),
                  const SizedBox(height: 24),
                ],

                // 5. Top Recommended For You Section
                _buildTopRecommendedSection(
                  context,
                  ref,
                  profile,
                  matchesAsync,
                  effectiveOpportunityCount,
                  bookmarkIds,
                  appliedIds,
                ),
                const SizedBox(height: 24),

                // 6. Pro tip inset row
                _wrapSection(index: 5, child: _buildProTipBentoBox()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --- 1. Sticky Header ---
  Widget _buildHeader(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final brand = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: context.colors.brandFill,
                borderRadius: BorderRadius.circular(12),
              ),
              // Owner-approved Nov 9 brand mark: cap with a gold tassel.
              child: Center(
                child: ExcludeSemantics(
                  child: ScholarisMark(color: context.colors.onBrand, size: 28),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: GestureDetector(
                onLongPress: () => showTypographyDiagnostics(context),
                child: Text(
                  'Scholaris',
                  // Restored to the pre-Nov 4 20pt wordmark (owner, Nov 9).
                  style: AppTypography.style(
                    AppTextRole.screenTitle,
                    fontSize: 20,
                    height: 1.2,
                    color: context.colors.textPrimary,
                    letterSpacing: -0.4,
                  ),
                ),
              ),
            ),
          ],
        );
        if (MediaQuery.textScalerOf(context).scale(20) > 26) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              brand,
              const Align(
                alignment: Alignment.centerRight,
                child: StudentHeaderActions(),
              ),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: brand),
            const StudentHeaderActions(),
          ],
        );
      },
    );
  }

  // --- Active Application Banner ---
  Widget _buildActiveAppBanner(
    BuildContext context,
    WidgetRef ref,
    Application app,
  ) {
    final String title;
    final String subtitle;
    final IconData icon;
    final Color iconColor;
    final Color bgColor;

    if (app.status == ApplicationStatus.approved ||
        app.status == ApplicationStatus.awarded) {
      icon = Icons.celebration_rounded;
      iconColor = context.colors.brandSoftInk;
      bgColor = context.colors.brandSoft;
      title = app.status == ApplicationStatus.awarded
          ? 'Scholarship awarded!'
          : 'Application approved';
      subtitle = app.status == ApplicationStatus.awarded
          ? 'View your award details in the tracker.'
          : 'View your approval letter and contact your provider for next steps.';
    } else if (app.status == ApplicationStatus.underReview) {
      icon = Icons.hourglass_top_rounded;
      iconColor = context.colors.goldInk;
      bgColor = context.colors.goldSurface;
      title = 'Application under review';
      subtitle = 'A provider is currently evaluating your application.';
    } else {
      icon = Icons.mark_email_read_rounded;
      iconColor = context.colors.infoInk;
      bgColor = context.colors.infoSurface;
      title = 'Application submitted';
      subtitle = 'Track your application.';
    }

    return PressableScale(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('hero-application-alert-banner'),
          onTap: () {
            ref.read(homeTabIndexProvider.notifier).selectTab(2);
          },
          borderRadius: BorderRadius.circular(kRadiusCard),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: context.colors.cardDecoration,
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: app.status == ApplicationStatus.underReview
                        ? context.colors.goldWash
                        : bgColor.withValues(alpha: 0.25),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 15, color: iconColor),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppTypography.style(
                          AppTextRole.cardTitle,
                          fontSize: 13,
                          height: 1.3,
                          color: context.colors.textPrimary,
                          letterSpacing: -.15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: AppTypography.style(
                          AppTextRole.subtitle,
                          fontSize: 13,
                          color: context.colors.textSecondary,
                          height: 1.45,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 13,
                  color: context.colors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --- 2. Dynamic Date & Tagalog Greeting ---
  Widget _buildDateAndGreeting(
    String greetingName, {
    required StudentProfile? profile,
    required bool profileLoading,
    required int? matchCount,
    required bool matchesFailed,
  }) {
    final now = DateTime.now();
    final dateStr = _formatDate(now);
    final greetingStr = '${_getTagalogGreeting(now)}, $greetingName!';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          dateStr,
          style: AppTypography.style(
            AppTextRole.caption,
            fontSize: 13,
            height: 1.3,
            color: context.colors.textSupporting,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          key: const ValueKey('student-home-welcome-card'),
          builder: (context, constraints) {
            final baseWidth = constraints.maxWidth < 330 ? 118.0 : 130.0;
            final portraitWidth =
                getMascotName(gender: profile?.gender) == 'Ari'
                ? baseWidth
                : baseWidth * 1.05;
            final word = TextPainter(
              text: TextSpan(
                text: 'Magandang',
                style: AppTypography.style(
                  AppTextRole.screenTitle,
                  fontSize: 20,
                  height: 1.2,
                  color: context.colors.brand,
                  letterSpacing: -.4,
                ),
              ),
              textDirection: Directionality.of(context),
              textScaler: MediaQuery.textScalerOf(context),
            )..layout();
            final stacked =
                constraints.maxWidth - portraitWidth - 16 < word.width + 12;
            word.dispose();
            final content = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  greetingStr,
                  style: AppTypography.style(
                    AppTextRole.screenTitle,
                    fontSize: 20,
                    height: 1.2,
                    color: context.colors.brand,
                    letterSpacing: -.4,
                  ).copyWith(color: context.colors.onSurface),
                ),
                const SizedBox(height: 8),
                _buildMatchIntroduction(
                  profileLoading: profileLoading,
                  matchCount: matchCount,
                  matchesFailed: matchesFailed,
                ),
              ],
            );
            final portrait = SizedBox(
              key: const ValueKey('student-home-companion'),
              width: portraitWidth,
              height: getMascotName(gender: profile?.gender) == 'Ari'
                  ? 132
                  : 140,
              child: profile == null
                  ? null
                  : GreetingMascotPortrait(
                      gender: profile.gender,
                      height: getMascotName(gender: profile.gender) == 'Ari'
                          ? 132
                          : 140,
                    ),
            );
            if (stacked) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(child: portrait),
                  const SizedBox(height: 12),
                  content,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                portrait,
                const SizedBox(width: 16),
                Expanded(child: content),
              ],
            );
          },
        ),
      ],
    );
  }

  String _formatDate(DateTime now) {
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final dayName = days[now.weekday - 1];
    final monthName = months[now.month - 1];
    return '$dayName, $monthName ${now.day}';
  }

  String _getTagalogGreeting(DateTime now) {
    final hour = now.hour;
    if (hour >= 5 && hour < 12) {
      return 'Magandang umaga';
    } else if (hour >= 12 && hour < 13) {
      return 'Magandang tanghali';
    } else if (hour >= 13 && hour < 18) {
      return 'Magandang hapon';
    } else {
      return 'Magandang gabi';
    }
  }

  Widget _buildMatchIntroduction({
    required bool profileLoading,
    required int? matchCount,
    required bool matchesFailed,
  }) {
    final matchVerb = matchCount == 1
        ? 'scholarship matches'
        : 'scholarships match';
    final countLabel = matchesFailed
        ? 'Matches unavailable'
        : profileLoading
        ? 'Getting your overview…'
        : matchCount == null
        ? 'Finding matches…'
        : '$matchCount $matchVerb your profile.';
    return Column(
      key: profileLoading ? const ValueKey('student-overview-loading') : null,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          countLabel,
          key: const ValueKey('stat-count-matches'),
          style: AppTypography.style(
            AppTextRole.subtitle,
            fontSize: 13,
            color: context.colors.textSecondary,
            height: 1.45,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 12),
        TextButton.icon(
          onPressed: () {
            HapticFeedback.lightImpact();
            ref.read(homeTabIndexProvider.notifier).selectTab(1);
          },
          style: TextButton.styleFrom(
            minimumSize: const Size(44, 44),
            foregroundColor: context.colors.brand,
            alignment: Alignment.centerLeft,
            padding: EdgeInsets.zero,
          ),
          label: Text(
            'Explore matches',
            style: AppTypography.style(
              AppTextRole.button,
              fontSize: 13,
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
          icon: const Icon(Icons.arrow_forward_rounded, size: 18),
          iconAlignment: IconAlignment.end,
        ),
      ],
    );
  }

  // --- 4. Quick-Stat 3-Tile Grid ---
  Widget _buildQuickStatGrid(
    BuildContext context,
    WidgetRef ref,
    DashboardInfo info,
    bool summaryReady,
  ) {
    final urgentCount = info.closingSoonCount;
    final upToDate = summaryReady && urgentCount == 0;

    final tiles = <Widget>[
      // Tile 1: Saved
      SizedBox(
        key: widget.savedGuideKey,
        child: _StatCard(
          itemKey: const ValueKey('stat-chip-saved'),
          countKey: const ValueKey('stat-count-saved'),
          icon: HugeIcons.strokeRoundedBookmark02,
          iconBg: context.colors.surfaceSubtle,
          iconColor: context.colors.textSupporting,
          count: summaryReady ? '${info.savedCount}' : '—',
          label: 'Saved',
          onTap: () {
            Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const SavedScreen()));
          },
        ),
      ),

      // Tile 2: In progress
      SizedBox(
        key: widget.progressGuideKey,
        child: _StatCard(
          itemKey: const ValueKey('stat-chip-applied'),
          countKey: const ValueKey('stat-count-applied'),
          icon: HugeIcons.strokeRoundedProgress,
          iconBg: context.colors.surfaceSubtle,
          iconColor: context.colors.textSupporting,
          count: summaryReady ? '${info.appliedCount}' : '—',
          label: 'In progress',
          onTap: () {
            ref.read(homeTabIndexProvider.notifier).selectTab(2);
          },
        ),
      ),

      // Tile 3: Closing soon (red = deadline urgency) or Up to date (neutral)
      SizedBox(
        child: _StatCard(
          itemKey: const ValueKey('stat-chip-urgent'),
          countKey: const ValueKey('stat-count-closing-soon'),
          icon: upToDate
              ? HugeIcons.strokeRoundedCheckmarkCircle02
              : HugeIcons.strokeRoundedHourglass,
          iconBg: urgentCount > 0
              ? context.colors.urgentSurface
              : context.colors.surfaceSubtle,
          iconColor: urgentCount > 0 ? context.colors.urgentInk : context.colors.textSupporting,
          count: !summaryReady
              ? '—'
              : urgentCount > 0
              ? '$urgentCount Action'
              : '0 Action',
          rawCount: summaryReady ? '$urgentCount' : '—',
          label: !summaryReady || urgentCount > 0
              ? 'Closing soon'
              : 'Up to date',
          isUrgent: urgentCount > 0,
          // The count is every open scholarship closing soon (the same
          // window as Discover's "Deadline < 14 days" chip), not the
          // student's applications, so it opens Discover with that filter
          // on. "Up to date" just opens Discover. Tabs stay mounted, so the
          // filter set here is what Discover shows.
          onTap: () {
            if (urgentCount > 0) {
              ref.read(discoveryFilterProvider.notifier).setClosingSoonOnly(true);
            }
            ref.read(homeTabIndexProvider.notifier).selectTab(1);
          },
        ),
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked = MediaQuery.textScalerOf(context).scale(13) > 18;
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                tiles[i],
              ],
            ],
          );
        }
        return Row(
          children: [
            for (var i = 0; i < tiles.length; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              Expanded(child: tiles[i]),
            ],
          ],
        );
      },
    );
  }

  // --- 5. Top Recommended For You Section ---
  Widget _buildTopRecommendedSection(
    BuildContext context,
    WidgetRef ref,
    StudentProfile? profile,
    AsyncValue<List<Scholarship>> matchesAsync,
    int totalCount,
    Set<String> bookmarkIds,
    Set<String> appliedIds,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        StudentTabReveal(
          order: 1,
          structural: true,
          child: _buildSectionHeader(
            context,
            title: 'Recommended for you',
            titleKey: widget.recommendationsGuideKey,
            action: TextButton(
              onPressed: () =>
                  ref.read(homeTabIndexProvider.notifier).selectTab(1),
              style: TextButton.styleFrom(
                minimumSize: const Size(44, 44),
                foregroundColor: context.colors.brand,
                padding: const EdgeInsets.symmetric(horizontal: 4),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    totalCount > 0 ? 'See all ($totalCount)' : 'See all',
                    style: AppTypography.style(
                      AppTextRole.button,
                      fontSize: 13,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, size: 16),
                ],
              ),
            ),
          ),
        ),
        SizedBox(height: _sectionHeaderGap(context)),
        matchesAsync.when(
          loading: () =>
              StudentTabReveal(order: 3, child: _buildDashboardSkeleton()),
          error: (_, _) => const SizedBox.shrink(),
          data: (items) {
            final list = items.isNotEmpty
                ? items.take(3).toList()
                : (ref.watch(scholarshipsProvider).valueOrNull ??
                          const <Scholarship>[])
                      .take(3)
                      .toList();
            if (list.isEmpty) {
              return StudentTabReveal(
                order: 3,
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: context.colors.cardDecoration,
                  child: Center(
                    child: Text(
                      'Complete your profile to discover matched scholarships.',
                      textAlign: TextAlign.center,
                      style: AppTypography.style(
                        AppTextRole.body,
                        fontSize: 13,
                        color: context.colors.textSecondary,
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListView.separated(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, i) {
                    final s = list[i];
                    final reasons = profile != null
                        ? matchReasonsFor(profile, s)
                        : const <String>[];
                    return StudentTabReveal(
                      order: 1 + i,
                      child: ScholarshipCard(
                        scholarship: s,
                        cardGuideKey: i == 0 ? widget.detailsGuideKey : null,
                        studentProfile: profile,
                        reasons: reasons,
                        isBookmarked: bookmarkIds.contains(s.id),
                        isApplied: appliedIds.contains(s.id),
                        onToggleBookmark: () => _toggleBookmark(ref, s.id),
                      ),
                    );
                  },
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildDashboardSkeleton() {
    return Column(
      children: List.generate(
        2,
        (index) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: context.colors.cardDecoration,
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    SkeletonBand(width: 80, height: 22, borderRadius: 11),
                    SkeletonBand(width: 70, height: 22, borderRadius: 6),
                  ],
                ),
                SizedBox(height: 12),
                SkeletonBand(width: 220, height: 20, borderRadius: 6),
                SizedBox(height: 8),
                SkeletonBand(width: 140, height: 14, borderRadius: 4),
                SizedBox(height: 14),
                SkeletonBand(height: 40, borderRadius: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _toggleBookmark(WidgetRef ref, String scholarshipId) async {
    await ref.read(bookmarksProvider.notifier).toggle(scholarshipId);
  }

  Widget _buildClosingSoonSection(
    BuildContext context,
    WidgetRef ref,
    DashboardInfo info,
    Set<String> bookmarkIds,
    Set<String> appliedIds,
    StudentProfile? profile,
  ) {
    if (info.closingSoonScholarships.isEmpty) return const SizedBox.shrink();

    return Column(
      key: const ValueKey('closing-soon-section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Calm title; the red deadline chips inside carry the urgency.
        StudentTabReveal(
          order: 2,
          structural: true,
          child: _buildSectionHeader(
            context,
            title: 'Closing soon',
          ),
        ),
        SizedBox(height: _sectionHeaderGap(context)),
        ListView.separated(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: info.closingSoonScholarships.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, i) {
            final s = info.closingSoonScholarships[i];
            final reasons = profile != null
                ? matchReasonsFor(profile, s)
                : const <String>[];
            return StudentTabReveal(
              order: 1 + i,
              child: ScholarshipCard(
                scholarship: s,
                studentProfile: profile,
                reasons: reasons,
                isBookmarked: bookmarkIds.contains(s.id),
                isApplied: appliedIds.contains(s.id),
                onToggleBookmark: () => _toggleBookmark(ref, s.id),
              ),
            );
          },
        ),
      ],
    );
  }

  /// One header treatment for every Home section: a calm charcoal title in a
  /// 44px row, so each title sits the same distance above its first card
  /// whether or not it carries an action.
  Widget _buildSectionHeader(
    BuildContext context, {
    required String title,
    Key? titleKey,
    Widget? action,
  }) {
    final heading = Text(
      title,
      key: titleKey,
      style: AppTypography.style(
        AppTextRole.sectionTitle,
        fontSize: 17,
        height: 1.25,
        color: context.colors.textPrimary,
        letterSpacing: -0.15,
      ),
    );
    if (action == null) {
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Align(alignment: Alignment.centerLeft, child: heading),
      );
    }
    if (MediaQuery.textScalerOf(context).scale(18) > 26) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          heading,
          Align(alignment: Alignment.centerRight, child: action),
        ],
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        children: [
          Expanded(child: heading),
          const SizedBox(width: 12),
          action,
        ],
      ),
    );
  }

  /// The 44px header row already leaves ~12px under the title at normal text
  /// size; enlarged titles fill that row, so they get explicit breathing room.
  double _sectionHeaderGap(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(17) > 24 ? 8 : 0;

  // --- 6. Pro tip inset row ---
  Widget _buildProTipBentoBox() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(kRadiusCard),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: context.colors.surface,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Icon(
                Icons.lightbulb_outline_rounded,
                size: 18,
                color: context.colors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pro tip',
                  style: AppTypography.style(
                    AppTextRole.cardTitle,
                    fontSize: 13,
                    color: context.colors.textPrimary,
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 3),
                // Plain Text (not RichText) so the tip follows system text size.
                Text(
                  'Scholarships that ask for an essay often get fewer '
                  'applicants. A thoughtful essay is worth the extra time.',
                  style: AppTypography.style(
                    AppTextRole.caption,
                    fontSize: 12,
                    color: context.colors.textSecondary,
                    height: 1.45,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    this.itemKey,
    this.countKey,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.count,
    this.rawCount,
    required this.label,
    required this.onTap,
    this.isUrgent = false,
  });

  final Key? itemKey;
  final Key? countKey;
  /// Hugeicons stroke-rounded data (same set as the tab bar, Nov 9).
  final List<List<dynamic>> icon;
  final Color iconBg;
  final Color iconColor;
  final String count;
  final String? rawCount;
  final String label;
  final VoidCallback onTap;
  final bool isUrgent;

  @override
  Widget build(BuildContext context) {
    final unknown = count == '—';
    final numericValue =
        int.tryParse(rawCount ?? count.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

    return PressableScale(
      child: Material(
        key: itemKey,
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(kRadiusCard),
        child: InkWell(
          borderRadius: BorderRadius.circular(kRadiusCard),
          onTap: () {
            HapticFeedback.lightImpact();
            onTap();
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            decoration: context.colors.cardDecoration,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: iconBg,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: HugeIcon(
                          icon: icon,
                          size: 15,
                          strokeWidth: 1.8,
                          color: iconColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        unknown ? '—' : '$numericValue',
                        semanticsLabel: unknown ? 'Loading' : '$numericValue',
                        style: AppTypography.style(
                          AppTextRole.metric,
                          fontSize: 16,
                          letterSpacing: -.2,
                          color: context.colors.textPrimary,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
                if (countKey != null)
                  SizedBox(
                    height: 0,
                    width: 0,
                    child: ExcludeSemantics(
                      child: Text(
                        unknown ? '—' : '$numericValue',
                        key: countKey,
                        style: AppTypography.style(
                          AppTextRole.caption,
                          fontSize: 0,
                          color: Colors.transparent,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 6),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: AppTypography.style(
                    AppTextRole.label,
                    fontSize: 13,
                    letterSpacing: -.1,
                    color: isUrgent ? context.colors.urgentInk : context.colors.textSupporting,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
