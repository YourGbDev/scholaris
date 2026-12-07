import 'package:scholaris/shared/widgets/scholaris_mark.dart';
import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:scholaris/features/home/presentation/widgets/student_tab_entrance.dart';
// lib/features/scholarships/screens/discover_screen.dart
//
// Student Core Flow — Stitch Discover Screen (scholaris_discover_filters/code.html):
// - Sticky top bar with Scholaris logo, notifications, and account settings
// - Search & Active Filter Bar (Search input + "Filters" button with active count badge)
// - Filter Chips Horizontal Carousel (All Matches, Match >90%, Deadline < 14 Days, No Essay, ₱50k - ₱150k+, Need-Based)
// - Compact Matched for you heading; sorting remains in Filters
// - Feed Cards Container (rebuilt ScholarshipCard components with full Stitch anatomy)
// - Deduplicated Browse Section
// - Editorial End-of-Feed Helper Card ("Looking for more niche grants?")

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:scholaris/features/applications/models/application.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/applications/services/application_filters.dart';
import 'package:scholaris/features/bookmarks/providers/bookmarks_provider.dart';
import 'package:scholaris/shared/widgets/student_header_actions.dart';

import 'package:scholaris/features/profile/models/student_profile.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/features/scholarships/presentation/discovery_filter_sheet.dart';
import 'package:scholaris/features/scholarships/providers/dashboard_provider.dart';
import 'package:scholaris/features/scholarships/providers/discovery_provider.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/features/scholarships/services/discovery_filters.dart';
import 'package:scholaris/features/scholarships/services/match_reasons.dart';
import 'package:scholaris/shared/theme/app_motion.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/widgets/mascot_pose_view.dart';
import 'package:scholaris/shared/widgets/responsive_container.dart';
import 'package:scholaris/shared/widgets/scholarship_card.dart';
import 'package:scholaris/shared/widgets/section_header.dart';
import 'package:scholaris/shared/widgets/state_views.dart';

