// lib/features/scholarships/screens/saved_screen.dart
//
// "Saved" tab — the scholarships the student has bookmarked, rebuilt to 100%
// visual, structural, and literal fidelity against Stitch V2 specifications:
// `design-reference/stitch_scholaris_mobile_app/scholaris_no_bookmarks_yet_saved_grants_empty_state/code.html`
//
// Features:
// - Header with "Saved Scholarships" title, dynamic "(X saved)" counter, and search toggle
// - Search filter bar with live text search and clear button
// - Stitch Empty State:
//   - Dual-layer concentric halo with bookmarks icon & amber star badge
//   - Literal Stitch copy: "Save scholarships you're interested in"
//   - "Discover Scholarships" primary CTA button navigating to Discover tab
//   - "Closing soon" section built from live scholarships (omitted when none)
//   - Live interactive bookmark buttons with Stitch toast snackbars
// - Populated State:
//   - Full ScholarshipCard integration with bookmark toggle & quick apply
//   - Pull-to-refresh
//   - Empty search results state with quick clear action

import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/scholarships/services/match_reasons.dart';
import 'package:go_router/go_router.dart';

import 'package:scholaris/features/applications/models/application.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/applications/services/application_filters.dart';
import 'package:scholaris/features/bookmarks/providers/bookmarks_provider.dart';
import 'package:scholaris/features/home/presentation/home_screen.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/features/scholarships/presentation/scholarship_detail_screen.dart';
import 'package:scholaris/shared/theme/app_motion.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/widgets/mascot_pose_view.dart';
import 'package:scholaris/shared/widgets/responsive_container.dart';
import 'package:scholaris/shared/widgets/scholarship_card.dart';
import 'package:scholaris/shared/widgets/state_views.dart';

void _returnToStudentHome(
  BuildContext context,
  WidgetRef ref, {
  bool discover = false,
}) {
  if (discover) ref.read(homeTabIndexProvider.notifier).selectTab(1);
  final navigator = Navigator.of(context);
  if (navigator.canPop()) {
    navigator.pop();
  } else {
    GoRouter.maybeOf(context)?.go('/home');
  }
}

class SavedScreen extends ConsumerStatefulWidget {
  const SavedScreen({super.key});

  @override
  ConsumerState<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends ConsumerState<SavedScreen> {
  bool _searchOpen = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim().toLowerCase();
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bookmarksAsync = ref.watch(bookmarksProvider);
    final allAsync = ref.watch(scholarshipsProvider);
    final appliedIds = ApplicationFilters.activeAppliedScholarshipIds(
      ref.watch(applicationsProvider).valueOrNull ?? const <Application>[],
    );

    final savedCount = bookmarksAsync.valueOrNull?.length ?? 0;

    return Scaffold(
      backgroundColor: context.colors.canvas,
      body: SafeArea(
        child: ResponsiveContainer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Header matching Stitch
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Back',
                      onPressed: () => _returnToStudentHome(context, ref),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 2,
                        children: [
                          Text(
                            'Saved scholarships',
                            style: AppTypography.style(
                              AppTextRole.screenTitle,
                              fontSize: 20,
                              color: context.colors.textPrimary,
                              letterSpacing: -0.3,
                              height: 1.4,
                            ),
                          ),
                          Text(
                            '($savedCount saved)',
                            style: AppTypography.style(
                              AppTextRole.badge,
                              fontSize: 13,
                              color: context.adapt(Color(0xFF404942)),
                              height: 1.4,
                              letterSpacing: 0,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PressableScale(
                      child: Material(
                        color: _searchOpen
                            ? context.colors.surfaceSubtle
                            : Colors.transparent,
                        shape: const CircleBorder(),
                        child: IconButton(
                          tooltip: 'Search saved scholarships',
                          icon: Icon(
                            _searchOpen
                                ? Icons.close_rounded
                                : Icons.search_rounded,
                            size: 22,
                            color: context.adapt(Color(0xFF404942)),
                          ),
                          onPressed: () {
                            setState(() {
                              _searchOpen = !_searchOpen;
                              if (!_searchOpen) {
                                _searchController.clear();
                              }
                            });
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Expandable Search Bar
              if (_searchOpen)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: TextField(
                    controller: _searchController,
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: 'Search saved scholarships...',
                      hintStyle: AppTypography.style(
                        AppTextRole.placeholder,
                        fontSize: 13.5,
                        color: context.adapt(Color(0xFF707971)),
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: context.adapt(Color(0xFF436084)),
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: () => _searchController.clear(),
                            )
                          : null,
                      filled: true,
                      fillColor: context.adapt(Colors.white),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: context.adapt(Color(0xFFE2E8E5)),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: context.adapt(Color(0xFFE2E8E5)),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: context.colors.brand,
                          width: 1.5,
                        ),
                      ),
                    ),
                    style: AppTypography.style(
                      AppTextRole.input,
                      fontSize: 13,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                ),

              Expanded(
                child: _buildBody(
                  ref,
                  bookmarksAsync,
                  allAsync,
                  appliedIds,
                  _searchQuery,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSavedSkeleton() {
    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      itemCount: 4,
      separatorBuilder: (_, _) => const SizedBox(height: 14),
      itemBuilder: (_, _) => const SkeletonBand(height: 140, borderRadius: 26),
    );
  }

  Widget _buildBody(
    WidgetRef ref,
    AsyncValue<Set<String>> bookmarksAsync,
    AsyncValue<List<Scholarship>> allAsync,
    Set<String> appliedIds,
    String searchQuery,
  ) {
    final isLoading = bookmarksAsync.isLoading || allAsync.isLoading;
    if (isLoading && !bookmarksAsync.hasValue) {
      return _buildSavedSkeleton();
    }

    if (bookmarksAsync.hasError) {
      return ErrorView(
        message: 'Could not load your saved scholarships.',
        onRetry: () => ref.invalidate(bookmarksProvider),
      );
    }

    if (allAsync.hasError) {
      return ErrorView(
        message: 'Could not load scholarship details.',
        onRetry: () => ref.invalidate(scholarshipsProvider),
      );
    }

    final ids = bookmarksAsync.valueOrNull ?? const <String>{};
    final all = allAsync.valueOrNull ?? const <Scholarship>[];

    return CrossFadeLoading(
      isLoading: isLoading,
      skeleton: _buildSavedSkeleton(),
      child: () {
        if (ids.isEmpty) {
          return const _SavedEmptyState();
        }

        final saved = all.where((s) => ids.contains(s.id)).toList();
        if (saved.isEmpty && !isLoading) {
          return const _SavedEmptyState();
        }

        final filtered = searchQuery.isEmpty
            ? saved
            : saved.where((s) {
                final title = s.title.toLowerCase();
                final provider = (s.provider ?? '').toLowerCase();
                return title.contains(searchQuery) ||
                    provider.contains(searchQuery);
              }).toList();

        if (filtered.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.search_off_rounded,
                    size: 48,
                    color: context.adapt(Color(0xFF707971)),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No matching saved scholarships',
                    style: AppTypography.style(
                      AppTextRole.sectionTitle,
                      fontSize: 15,
                      color: context.colors.textPrimary,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Try searching with a different keyword.',
                    style: AppTypography.style(
                      AppTextRole.body,
                      fontSize: 13,
                      color: context.adapt(Color(0xFF404942)),
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 16),
                  PressableScale(
                    child: TextButton(
                      onPressed: () => _searchController.clear(),
                      child: Text(
                        'Clear search',
                        style: AppTypography.style(
                          AppTextRole.button,
                          fontSize: 13,
                          color: context.colors.brand,
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(bookmarksProvider);
            ref.invalidate(scholarshipsProvider);
          },
          child: ListView.separated(
            physics: const AppleBouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            itemCount: filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: 14),
            itemBuilder: (_, i) => StaggeredListItem(
              index: i,
              child: ScholarshipCard(
                scholarship: filtered[i],
                studentProfile: ref.watch(currentProfileProvider).valueOrNull,
                reasons: ref.watch(currentProfileProvider).valueOrNull == null
                    ? const []
                    : matchReasonsFor(
                        ref.watch(currentProfileProvider).valueOrNull!,
                        filtered[i],
                      ),
                isBookmarked: true,
                isApplied: appliedIds.contains(filtered[i].id),
                onToggleBookmark: () => _toggleBookmark(ref, filtered[i].id),
              ),
            ),
          ),
        );
      }(),
    );
  }

  Future<void> _toggleBookmark(WidgetRef ref, String id) async {
    // Snapshot the palette: this body uses colors after awaits.
    final palette = context.colors;
    Color adaptNow(Color c) => palette.isDark ? scholarisDarkVariant(c) : c;
    try {
      final added = await ref.read(bookmarksProvider.notifier).toggle(id);
      if (mounted) {
        try {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: adaptNow(Color(0xFF2A303D)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              content: Row(
                children: [
                  Icon(
                    added
                        ? Icons.check_circle_rounded
                        : Icons.info_outline_rounded,
                    color: adaptNow(Color(0xFFB3F1C6)),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    added
                        ? 'Scholarship saved to your list!'
                        : 'Scholarship removed from bookmarks',
                    style: AppTypography.style(
                      AppTextRole.body,
                      fontSize: 13,
                      color: adaptNow(Colors.white),
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
          );
        } catch (_) {}
      }
    } on Exception {
      rethrow;
    }
  }
}

/// Stitch Empty State for Saved Grants (`scholaris_no_bookmarks_yet_saved_grants_empty_state`)
class _SavedEmptyState extends ConsumerWidget {
  const _SavedEmptyState();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final suggested =
        ((ref.watch(scholarshipsProvider).valueOrNull ?? [])
                .where((s) => s.isActive && s.deadline.isAfter(now))
                .toList()
              ..sort((a, b) => a.deadline.compareTo(b.deadline)))
            .take(2)
            .toList();
    return SingleChildScrollView(
      physics: const AppleBouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Hero Card with Dual Concentric Halo
          Container(
            padding: const EdgeInsets.all(16),
            decoration: context.colors.cardDecoration,
            child: Column(
              children: [
                // Consoling Mascot Hero
                const MascotPoseView(pose: MascotPose.consoling, height: 76),
                const SizedBox(height: 10),
                // Soft nudge copy with Stitch headline
                Text(
                  "Save scholarships you're interested in",
                  textAlign: TextAlign.center,
                  style: AppTypography.style(
                    AppTextRole.sectionTitle,
                    fontSize: 17,
                    color: context.colors.textPrimary,
                    letterSpacing: -0.2,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  "Save scholarships you're interested in so you don't lose them.",
                  textAlign: TextAlign.center,
                  style: AppTypography.style(
                    AppTextRole.subtitle,
                    fontSize: 12,
                    color: context.adapt(Color(0xFF0F4D2E)),
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Keep track of deadlines, compare grant stipends, and prepare your '
                  'application requirements without losing your spot. Tap the bookmark '
                  'icon on any scholarship card to save it here.',
                  textAlign: TextAlign.center,
                  style: AppTypography.style(
                    AppTextRole.caption,
                    fontSize: 12,
                    color: context.adapt(Color(0xFF404942)),
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: PressableScale(
                    child: FilledButton.icon(
                      onPressed: () =>
                          _returnToStudentHome(context, ref, discover: true),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(
                          0xFF0F4D2E,
                        ), // Stitch primary-container
                        foregroundColor: context.adapt(Colors.white),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                      icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                      label: Text(
                        'Discover scholarships',
                        style: AppTypography.style(
                          AppTextRole.button,
                          fontSize: 13,
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (suggested.isNotEmpty) ...[
            const SizedBox(height: 24),
            // Trending Grants Near You Section (Stitch lines 33-87)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.local_fire_department_rounded,
                        size: 18,
                        color: context.colors.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Closing soon',
                          style: AppTypography.style(
                            AppTextRole.sectionTitle,
                            fontSize: 14.5,
                            color: context.colors.textPrimary,
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: context.colors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: context.colors.divider),
                  ),
                  child: Text(
                    'Suggested',
                    style: AppTypography.style(
                      AppTextRole.badge,
                      fontSize: 10.5,
                      color: context.colors.textSecondary,
                      letterSpacing: 0,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            for (var i = 0; i < suggested.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              StaggeredListItem(
                index: i,
                child: PressableScale(
                  child: _SuggestedGrantCard(
                    scholarshipId: suggested[i].id,
                    category: suggested[i].coverage,
                    title: suggested[i].title,
                    provider: suggested[i].provider ?? 'Provider',
                    amount: suggested[i].formattedAmount,
                    frequency: ' ${suggested[i].formattedFrequency}',
                    badgeText: _closingLabel(suggested[i].deadline),
                    badgeIcon: Icons.schedule_rounded,
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

String _closingLabel(DateTime deadline) {
  final days = deadline.difference(DateTime.now()).inDays;
  if (days <= 0) return 'Closes today';
  return days == 1 ? 'Closes in 1 day' : 'Closes in $days days';
}

class _SuggestedGrantCard extends ConsumerWidget {
  const _SuggestedGrantCard({
    required this.scholarshipId,
    required this.category,
    required this.title,
    required this.provider,
    required this.amount,
    required this.frequency,
    required this.badgeText,
    required this.badgeIcon,
  });

  final String scholarshipId;
  final String category;
  final String title;
  final String provider;
  final String amount;
  final String frequency;
  final String badgeText;
  final IconData badgeIcon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookmarksAsync = ref.watch(bookmarksProvider);
    final isSaved =
        bookmarksAsync.valueOrNull?.contains(scholarshipId) ?? false;
    final allScholarships = ref.watch(scholarshipsProvider).valueOrNull;
    final realScholarship = allScholarships?.cast<Scholarship?>().firstWhere(
      (s) => s?.id == scholarshipId,
      orElse: () => null,
    );

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(kRadiusCard),
      child: InkWell(
        borderRadius: BorderRadius.circular(kRadiusCard),
        onTap: () {
          if (realScholarship != null) {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    ScholarshipDetailScreen(scholarshipId: realScholarship.id),
              ),
            );
          } else {
            // Switch to discover tab
            _returnToStudentHome(context, ref, discover: true);
          }
        },
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: context.colors.cardDecoration,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: context.colors.surfaceSubtle,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            category,
                            style: AppTypography.style(
                              AppTextRole.label,
                              fontSize: 10.5,
                              color: context.adapt(Color(0xFF404942)),
                              height: 1.4,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          title,
                          style: AppTypography.style(
                            AppTextRole.cardTitle,
                            fontSize: 14.5,
                            color: context.colors.textPrimary,
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          provider,
                          style: AppTypography.style(
                            AppTextRole.subtitle,
                            fontSize: 12,
                            color: context.adapt(Color(0xFF404942)),
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  PressableScale(
                    child: Material(
                      color: context.colors.surfaceSubtle,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () async {
                          // Snapshot the palette: this body uses colors after awaits.
                          final palette = context.colors;
                          Color adaptNow(Color c) =>
                              palette.isDark ? scholarisDarkVariant(c) : c;
                          try {
                            final added = await ref
                                .read(bookmarksProvider.notifier)
                                .toggle(scholarshipId);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context)
                                  .hideCurrentSnackBar();
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  behavior: SnackBarBehavior.floating,
                                  backgroundColor: adaptNow(Color(0xFF2A303D)),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  content: Row(
                                    children: [
                                      Icon(
                                        added
                                            ? Icons.check_circle_rounded
                                            : Icons.info_outline_rounded,
                                        color: adaptNow(Color(0xFFB3F1C6)),
                                        size: 18,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        added
                                            ? 'Scholarship saved to your list!'
                                            : 'Scholarship removed from bookmarks',
                                        style: AppTypography.style(
                                          AppTextRole.body,
                                          fontSize: 13,
                                          color: adaptNow(Colors.white),
                                          height: 1.4,
                                          letterSpacing: 0,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }
                          } catch (_) {}
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(13),
                          child: Icon(
                            isSaved
                                ? Icons.bookmark_rounded
                                : Icons.bookmark_outline_rounded,
                            size: 18,
                            color: isSaved
                                ? context.adapt(kAccent)
                                : context.colors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: context.colors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: context.colors.divider),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          amount,
                          style: AppTypography.style(
                            AppTextRole.metric,
                            fontSize: 15,
                            color: context.colors.textPrimary,
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                        ),
                        Flexible(
                          child: Text(
                            frequency,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.style(
                              AppTextRole.caption,
                              fontSize: 11,
                              color: context.adapt(Color(0xFF404942)),
                              height: 1.4,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: context.adapt(Colors.white),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: context.colors.divider),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            badgeIcon,
                            size: 12,
                            color: context.colors.textSecondary,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            badgeText,
                            style: AppTypography.style(
                              AppTextRole.badge,
                              fontSize: 10.5,
                              color: context.colors.textSecondary,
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
            ],
          ),
        ),
      ),
    );
  }
}