class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({
    super.key,
    this.scrollController,
    this.detailsGuideKey,
    this.cardGuideKey,
    this.endGuideKey,
  });
  final ScrollController? scrollController;
  final GlobalKey? detailsGuideKey;
  final GlobalKey? cardGuideKey;
  final GlobalKey? endGuideKey;

  @override
  ConsumerState<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends ConsumerState<DiscoverScreen> {
  @override
  Widget build(BuildContext context) {
    final filteredMatches = ref.watch(filteredMatchesProvider);
    final filteredBrowse = ref.watch(filteredBrowseProvider);
    final bookmarkIds =
        ref.watch(bookmarksProvider).valueOrNull ?? const <String>{};
    final appliedIds = ApplicationFilters.activeAppliedScholarshipIds(
      ref.watch(applicationsProvider).valueOrNull ?? const <Application>[],
    );
    final state = ref.watch(discoveryFilterProvider);
    // Hoisted out of the per-card builders: read once per build.
    final profile = ref.watch(currentProfileProvider).valueOrNull;

    final matchesList = filteredMatches.valueOrNull ?? const <Scholarship>[];
    // Null while loading (or on error) so the chip never shows a false 0.
    final int? totalOpportunities = filteredMatches.hasValue
        ? matchesList.length
        : null;
    final browseList = filteredBrowse.valueOrNull ?? const <Scholarship>[];
    final hasBrowse = browseList.isNotEmpty;
    final showHelperCard = matchesList.isNotEmpty || hasBrowse;
    final matchesEmpty = filteredMatches.valueOrNull?.isEmpty ?? false;

    return Scaffold(
      backgroundColor: context.colors.canvas,
      body: SafeArea(
        bottom: false,
        child: ResponsiveContainer(
          child: RefreshIndicator(
            color: context.adapt(Color(0xFF0F4D2E)),
            onRefresh: () async {
              ref.invalidate(dashboardProvider);
              ref.invalidate(currentProfileProvider);
              ref.invalidate(matchesProvider);
              ref.invalidate(scholarshipsProvider);
              ref.invalidate(applicationsProvider);
              ref.invalidate(bookmarksProvider);
            },
            // One lazy CustomScrollView: only the scholarship cards near the
            // viewport are built and laid out (no nested shrink-wrapped lists).
            child: CustomScrollView(
              controller: widget.scrollController,
              physics: const AppleBouncingScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    16,
                    20,
                    MediaQuery.of(context).padding.bottom + 64 + 16,
                  ),
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // 1. Sticky Header
                            StudentTabReveal(
                              order: 0,
                              immediate: true,
                              child: _buildHeader(context),
                            ),
                            const SizedBox(height: 16),

                            // 2. Search & Active Filter Bar
                            StudentTabReveal(
                              order: 1,
                              structural: true,
                              child: _buildSearchBar(context, ref),
                            ),
                            const SizedBox(height: 12),

                            // 3. Filter Chips Horizontal Carousel
                            StudentTabReveal(
                              order: 1,
                              structural: true,
                              child: _buildFilterChipsCarousel(
                                context,
                                ref,
                                state,
                                totalOpportunities,
                              ),
                            ),

                            if (state.isActive) ...[
                              const SizedBox(height: 12),
                              StudentTabReveal(
                                order: 1,
                                structural: true,
                                child: _buildActiveFilterChips(
                                  context,
                                  ref,
                                  state,
                                ),
                              ),
                            ],
                            const SizedBox(height: 16),

                            // 5. Opportunity Feed Header
                            StudentTabReveal(
                              order: 2,
                              structural: true,
                              child: _buildFeedHeader(filteredMatches),
                            ),
                            const SizedBox(height: 12),
                          ],
                        ),
                      ),

                      // 6. Feed Cards
                      ..._buildMatchesSlivers(
                        context,
                        ref,
                        filteredMatches,
                        filteredBrowse,
                        bookmarkIds,
                        appliedIds,
                        state,
                        profile,
                      ),

                      // 7. Deduplicated Browse Section (spacing only when present)
                      if (hasBrowse || filteredBrowse.hasError)
                        ..._buildBrowseSlivers(
                          context,
                          ref,
                          filteredBrowse,
                          bookmarkIds,
                          appliedIds,
                          profile,
                          matchesEmpty,
                        ),

                      // 8. End-of-feed helper card (hidden when nothing to show)
                      if (showHelperCard)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 24),
                            child: KeyedSubtree(
                              key: widget.endGuideKey,
                              child: StudentTabReveal(
                                order: 6,
                                child: _buildEditorialHelperCard(context),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --- 1. Sticky Top Bar ---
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
                color: context.colors.brand,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: ExcludeSemantics(
                  child: ScholarisMark(color: context.colors.onBrand, size: 28),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Scholaris',
                style: AppTypography.style(
                  AppTextRole.screenTitle,
                  fontSize: 18,
                  height: 1.25,
                  color: context.colors.textPrimary,
                  letterSpacing: -0.15,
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

  // --- 2. Search & Active Filter Bar ---
  Widget _buildSearchBar(BuildContext context, WidgetRef ref) {
    return Row(
      children: [
        const Expanded(child: _SearchField()),
        const SizedBox(width: 8),
        _FilterButton(onPressed: () => showDiscoveryFilterSheet(context)),
      ],
    );
  }

  // --- 3. Filter Chips Horizontal Carousel ---
  Widget _buildFilterChipsCarousel(
    BuildContext context,
    WidgetRef ref,
    DiscoveryFilterState state,
    int? totalMatches,
  ) {
    final notifier = ref.read(discoveryFilterProvider.notifier);

    return SingleChildScrollView(
      physics: const AppleBouncingScrollPhysics(),
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          // All matches chip (count hidden while loading)
          _StitchCarouselChip(
            label: totalMatches == null
                ? 'All matches'
                : 'All matches ($totalMatches)',
            isActive: !state.isActive,
            onTap: () => notifier.reset(),
          ),
          const SizedBox(width: 8),

          // Deadline < 14 days chip
          _StitchCarouselChip(
            label: 'Deadline < 14 days',
            icon: Icons.schedule_rounded,
            isActive: state.closingSoonOnly,
            onTap: () {
              notifier.setClosingSoonOnly(!state.closingSoonOnly);
            },
          ),
          const SizedBox(width: 8),

          // ₱50k - ₱150k+ Chip
          _StitchCarouselChip(
            label: '₱50k - ₱150k+',
            isActive: state.minAmount == 50000,
            onTap: () {
              notifier.setMinAmount(state.minAmount == 50000 ? null : 50000);
            },
          ),
          const SizedBox(width: 8),

          // Need-based chip
          _StitchCarouselChip(
            label: 'Need-based',
            isActive: state.incomeBracket == 'low',
            onTap: () {
              if (state.incomeBracket == 'low') {
                notifier.setIncomeBracket(null);
              } else {
                notifier.setIncomeBracket('low');
              }
            },
          ),
        ],
      ),
    );
  }

  // --- Active Filter Removable Chips ---
  Widget _buildActiveFilterChips(
    BuildContext context,
    WidgetRef ref,
    DiscoveryFilterState state,
  ) {
    final chips = <Widget>[];

    if (state.query.trim().isNotEmpty) {
      final label = state.query.trim();
      chips.add(
        _ActiveFilterChip(
          key: ValueKey('filter-chip-$label'),
          label: label,
          onRemove: () =>
              ref.read(discoveryFilterProvider.notifier).setQuery(''),
        ),
      );
    }

    if (state.incomeBracket != null) {
      final label = 'Income: ${incomeLabel(state.incomeBracket)}';
      chips.add(
        _ActiveFilterChip(
          key: ValueKey('filter-chip-$label'),
          label: label,
          onRemove: () =>
              ref.read(discoveryFilterProvider.notifier).setIncomeBracket(null),
        ),
      );
    }

    for (final region in state.regions) {
      chips.add(
        _ActiveFilterChip(
          key: ValueKey('filter-chip-$region'),
          label: region,
          onRemove: () =>
              ref.read(discoveryFilterProvider.notifier).toggleRegion(region),
        ),
      );
    }

    if (state.closingSoonOnly) {
      const label = 'Closing soon';
      chips.add(
        _ActiveFilterChip(
          key: const ValueKey('filter-chip-Closing soon'),
          label: label,
          onRemove: () => ref
              .read(discoveryFilterProvider.notifier)
              .setClosingSoonOnly(false),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(spacing: 8, runSpacing: 8, children: chips),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => ref.read(discoveryFilterProvider.notifier).reset(),
            child: Text(
              'Clear all',
              style: AppTypography.style(
                AppTextRole.button,
                fontSize: 12,
                color: context.adapt(Color(0xFF0F4D2E)),
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // --- 5. Opportunity Feed Header ---
  Widget _buildFeedHeader(AsyncValue<List<Scholarship>> matches) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Matched for you',
        style: AppTypography.style(
          AppTextRole.sectionTitle,
          fontSize: 17,
          height: 1.25,
          color: context.colors.textPrimary,
          letterSpacing: -0.15,
        ),
      ),
      const SizedBox(height: 6),
      Text(
        matches.when(
          data: (items) =>
              '${items.length} ${items.length == 1 ? 'opportunity' : 'opportunities'} to explore',
          loading: () => 'Finding opportunities…',
          error: (_, _) => 'Matches unavailable',
        ),
        style: AppTypography.style(
          AppTextRole.body,
          fontSize: 13,
          height: 1.4,
          color: context.colors.textSupporting,
          letterSpacing: 0,
        ),
      ),
    ],
  );

  // --- 6. Feed Cards ---
  List<Widget> _buildMatchesSlivers(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<Scholarship>> matchesAsync,
    AsyncValue<List<Scholarship>> browseAsync,
    Set<String> bookmarkIds,
    Set<String> appliedIds,
    DiscoveryFilterState state,
    StudentProfile? profile,
  ) {
    return matchesAsync.when(
      loading: () => [
        SliverToBoxAdapter(
          child: StudentTabReveal(order: 3, child: _buildDiscoverSkeleton()),
        ),
      ],
      error: (err, _) => [
        SliverToBoxAdapter(
          child: StudentTabReveal(
            order: 3,
            child: ErrorView(
              message: 'Could not load your matches.',
              onRetry: () => ref.invalidate(matchesProvider),
            ),
          ),
        ),
      ],
      data: (matches) {
        final browse = browseAsync.valueOrNull ?? const <Scholarship>[];
        if (matches.isEmpty && browse.isEmpty) {
          return [
            SliverToBoxAdapter(
              child: StudentTabReveal(
                order: 3,
                child: _buildNoResultsEmptyState(context, ref),
              ),
            ),
          ];
        }
        if (matches.isEmpty) {
          return [
            SliverToBoxAdapter(
              child: StudentTabReveal(
                order: 3,
                child: _buildMatchesEmptyNote(context, ref, state),
              ),
            ),
          ];
        }

        return [
          SliverList.separated(
            itemCount: matches.length,
            separatorBuilder: (_, _) => const SizedBox(height: 14),
            itemBuilder: (context, index) {
              final scholarship = matches[index];
              final reasons = profile != null
                  ? matchReasonsFor(profile, scholarship)
                  : const <String>[];
              return StudentTabReveal(
                order: 1 + index,
                child: ScholarshipCard(
                  viewDetailsKey: index == 0 ? widget.detailsGuideKey : null,
                  cardGuideKey: index == 0 ? widget.cardGuideKey : null,
                  scholarship: scholarship,
                  studentProfile: profile,
                  reasons: reasons,
                  isBookmarked: bookmarkIds.contains(scholarship.id),
                  isApplied: appliedIds.contains(scholarship.id),
                  onToggleBookmark: () => _toggleBookmark(ref, scholarship.id),
                  onQuickApply: () {
                    context.push(
                      '/scholarship/${scholarship.id}?apply=1',
                      extra: scholarship,
                    );
                  },
                ),
              );
            },
          ),
        ];
      },
    );
  }

  Widget _buildDiscoverSkeleton() {
    return Column(
      children: List.generate(
        3,
        (index) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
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
                    SkeletonBand(width: 90, height: 22, borderRadius: 6),
                  ],
                ),
                SizedBox(height: 12),
                SkeletonBand(width: 240, height: 20, borderRadius: 6),
                SizedBox(height: 8),
                SkeletonBand(width: 160, height: 14, borderRadius: 4),
                SizedBox(height: 12),
                SkeletonBand(height: 48, borderRadius: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --- 7. Deduplicated Browse Section ---
  List<Widget> _buildBrowseSlivers(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<Scholarship>> browseAsync,
    Set<String> bookmarkIds,
    Set<String> appliedIds,
    StudentProfile? profile,
    bool matchesEmpty,
  ) {
    return browseAsync.when(
      loading: () => const <Widget>[],
      error: (err, _) => [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 24),
            child: StudentTabReveal(
              order: 3,
              child: ErrorView(
                message: 'Could not load the scholarship catalog.',
                onRetry: () => ref.invalidate(scholarshipsProvider),
              ),
            ),
          ),
        ),
      ],
      data: (browse) {
        if (browse.isEmpty) return const <Widget>[];

        return [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StudentTabReveal(
                    order: 2,
                    structural: true,
                    child: SectionHeader(title: 'Browse all scholarships'),
                  ),
                  const SizedBox(height: 4),
                  StudentTabReveal(
                    order: 0,
                    child: Text(
                      'Showing ${browse.length} scholarships',
                      style: AppTypography.style(
                        AppTextRole.caption,
                        fontSize: 13,
                        color: context.adapt(Color(0xFF404942)),
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
          SliverList.separated(
            itemCount: browse.length,
            separatorBuilder: (_, _) => const SizedBox(height: 14),
            itemBuilder: (_, i) => StudentTabReveal(
              order: 1 + i,
              child: ScholarshipCard(
                scholarship: browse[i],
                cardGuideKey: i == 0 && matchesEmpty ? widget.cardGuideKey : null,
                viewDetailsKey:
                    i == 0 && matchesEmpty ? widget.detailsGuideKey : null,
                studentProfile: profile,
                reasons: profile == null
                    ? const []
                    : matchReasonsFor(profile, browse[i]),
                isBookmarked: bookmarkIds.contains(browse[i].id),
                isApplied: appliedIds.contains(browse[i].id),
                onToggleBookmark: () => _toggleBookmark(ref, browse[i].id),
                onQuickApply: () {
                  context.push(
                    '/scholarship/${browse[i].id}?apply=1',
                    extra: browse[i],
                  );
                },
              ),
            ),
          ),
        ];
      },
    );
  }

  // --- 8. Editorial End-of-Feed Helper Card ---
  Widget _buildEditorialHelperCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: context.colors.cardDecoration,
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: context.colors.surfaceSubtle,
              shape: BoxShape.circle,
              border: Border.all(color: context.colors.divider),
            ),
            child: Center(
              child: Icon(
                Icons.filter_list_rounded,
                size: 24,
                color: context.colors.textSecondary,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Adjust your filters to see more',
            textAlign: TextAlign.center,
            style: AppTypography.style(
              AppTextRole.cardTitle,
              fontSize: 17,
              color: context.colors.textPrimary,
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => showDiscoveryFilterSheet(context),
            style: OutlinedButton.styleFrom(
              foregroundColor: context.colors.textPrimary,
              minimumSize: const Size(44, 44),
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              side: BorderSide(color: context.colors.cardBorder),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.manage_search_rounded, size: 18),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Update filters',
                    textAlign: TextAlign.center,
                    style: AppTypography.style(
                      AppTextRole.button,
                      fontSize: 13,
                      color: context.colors.textPrimary,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoResultsEmptyState(BuildContext context, WidgetRef ref) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 20),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        decoration: context.colors.cardDecoration,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MascotPoseView(pose: MascotPose.confused, height: 110),
            const SizedBox(height: 16),
            Text(
              'No scholarships found',
              textAlign: TextAlign.center,
              style: AppTypography.style(
                AppTextRole.sectionTitle,
                fontSize: 17,
                color: context.adapt(Color(0xFF161C27)),
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'No scholarships match your current search and filters. Try adjusting your filters to see more results.',
              textAlign: TextAlign.center,
              style: AppTypography.style(
                AppTextRole.body,
                fontSize: 13.5,
                color: context.adapt(Color(0xFF404942)),
                height: 1.45,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: () =>
                  ref.read(discoveryFilterProvider.notifier).reset(),
              style: ElevatedButton.styleFrom(
                backgroundColor: context.colors.brand,
                foregroundColor: context.adapt(Colors.white),
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                'Clear search & filters',
                style: AppTypography.style(
                  AppTextRole.button,
                  fontSize: 13.5,
                  color: context.adapt(Colors.white),
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMatchesEmptyNote(
    BuildContext context,
    WidgetRef ref,
    DiscoveryFilterState state,
  ) {
    if (state.isActive) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.colors.surfaceSubtle,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.colors.divider),
            ),
            child: Row(
              children: [
                const MascotPoseView(
                  pose: MascotPose.confused,
                  height: 48,
                  width: 48,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    'No scholarships in your matches match the current search and filters.',
                    style: AppTypography.style(
                      AppTextRole.caption,
                      fontSize: 13,
                      color: context.adapt(Color(0xFF404942)),
                      height: 1.35,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: context.colors.cardDecoration,
          child: Column(
            children: [
              const MascotPoseView(pose: MascotPose.consoling, height: 110),
              const SizedBox(height: 14),
              Text(
                'No matches found for your profile yet',
                textAlign: TextAlign.center,
                style: AppTypography.style(
                  AppTextRole.sectionTitle,
                  fontSize: 17,
                  color: context.adapt(Color(0xFF161C27)),
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Complete your profile with your course, university, and GWA to unlock targeted grants and scholarships.',
                textAlign: TextAlign.center,
                style: AppTypography.style(
                  AppTextRole.caption,
                  fontSize: 13,
                  color: context.adapt(Color(0xFF404942)),
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => context.go('/profile'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.colors.brand,
                  foregroundColor: context.adapt(Colors.white),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: Text(
                  'Complete your profile',
                  style: AppTypography.style(
                    AppTextRole.button,
                    fontSize: 13.5,
                    color: context.adapt(Colors.white),
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _toggleBookmark(WidgetRef ref, String id) async {
    await ref.read(bookmarksProvider.notifier).toggle(id);
  }
}

// --- Components ---

class _SearchField extends ConsumerStatefulWidget {
  const _SearchField();

  @override
  ConsumerState<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends ConsumerState<_SearchField> {
  static const Duration _debounce = Duration(milliseconds: 200);

  final TextEditingController _controller = TextEditingController();
  Timer? _debounceTimer;

  @override
  void initState() {
    super.initState();
    _controller.text = ref.read(discoveryFilterProvider).query;
    ref.listenManual<DiscoveryFilterState>(discoveryFilterProvider, (
      prev,
      next,
    ) {
      if (_controller.text != next.query) {
        // External change (reset, chip removal): drop any pending keystroke.
        _debounceTimer?.cancel();
        _controller.text = next.query;
      }
    });
  }

  void _onChanged(String value) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(_debounce, () {
      if (mounted) ref.read(discoveryFilterProvider.notifier).setQuery(value);
    });
    // Rebuild only for the clear-button visibility.
    setState(() {});
  }

  void _clear() {
    _debounceTimer?.cancel();
    _controller.clear();
    ref.read(discoveryFilterProvider.notifier).setQuery('');
    setState(() {});
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasText = _controller.text.isNotEmpty;
    return Container(
      decoration: BoxDecoration(
        color: context.adapt(Colors.white),
        borderRadius: BorderRadius.circular(12),
        border: Border.fromBorderSide(context.colors.hairline),
        boxShadow: kCardElevationCrisp,
      ),
      child: TextField(
        controller: _controller,
        onChanged: _onChanged,
        textInputAction: TextInputAction.search,
        style: AppTypography.style(
          AppTextRole.input,
          fontSize: 15,
          color: context.colors.textPrimary,
          height: 1.4,
          letterSpacing: 0,
        ),
        decoration: InputDecoration(
          hintText: 'Search scholarships',
          hintStyle: AppTypography.style(
            AppTextRole.placeholder,
            fontSize: 15,
            color: context.colors.textSupporting,
            height: 1.4,
            letterSpacing: 0,
          ),
          prefixIcon: Icon(
            Icons.search_rounded,
            color: context.adapt(Color(0xFF404942)),
            size: 22,
          ),
          filled: true,
          fillColor: Colors.transparent,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          suffixIcon: !hasText
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: _clear,
                ),
        ),
      ),
    );
  }
}

class _FilterButton extends ConsumerWidget {
  const _FilterButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(discoveryActiveFilterCountProvider);
    return PressableScale(
      child: Tooltip(
        message: 'Open discovery filters',
        child: Material(
          color: context.adapt(Colors.white),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.fromBorderSide(context.colors.hairline),
                boxShadow: kCardElevationCrisp,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.tune_rounded, color: context.colors.textPrimary, size: 20),
                  const SizedBox(width: 5),
                  Text(
                    'Filter',
                    style: AppTypography.style(
                      AppTextRole.button,
                      fontSize: 15,
                      color: context.colors.textPrimary,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                  if (count > 0) ...[
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: context.adapt(Color(0xFF0F4D2E)), // primary-container
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '$count',
                        style: AppTypography.style(
                          AppTextRole.badge,
                          fontSize: 10,
                          color: context.adapt(Colors.white),
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StitchCarouselChip extends StatelessWidget {
  const _StitchCarouselChip({
    required this.label,
    required this.onTap,
    this.isActive = false,
    this.icon,
  });

  final String label;
  final VoidCallback onTap;
  final bool isActive;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    final Border? border;

    if (isActive) {
      bg = context.adapt(Color(0xFF0F4D2E)); // primary-container
      fg = context.adapt(Colors.white);
      border = null;
    } else {
      bg = context.adapt(Colors.white);
      fg = context.colors.textPrimary;
      border = Border.fromBorderSide(context.colors.hairline);
    }

    return PressableScale(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          // 44px hit area; the visible pill keeps its original size.
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Align(
              widthFactor: 1,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(20),
                  border: border,
                  boxShadow: isActive ? null : kCardElevationCrisp,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 14, color: fg),
                      const SizedBox(width: 4),
                    ],
                    Text(
                      label,
                      style: AppTypography.style(
                        AppTextRole.label,
                        fontSize: 12,
                        color: fg,
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActiveFilterChip extends StatelessWidget {
  const _ActiveFilterChip({
    super.key,
    required this.label,
    required this.onRemove,
  });

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.adapt(Color(0xFFF0F0F0)),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: context.adapt(Color(0xFF0F4D2E)).withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Text(
              label,
              style: AppTypography.style(
                AppTextRole.label,
                fontSize: 12,
                color: context.adapt(Color(0xFF0F4D2E)),
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ),
          Tooltip(
            message: 'Remove filter',
            child: PressableScale(
              child: InkWell(
                onTap: onRemove,
                borderRadius: BorderRadius.circular(20),
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(
                    child: Icon(
                      Icons.close,
                      size: 14,
                      color: context.adapt(Color(0xFF0F4D2E)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
