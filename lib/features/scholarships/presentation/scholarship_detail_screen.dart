// lib/features/scholarships/presentation/scholarship_detail_screen.dart
//
// Full scholarship details and application flow rebuilt to Stitch specifications.
// Receives the scholarship via route extra when possible (from a card),
// otherwise falls back to loading it by id.
// The bookmark toggle in the app bar keeps the Saved tab in sync. When the
// signed-in student's profile makes this scholarship an actual match, an
// "Match details" section restates the matched criteria.
// The Apply action is gated by pure application-readiness evaluation:
// only an eligible student with an active, open scholarship gets an enabled
// Apply button. Confirming the pre-apply review dialog sends the write through
// the existing applications provider. Once applied, the screen renders an
// application receipt.

import 'package:scholaris/shared/widgets/scholaris_mark.dart';
import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:scholaris/features/applications/models/application.dart';
import 'package:scholaris/features/applications/presentation/application_status_chip.dart';
import 'package:scholaris/features/applications/presentation/submit_application_review_dialog.dart';
import 'package:scholaris/features/applications/providers/application_document_provider.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/applications/providers/application_draft_provider.dart';
import 'package:scholaris/features/applications/repositories/application_repository.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/bookmarks/providers/bookmarks_provider.dart';
import 'package:scholaris/features/community/presentation/scholarship_reviews_section.dart';
import 'package:scholaris/features/profile/providers/avatar_provider.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/provider/presentation/widgets/scholarship_qr_dialog.dart';
import 'package:scholaris/features/safety/presentation/student_safety_report.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/features/scholarships/models/scholarship_capacity.dart';
import 'package:scholaris/features/scholarships/presentation/widgets/identity_photo_dialog.dart';
import 'package:scholaris/features/scholarships/providers/scholarship_capacity_provider.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/features/scholarships/services/application_readiness.dart';
import 'package:scholaris/features/scholarships/services/match_reasons.dart';
import 'package:scholaris/features/schools/models/school.dart';
import 'package:scholaris/features/schools/providers/school_provider.dart';
import 'package:scholaris/shared/theme/app_motion.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/utils/constants.dart';
import 'package:scholaris/shared/widgets/responsive_container.dart';
import 'package:scholaris/shared/widgets/state_views.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final scholarshipEligibleSchoolsProvider =
    FutureProvider.family<List<String>?, String>((ref, scholarshipId) async {
      try {
        final res = await Supabase.instance.client
            .from('scholarships')
            .select('eligible_school_ids')
            .eq('id', scholarshipId)
            .maybeSingle();
        if (res == null) return null;
        final list = res['eligible_school_ids'] as List<dynamic>?;
        return list?.map((e) => e.toString()).toList() ?? <String>[];
      } catch (_) {
        return null;
      }
    });

final studentProfileSchoolIdProvider = FutureProvider.family<String?, String>((
  ref,
  userId,
) async {
  try {
    final res = await Supabase.instance.client
        .from('profiles')
        .select('school_id')
        .eq('id', userId)
        .maybeSingle();
    return res?['school_id'] as String?;
  } catch (_) {
    return null;
  }
});

extension ScholarshipCapacityFullExt on ScholarshipCapacity {
  bool get isFull =>
      !isUncapped && totalSlots != null && (remainingSlots ?? 0) <= 0;
}

/// Presentation hooks for guiding the real detail screen without submitting.
class ScholarshipDetailTourHooks {
  const ScholarshipDetailTourHooks({
    required this.scrollController,
    required this.backToTopKey,
    required this.applyKey,
    required this.onBackToTop,
    required this.onApply,
    required this.onExit,
  });
  final ScrollController scrollController;
  final GlobalKey backToTopKey;
  final GlobalKey applyKey;
  final VoidCallback onBackToTop;
  final VoidCallback onApply;
  final VoidCallback onExit;
}

class ScholarshipDetailScreen extends ConsumerStatefulWidget {
  const ScholarshipDetailScreen({
    super.key,
    required this.scholarshipId,
    this.initial,
    this.startApplication = false,
    this.tour,
  });

  final String scholarshipId;
  final Scholarship? initial;
  final bool startApplication;
  final ScholarshipDetailTourHooks? tour;

  @override
  ConsumerState<ScholarshipDetailScreen> createState() =>
      _ScholarshipDetailScreenState();
}

class _ScholarshipDetailScreenState
    extends ConsumerState<ScholarshipDetailScreen> {
  final GlobalKey _checklistKey = GlobalKey();

  void _scrollToChecklist() {
    final context = _checklistKey.currentContext;
    if (context != null) {
      Scrollable.ensureVisible(
        context,
        duration: kDurationSlow,
        curve: kAppleSpringCurve,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bookmarksAsync = ref.watch(bookmarksProvider);
    final bookmarkIds = bookmarksAsync.valueOrNull ?? const <String>{};
    final saved = bookmarkIds.contains(widget.scholarshipId);

    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: AppBar(
        backgroundColor: context.adapt(Colors.white),
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: context.colors.onSurface),
          onPressed:
              widget.tour?.onExit ??
              () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/discover');
                }
              },
        ),
        title: Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: context.colors.brand,
            borderRadius: BorderRadius.circular(8),
          ),
          child: ExcludeSemantics(
            child: ScholarisMark(color: context.colors.onBrand, size: 22),
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'View QR code',
            onPressed: widget.tour != null
                ? null
                : () {
                    final s =
                        widget.initial ??
                        ref
                            .read(scholarshipByIdProvider(widget.scholarshipId))
                            .valueOrNull;
                    if (s != null) {
                      showScholarshipQrDialog(context, s);
                    }
                  },
            icon: Icon(
              Icons.qr_code_rounded,
              size: 22,
              color: context.colors.onSurface,
            ),
          ),
          IconButton(
            tooltip: 'Share scholarship',
            onPressed: widget.tour != null
                ? null
                : () async {
                    await Clipboard.setData(
                      ClipboardData(
                        text:
                            'https://scholaris.app/scholarship/${widget.scholarshipId}',
                      ),
                    );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Link copied')),
                    );
                  },
            icon: Icon(Icons.share_outlined, size: 22, color: context.colors.onSurface),
          ),
          IconButton(
            tooltip: saved ? 'Remove from saved' : 'Save this scholarship',
            onPressed: widget.tour != null
                ? null
                : saved
                ? _unbookmark
                : _bookmark,
            icon: Icon(
              saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
              size: 22,
              color: saved ? context.adapt(kAccent) : context.colors.onSurface,
            ),
          ),
          IgnorePointer(
            ignoring: widget.tour != null,
            child: ExcludeFocus(
              excluding: widget.tour != null,
              child: StudentSafetyReportButton(
                scholarshipId: widget.scholarshipId,
                scholarshipTitle:
                    widget.initial?.title ??
                    ref
                        .watch(scholarshipByIdProvider(widget.scholarshipId))
                        .valueOrNull
                        ?.title ??
                    'Scholarship',
                isIconOnly: true,
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ResponsiveContainer(child: _buildBody(context, saved: saved)),
    );
  }

  Widget _buildBody(BuildContext context, {required bool saved}) {
    final initial = widget.initial;
    if (initial != null) {
      return _DetailContent(
        scholarship: initial,
        saved: saved,
        checklistKey: _checklistKey,
        onScrollToChecklist: _scrollToChecklist,
        startApplication: widget.startApplication && widget.tour == null,
        tour: widget.tour,
      );
    }

    return ref
        .watch(scholarshipByIdProvider(widget.scholarshipId))
        .when(
          loading: () => const LoadingView(),
          error: (_, _) => ErrorView(
            message: 'We could not load this scholarship.',
            onRetry: () =>
                ref.invalidate(scholarshipByIdProvider(widget.scholarshipId)),
          ),
          data: (scholarship) => scholarship == null
              ? const EmptyView(
                  icon: Icons.search_off_rounded,
                  title: 'Scholarship not found',
                  message: 'This scholarship may no longer be active.',
                )
              : _DetailContent(
                  scholarship: scholarship,
                  saved: saved,
                  checklistKey: _checklistKey,
                  onScrollToChecklist: _scrollToChecklist,
                  startApplication:
                      widget.startApplication && widget.tour == null,
                  tour: widget.tour,
                ),
        );
  }

  Future<void> _bookmark() async {
    HapticFeedback.lightImpact();
    final notifier = ref.read(bookmarksProvider.notifier);
    try {
      await notifier.toggle(widget.scholarshipId);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Saved to your list.')));
      }
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save. Please try again.')),
        );
      }
    }
  }

  Future<void> _unbookmark() async {
    HapticFeedback.lightImpact();
    final notifier = ref.read(bookmarksProvider.notifier);
    try {
      await notifier.toggle(widget.scholarshipId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Removed from your list.')),
        );
      }
    } on Exception {
      // Ignore transient failures on removal.
    }
  }
}

class _DetailContent extends ConsumerWidget {
  const _DetailContent({
    required this.scholarship,
    required this.saved,
    required this.checklistKey,
    required this.onScrollToChecklist,
    required this.startApplication,
    this.tour,
  });

  final Scholarship scholarship;
  final bool saved;
  final GlobalKey checklistKey;
  final VoidCallback onScrollToChecklist;
  final bool startApplication;
  final ScholarshipDetailTourHooks? tour;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final expired = isDeadlinePassed(scholarship.deadline, now: now);
    final closing =
        !expired && isClosingSoon(scholarship.deadline.difference(now).inDays);
    final daysLeft = scholarship.deadline.difference(now).inDays;
    final reasons = _matchReasons(ref);

    return ListView(
      controller: tour?.scrollController,
      physics: const AppleBouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 48),
      children: [
        if (startApplication) ...[
          _ApplySection(
            scholarship: scholarship,
            onScrollToChecklist: onScrollToChecklist,
            startApplication: true,
          ),
          const SizedBox(height: 24),
        ],
        // 1. Hero Card
        StaggeredListItem(
          index: 0,
          child: _HeroCard(
            scholarship: scholarship,
            closing: closing,
            expired: expired,
            daysLeft: daysLeft,
          ),
        ),
        const SizedBox(height: 24),

        // Capacity Status Card
        StaggeredListItem(
          index: 1,
          child: _CapacityStatusCard(scholarship: scholarship),
        ),
        const SizedBox(height: 24),

        // School Eligibility Guidance Card (disclosing self-declared status)
        StaggeredListItem(
          index: 2,
          child: _SchoolEligibilityGuidanceCard(scholarship: scholarship),
        ),
        const SizedBox(height: 24),

        // 2. Application Readiness & CTA / Banner
        if (!startApplication)
          StaggeredListItem(
            index: 3,
            child: _ApplySection(
              scholarship: scholarship,
              onScrollToChecklist: onScrollToChecklist,
              tour: tour,
            ),
          ),
        if (!startApplication) const SizedBox(height: 24),

        // 3. Matched criteria
        if (reasons.isNotEmpty) ...[
          StaggeredListItem(
            index: 4,
            child: Container(
              key: checklistKey,
              child: _MatchDetailsCard(reasons: reasons),
            ),
          ),
          const SizedBox(height: 24),
        ],

        // 4. Award Overview & Impact
        StaggeredListItem(
          index: 5,
          child: _AwardOverviewCard(scholarship: scholarship),
        ),
        const SizedBox(height: 24),

        // 5. Eligibility Section
        StaggeredListItem(
          index: 6,
          child: _EligibilityCard(scholarship: scholarship),
        ),
        const SizedBox(height: 24),

        // 6. Application Materials & Requirements
        StaggeredListItem(
          index: 7,
          child: AbsorbPointer(
            absorbing: tour != null,
            child: ExcludeFocus(
              excluding: tour != null,
              child: _ApplicationMaterialsCard(
                key: ValueKey((
                  ref.watch(currentUserIdProvider),
                  scholarship.id,
                )),
                userId: ref.watch(currentUserIdProvider),
                scholarshipId: scholarship.id,
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),

        // 7. Verified Institutional Provider Trust Card
        StaggeredListItem(
          index: 8,
          child: _ProviderTrustCard(scholarship: scholarship),
        ),
        const SizedBox(height: 24),

        // 8. Verified applicant reviews (server-gated averages)
        if (tour == null) ...[
          ScholarshipReviewsSection(scholarshipId: scholarship.id),
          const SizedBox(height: 24),
        ],
        Builder(
          builder: (context) => OutlinedButton.icon(
            key: tour?.backToTopKey,
            onPressed: () async {
              await Scrollable.of(context).position.animateTo(
                0,
                duration: kDurationSlow,
                curve: kAppleSpringCurve,
              );
              tour?.onBackToTop();
            },
            icon: const Icon(Icons.arrow_upward_rounded),
            label: const Text('Back to top'),
          ),
        ),
      ],
    );
  }

  List<String> _matchReasons(WidgetRef ref) {
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final readiness = evaluateApplicationReadiness(
      profile: profile,
      scholarship: scholarship,
      referenceNow: DateTime.now(),
    );
    if (readiness.state != ApplicationReadinessState.eligible) {
      return const [];
    }
    return matchReasonsFor(profile!, scholarship);
  }
}

/// 1. Hero Card: Provider header, verified tick, program code tag, title,
/// grant value in ₱ with allowance details, urgency deadline banner, and Stitch category pills.
class _HeroCard extends ConsumerWidget {
  const _HeroCard({
    required this.scholarship,
    required this.closing,
    required this.expired,
    required this.daysLeft,
  });

  final Scholarship scholarship;
  final bool closing;
  final bool expired;
  final int daysLeft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final providerName = scholarship.provider ?? 'Scholarship provider';

    return Container(
      decoration: context.colors.cardDecoration,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Provider header row
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: context.colors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.account_balance_rounded,
                  color: context.colors.textSecondary,
                  size: 18,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  providerName,
                  style: AppTypography.style(
                    AppTextRole.label,
                    fontSize: 13,
                    color: context.colors.textSecondary,
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Scholarship Title
          Text(
            scholarship.title,
            style: AppTypography.style(
              AppTextRole.screenTitle,
              fontSize: 20,
              color: context.colors.onSurface,
              letterSpacing: -0.3,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 6),

          // Grant value in ₱ with allowance details
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            children: [
              Text(
                _grantValue(scholarship),
                style: AppTypography.style(
                  AppTextRole.metric,
                  fontSize: 20,
                  color: context.colors.onSurface,
                  height: 1.25,
                  letterSpacing: -0.3,
                ),
              ),
              Text(
                _grantSubtext(scholarship),
                style: AppTypography.style(
                  AppTextRole.subtitle,
                  fontSize: 13,
                  color: context.colors.onSurface,
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Deadline Urgency Banner
          _buildDeadlineBanner(context, ref),
          const SizedBox(height: 8),

          // Category Pills
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              const _HeroPill(label: 'Merit-based'),
              const _HeroPill(label: 'Undergraduate'),
              _HeroPill(
                label:
                    (scholarship.requiredCourses == null ||
                        scholarship.requiredCourses!.isEmpty)
                    ? 'All majors'
                    : 'Priority S&T track',
              ),
              _HeroPill(
                label: scholarship.forPwd == true
                    ? 'PWD priority'
                    : 'Filipino citizen',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDeadlineBanner(BuildContext context, WidgetRef ref) {
    if (expired) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: context.adapt(Color(0xFFFFDAD6)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(
              Icons.event_busy_rounded,
              size: 16,
              color: context.adapt(Color(0xFF93000A)),
            ),
            const SizedBox(width: 8),
            Text(
              'Deadline passed',
              style: AppTypography.style(
                AppTextRole.badge,
                fontSize: 12,
                color: context.adapt(Color(0xFF93000A)),
                height: 1.25,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      );
    }

    final capacityAsync = ref.watch(
      scholarshipCapacityProvider(scholarship.id),
    );
    final capacity = capacityAsync.valueOrNull;

    if (capacity != null && capacity.isFull) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: context.adapt(Color(0xFFFFDAD6)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(
              Icons.group_off_rounded,
              size: 16,
              color: context.adapt(Color(0xFF93000A)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Capacity reached: all ${capacity.totalSlots} slots taken',
                style: AppTypography.style(
                  AppTextRole.badge,
                  fontSize: 12,
                  color: context.adapt(Color(0xFF93000A)),
                  height: 1.25,
                  letterSpacing: 0,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (closing) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: context.adapt(Color(0xFFFFDAD6)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(
              Icons.timer_outlined,
              size: 16,
              color: context.adapt(Color(0xFF93000A)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                deadlineLabel(scholarship.deadline),
                style: AppTypography.style(
                  AppTextRole.badge,
                  fontSize: 12,
                  color: context.adapt(Color(0xFF93000A)),
                  height: 1.25,
                  letterSpacing: 0,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final String slotInfo;
    if (capacity != null) {
      if (capacity.isUncapped) {
        slotInfo = ' · No slot limit · ${capacity.occupiedSlots} approved';
      } else {
        slotInfo =
            ' · ${capacity.remainingSlots} of ${capacity.totalSlots} slots left';
      }
    } else if (scholarship.slots != null) {
      slotInfo =
          ' · ${scholarship.slots.toString().replaceAllMapped(RegExp(r"(\d{1,3})(?=(\d{3})+(?!\d))"), (Match m) => "${m[1]},")} slots available';
    } else {
      slotInfo = '';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: context.adapt(kSurfaceContainer),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.event_rounded, size: 16, color: context.adapt(kSecondary)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${deadlineLabel(scholarship.deadline)}$slotInfo',
              style: AppTypography.style(
                AppTextRole.badge,
                fontSize: 12,
                color: context.adapt(kSecondary),
                height: 1.25,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

}

class _HeroPill extends StatelessWidget {
  const _HeroPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: context.colors.tagBackground,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: AppTypography.style(
          AppTextRole.label,
          fontSize: 11,
          color: context.colors.tagForeground,
          height: 1.25,
          letterSpacing: 0,
        ),
      ),
    );
  }
}

/// Slot Capacity Status Card: Displays authoritative seat accounting from scholarship_capacities.
class _CapacityStatusCard extends ConsumerWidget {
  const _CapacityStatusCard({required this.scholarship});

  final Scholarship scholarship;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final capacityAsync = ref.watch(
      scholarshipCapacityProvider(scholarship.id),
    );

    return capacityAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (capacity) {
        if (capacity == null) return const SizedBox.shrink();

        final isUncapped = capacity.isUncapped;
        final isFull = capacity.isFull;
        final occupied = capacity.occupiedSlots;
        final total = capacity.totalSlots;
        final remaining = capacity.remainingSlots;

        final rem = remaining ?? 0;
        final tot = total ?? 0;

        return Container(
          decoration: context.colors.cardDecoration.copyWith(
            border: isFull
                ? Border.all(color: context.adapt(Color(0xFFFFCDD2)))
                : Border.fromBorderSide(context.colors.hairline),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    isFull
                        ? Icons.group_off_rounded
                        : Icons.people_outline_rounded,
                    size: 18,
                    color: isFull ? context.adapt(Color(0xFFC62828)) : context.colors.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Available slots',
                      style: AppTypography.style(
                        AppTextRole.sectionTitle,
                        fontSize: 13,
                        color: isFull ? context.adapt(Color(0xFFC62828)) : context.colors.onSurface,
                        height: 1.25,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isFull
                          ? context.adapt(Color(0xFFFFEBEE))
                          : context.colors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      isFull
                          ? 'No slots left'
                          : isUncapped
                          ? 'No slot limit'
                          : '$rem slots open',
                      style: AppTypography.style(
                        AppTextRole.badge,
                        fontSize: 11,
                        color: isFull
                            ? context.adapt(Color(0xFFC62828))
                            : context.colors.textSecondary,
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (isUncapped)
                Text(
                  'No slot limit · $occupied approved',
                  style: AppTypography.style(
                    AppTextRole.caption,
                    fontSize: 12,
                    color: context.colors.textSecondary,
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                )
              else ...[
                Text(
                  '$tot total · $occupied taken · $rem left',
                  style: AppTypography.style(
                    AppTextRole.caption,
                    fontSize: 12,
                    color: context.colors.textSecondary,
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: tot > 0 ? (occupied / tot).clamp(0.0, 1.0) : 0.0,
                    minHeight: 6,
                    backgroundColor: context.adapt(Color(0xFFEEEEEE)),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      isFull ? context.adapt(Color(0xFFC62828)) : context.colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// School Eligibility Guidance Card: Discloses self-declared enrollment verification status
/// and partner institution restrictions.
class _SchoolEligibilityGuidanceCard extends ConsumerWidget {
  const _SchoolEligibilityGuidanceCard({required this.scholarship});

  final Scholarship scholarship;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final eligibleSchoolIdsAsync = ref.watch(
      scholarshipEligibleSchoolsProvider(scholarship.id),
    );
    final currentProfile = ref.watch(currentProfileProvider).valueOrNull;
    final userId = ref.watch(currentUserIdProvider);
    final userSchoolIdAsync = userId != null
        ? ref.watch(studentProfileSchoolIdProvider(userId))
        : const AsyncValue.data(null);
    final schoolsAsync = ref.watch(schoolsProvider);

    return Container(
      decoration: context.colors.cardDecoration,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: context.colors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.account_balance_outlined,
                  size: 18,
                  color: context.colors.textSecondary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Your school',
                  style: AppTypography.style(
                    AppTextRole.sectionTitle,
                    fontSize: 15,
                    color: context.colors.onSurface,
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Eligibility status badge
          eligibleSchoolIdsAsync.when(
            loading: () => const SizedBox(
              height: 24,
              child: Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
            error: (_, _) => const SizedBox.shrink(),
            data: (eligibleIds) {
              if (eligibleIds == null || eligibleIds.isEmpty) {
                // Open to all schools
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: context.colors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: context.colors.divider),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.check_circle_outline_rounded,
                        size: 16,
                        color: context.colors.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Open to students at any accredited Philippine school',
                          style: AppTypography.style(
                            AppTextRole.caption,
                            fontSize: 12,
                            color: context.colors.onSurface,
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }

              // Restricted to specific schools
              final studentSchoolId = userSchoolIdAsync.valueOrNull;
              final studentSchoolText = currentProfile?.school?.trim();
              final allSchools = schoolsAsync.valueOrNull ?? const <School>[];

              // Legacy or unlinked profile: fail closed and prompt to update profile
              if (studentSchoolId == null) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: context.adapt(Color(0xFFFFF8E1)),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: context.adapt(Color(0xFFFFE082))),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 16,
                        color: context.adapt(Color(0xFFE65100)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Add your school to your profile so we can check partner eligibility.',
                          style: AppTypography.style(
                            AppTextRole.body,
                            fontSize: 12,
                            color: context.adapt(Color(0xFFBF360C)),
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }

              final isMatch = eligibleIds.contains(studentSchoolId);
              final matchedSchoolName = allSchools
                  .firstWhere(
                    (s) => s.id == studentSchoolId,
                    orElse: () => School(
                      id: studentSchoolId,
                      name: studentSchoolText ?? 'Your school',
                      normalizedName: '',
                    ),
                  )
                  .name;

              if (isMatch) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: context.colors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: context.colors.divider),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.verified_outlined,
                        size: 16,
                        color: context.colors.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Your school, $matchedSchoolName, is eligible.',
                          style: AppTypography.style(
                            AppTextRole.body,
                            fontSize: 12,
                            color: context.colors.onSurface,
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }

              // Ineligible based on profile
              final eligibleNames = allSchools
                  .where((s) => eligibleIds.contains(s.id))
                  .map((s) => s.name)
                  .take(3)
                  .join(', ');
              final moreCount = eligibleIds.length - 3;
              final partnerSummary = moreCount > 0
                  ? '$eligibleNames +$moreCount more'
                  : eligibleNames;

              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: context.colors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: context.colors.divider),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: context.colors.textSecondary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'This scholarship is limited to partner schools, and yours is not on the list.',
                            style: AppTypography.style(
                              AppTextRole.body,
                              fontSize: 12,
                              color: context.colors.onSurface,
                              height: 1.4,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (partnerSummary.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Partner schools: $partnerSummary',
                        style: AppTypography.style(
                          AppTextRole.caption,
                          fontSize: 11,
                          color: context.colors.onSurface,
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 12),

          // Truth Disclosure
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: context.adapt(Color(0xFFF9FAFB)),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: context.adapt(Colors.black12)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 15,
                  color: context.adapt(Colors.black54),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Academic enrollment is self-declared on your student profile and verified by scholarship administrators through your uploaded Certificate of Registration (COR) or Student ID.',
                    style: AppTypography.style(
                      AppTextRole.caption,
                      fontSize: 11,
                      height: 1.4,
                      color: context.colors.textSecondary,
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
}

/// Matched criteria describe the profile without predicting selection.
class _MatchDetailsCard extends StatelessWidget {
  const _MatchDetailsCard({required this.reasons});
  final List<String> reasons;
  @override
  Widget build(BuildContext context) => Container(
    decoration: context.colors.cardDecoration,
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Match details',
          style: AppTypography.style(
            AppTextRole.sectionTitle,
            fontSize: 15,
            color: context.colors.onSurface,
            height: 1.4,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 8),
        for (var index = 0; index < reasons.length; index++) ...[
          if (index > 0) Divider(height: 1, color: context.colors.divider),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.check_rounded,
                  size: 18,
                  color: context.colors.textSecondary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    reasons[index],
                    style: AppTypography.style(
                      AppTextRole.body,
                      fontSize: 13,
                      color: context.colors.onSurface,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 4),
        Text(
          'Matched criteria do not guarantee acceptance.',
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
  );
}

/// Scholarship information supplied by the provider.
class _AwardOverviewCard extends StatelessWidget {
  const _AwardOverviewCard({required this.scholarship});
  final Scholarship scholarship;
  @override
  Widget build(BuildContext context) {
    final description = scholarship.description?.trim();
    return Container(
      decoration: context.colors.cardDecoration,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'About this scholarship',
            style: AppTypography.style(
              AppTextRole.sectionTitle,
              fontSize: 15,
              color: context.colors.onSurface,
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            description == null || description.isEmpty
                ? 'No description provided.'
                : description,
            style: AppTypography.style(
              AppTextRole.body,
              fontSize: 13,
              height: 1.5,
              color: context.colors.textSecondary,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
    );
  }
}

/// 5. Eligibility Card: Criteria Chips.
class _EligibilityCard extends ConsumerWidget {
  const _EligibilityCard({required this.scholarship});

  final Scholarship scholarship;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final eligibleSchoolIdsAsync = ref.watch(
      scholarshipEligibleSchoolsProvider(scholarship.id),
    );

    return Container(
      decoration: context.colors.cardDecoration,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Eligibility',
            style: AppTypography.style(
              AppTextRole.sectionTitle,
              fontSize: 15,
              color: context.colors.onSurface,
              height: 1.25,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _EligibilityChip(
                icon: Icons.workspace_premium_outlined,
                label: 'Min GPA ${scholarship.minGpa.toStringAsFixed(2)}',
              ),
              _EligibilityChip(
                icon: Icons.school_outlined,
                label: _yearLevelsLabel(scholarship.requiredYearLevels),
              ),
              _EligibilityChip(
                icon: Icons.menu_book_outlined,
                label:
                    (scholarship.requiredCourses == null ||
                        scholarship.requiredCourses!.isEmpty)
                    ? 'All courses'
                    : 'Selected courses',
              ),
              _EligibilityChip(
                icon: Icons.location_on_outlined,
                label: scholarship.locationRestriction == null
                    ? 'All regions'
                    : '${scholarship.locationRestriction}',
              ),
              _EligibilityChip(
                icon: Icons.account_balance_wallet_outlined,
                label: _incomeBracketLabel(scholarship.maxMonthlyIncome),
              ),
              if (scholarship.forPwd == true)
                const _EligibilityChip(
                  icon: Icons.accessible_rounded,
                  label: 'PWD priority',
                ),
              eligibleSchoolIdsAsync.maybeWhen(
                data: (ids) {
                  if (ids != null && ids.isNotEmpty) {
                    return _EligibilityChip(
                      icon: Icons.account_balance_outlined,
                      label:
                          'Limited to ${ids.length} partner school${ids.length == 1 ? '' : 's'}',
                    );
                  }
                  return const _EligibilityChip(
                    icon: Icons.account_balance_outlined,
                    label: 'Open to all schools',
                  );
                },
                orElse: () => const SizedBox.shrink(),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 6. Application Materials & Requirements Card: Checklist of documents matching Stitch code.html.
class _ApplicationMaterialsCard extends ConsumerStatefulWidget {
  const _ApplicationMaterialsCard({
    super.key,
    required this.userId,
    required this.scholarshipId,
  });
  final String? userId;

  final String scholarshipId;

  @override
  ConsumerState<_ApplicationMaterialsCard> createState() =>
      _ApplicationMaterialsCardState();
}

class _ApplicationMaterialsCardState
    extends ConsumerState<_ApplicationMaterialsCard> {
  ApplicationDraftKey get _draftKey =>
      (userId: widget.userId, scholarshipId: widget.scholarshipId);
  bool _isEditingEssay = false;
  late final TextEditingController _essayController;
  final TextEditingController _recEmailController = TextEditingController();
  bool _isAddingRec = false;

  @override
  void initState() {
    super.initState();
    final draft = ref.read(applicationDraftProvider(_draftKey));
    _essayController = TextEditingController(text: draft.essay);
  }

  @override
  void dispose() {
    _essayController.dispose();
    _recEmailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final school = profile?.school;
    final hasTranscript =
        profile != null && school != null && school.isNotEmpty;

    final draft = ref.watch(applicationDraftProvider(_draftKey));
    final recommenders = draft.recommenders;

    final essayText = _essayController.text.trim();
    final wordCount = essayText.isEmpty
        ? 0
        : essayText.split(RegExp(r'\s+')).length;
    final hasEssay = wordCount > 0;
    final hasRec = recommenders.isNotEmpty;

    final readyCount =
        (hasEssay ? 1 : 0) + (hasTranscript ? 1 : 0) + (hasRec ? 1 : 0);

    return Container(
      decoration: context.colors.cardDecoration,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'Requirements',
                  style: AppTypography.style(
                    AppTextRole.sectionTitle,
                    fontSize: 15,
                    color: context.colors.onSurface,
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: context.colors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '$readyCount of 3 ready',
                    style: AppTypography.style(
                      AppTextRole.badge,
                      fontSize: 12,
                      color: context.colors.textSecondary,
                      height: 1.25,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 1. Personal Narrative Statement
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.adapt(Colors.white),
              border: Border(bottom: BorderSide(color: context.colors.divider)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Icon(
                            Icons.description_outlined,
                            size: 18,
                            color: context.adapt(kSecondary),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '1. Personal statement',
                              style: AppTypography.style(
                                AppTextRole.cardTitle,
                                fontSize: 13,
                                color: context.colors.onSurface,
                                height: 1.25,
                                letterSpacing: 0,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: context.adapt(Colors.white),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        hasEssay ? 'Draft ready' : 'Not added',
                        style: AppTypography.style(
                          AppTextRole.badge,
                          fontSize: 12,
                          color: hasEssay
                              ? context.adapt(Color(0xFF145131))
                              : context.colors.textSecondary,
                          height: 1.25,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.only(left: 26),
                  child: Text(
                    'Prompt: Solving a community challenge in the Philippines with STEM innovation (750 words max).',
                    style: AppTypography.style(
                      AppTextRole.caption,
                      fontSize: 11,
                      color: context.colors.onSurface,
                      height: 1.35,
                      letterSpacing: 0,
                    ),
                  ),
                ),
                ExpandableSection(
                  isExpanded: _isEditingEssay,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 10),
                      TextField(
                        controller: _essayController,
                        maxLines: 4,
                        style: AppTypography.style(
                          AppTextRole.input,
                          fontSize: 12,
                          color: context.colors.onSurface,
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Write your personal statement here',
                          hintStyle: AppTypography.style(
                            AppTextRole.placeholder,
                            fontSize: 12,
                            color: context.adapt(Color(0xFF707971)),
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                          fillColor: context.adapt(Colors.white),
                          filled: true,
                          contentPadding: const EdgeInsets.all(10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(
                              color: context.adapt(Color(0xFFE2E8E5)),
                            ),
                          ),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '$wordCount / 750 words',
                            style: AppTypography.style(
                              AppTextRole.label,
                              fontSize: 11,
                              color: wordCount > 750 ? context.colors.error : context.colors.textSecondary,
                              height: 1.25,
                              letterSpacing: 0,
                            ),
                          ),
                          PressableScale(
                            child: FilledButton.tonal(
                              style: FilledButton.styleFrom(
                                backgroundColor: context.colors.brand,
                                foregroundColor: context.adapt(Colors.white),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                minimumSize: const Size(60, 44),
                              ),
                              onPressed: () {
                                ref
                                    .read(
                                      applicationDraftProvider(_draftKey)
                                          .notifier,
                                    )
                                    .setEssay(_essayController.text);
                                setState(() => _isEditingEssay = false);
                              },
                              child: Text(
                                'Save statement',
                                style: AppTypography.style(
                                  AppTextRole.button,
                                  fontSize: 11,
                                  height: 1.25,
                                  letterSpacing: 0,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                ExpandableSection(
                  isExpanded: !_isEditingEssay,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 26, top: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            hasEssay ? '$wordCount words' : 'Not added',
                            style: AppTypography.style(
                              AppTextRole.badge,
                              fontSize: 11,
                              color: hasEssay
                                  ? context.colors.textSecondary
                                  : context.adapt(Color(0xFF707971)),
                              height: 1.25,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: PressableScale(
                            child: InkWell(
                              onTap: () =>
                                  setState(() => _isEditingEssay = true),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(minHeight: 44),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        hasEssay
                                            ? 'Edit statement'
                                            : 'Write statement',
                                        style: AppTypography.style(
                                          AppTextRole.button,
                                          fontSize: 12,
                                          color: context.adapt(kSecondary),
                                          height: 1.25,
                                          letterSpacing: 0,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 2),
                                    Icon(
                                      Icons.edit_note_rounded,
                                      size: 16,
                                      color: context.adapt(kSecondary),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // 2. Official Transcript of Records (TCG)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.adapt(Colors.white),
              border: Border(bottom: BorderSide(color: context.colors.divider)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.school_outlined,
                  size: 18,
                  color: context.colors.textSecondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '2. Transcript of records',
                        style: AppTypography.style(
                          AppTextRole.cardTitle,
                          fontSize: 13,
                          color: context.colors.onSurface,
                          height: 1.25,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hasTranscript
                            ? 'GPA ${profile.gpa.toStringAsFixed(2)} · ${profile.school ?? ""}'
                            : 'No transcript details in your profile',
                        style: AppTypography.style(
                          AppTextRole.caption,
                          fontSize: 11,
                          color: hasTranscript
                              ? context.colors.textSecondary
                              : context.adapt(Color(0xFF707971)),
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: context.adapt(Colors.white),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    hasTranscript ? 'Profile added' : 'Not added',
                    style: AppTypography.style(
                      AppTextRole.badge,
                      fontSize: 12,
                      color: hasTranscript
                          ? context.adapt(Color(0xFF145131))
                          : context.colors.textSecondary,
                      height: 1.25,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // 3. Faculty Recommendation
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.adapt(Colors.white),
              border: Border(bottom: BorderSide(color: context.colors.divider)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Icon(
                            Icons.mail_outline_rounded,
                            size: 18,
                            color: context.colors.textSecondary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '3. Faculty recommendation',
                              style: AppTypography.style(
                                AppTextRole.cardTitle,
                                fontSize: 13,
                                color: context.colors.onSurface,
                                height: 1.25,
                                letterSpacing: 0,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: context.adapt(Colors.white),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        hasRec ? '${recommenders.length} added' : 'Not added',
                        style: AppTypography.style(
                          AppTextRole.badge,
                          fontSize: 12,
                          color: hasRec
                              ? context.adapt(Color(0xFF145131))
                              : context.colors.textSecondary,
                          height: 1.25,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.only(left: 26),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final rec in recommenders)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              Icon(
                                Icons.check_circle_outline_rounded,
                                size: 14,
                                color: context.colors.textSecondary,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  rec,
                                  style: AppTypography.style(
                                    AppTextRole.bodyEmphasis,
                                    fontSize: 11,
                                    color: context.colors.onSurface,
                                    height: 1.4,
                                    letterSpacing: 0,
                                  ),
                                ),
                              ),
                              IconButton(
                                constraints: const BoxConstraints(
                                  minWidth: 44,
                                  minHeight: 44,
                                ),
                                padding: EdgeInsets.zero,
                                icon: Icon(
                                  Icons.close_rounded,
                                  size: 14,
                                  color: context.adapt(Color(0xFF707971)),
                                ),
                                onPressed: () {
                                  ref
                                      .read(
                                        applicationDraftProvider(_draftKey)
                                            .notifier,
                                      )
                                      .removeRecommender(rec);
                                },
                              ),
                            ],
                          ),
                        ),
                      ExpandableSection(
                        isExpanded: _isAddingRec,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: SizedBox(
                                  height: 44,
                                  child: TextField(
                                    controller: _recEmailController,
                                    style: AppTypography.style(
                                      AppTextRole.input,
                                      fontSize: 12,
                                      height: 1.4,
                                      letterSpacing: 0,
                                    ),
                                    decoration: InputDecoration(
                                      hintText: 'Faculty email, such as prof@univ.edu',
                                      hintStyle: AppTypography.style(
                                        AppTextRole.placeholder,
                                        fontSize: 11,
                                        height: 1.4,
                                        letterSpacing: 0,
                                      ),
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                      filled: true,
                                      fillColor: context.adapt(Colors.white),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              PressableScale(
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: context.colors.brand,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    minimumSize: const Size(50, 44),
                                  ),
                                  onPressed: () {
                                    final email = _recEmailController.text
                                        .trim();
                                    if (email.isNotEmpty) {
                                      ref
                                          .read(
                                            applicationDraftProvider(_draftKey)
                                                .notifier,
                                          )
                                          .addRecommender(email);
                                      setState(() {
                                        _recEmailController.clear();
                                        _isAddingRec = false;
                                      });
                                    }
                                  },
                                  child: Text(
                                    'Add',
                                    style: AppTypography.style(
                                      AppTextRole.button,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      ExpandableSection(
                        isExpanded: !_isAddingRec,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: PressableScale(
                            child: InkWell(
                              onTap: () => setState(() => _isAddingRec = true),
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                constraints: const BoxConstraints(
                                  minHeight: 44,
                                ),
                                alignment: Alignment.centerLeft,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.add_circle_outline_rounded,
                                      size: 14,
                                      color: context.adapt(kSecondary),
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        'Add recommender email',
                                        style: AppTypography.style(
                                          AppTextRole.button,
                                          fontSize: 11.5,
                                          color: context.adapt(kSecondary),
                                          height: 1.25,
                                          letterSpacing: 0,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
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
        ],
      ),
    );
  }
}

/// Provider information supplied with the scholarship.
class _ProviderTrustCard extends StatelessWidget {
  const _ProviderTrustCard({required this.scholarship});

  final Scholarship scholarship;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: context.colors.cardDecoration,
      child: Row(
        children: [
          Icon(Icons.account_balance_outlined, color: context.adapt(kSecondary)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Scholarship provider',
                  style: AppTypography.style(
                    AppTextRole.cardTitle,
                    fontSize: 15,
                    color: context.adapt(kSecondary),
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  scholarship.provider ?? 'Scholarship provider',
                  style: AppTypography.style(
                    AppTextRole.body,
                    fontSize: 12,
                    color: context.adapt(kOnSurfaceVariant),
                    height: 1.4,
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

/// Apply Section: Dual-action button bar [Eligibility Breakdown] + [Start Application ->],
/// pre-apply review confirmation dialog, draft resume banner, and submission receipt when applied.
class _ApplySection extends ConsumerStatefulWidget {
  const _ApplySection({
    required this.scholarship,
    required this.onScrollToChecklist,
    this.startApplication = false,
    this.tour,
  });

  final Scholarship scholarship;
  final VoidCallback onScrollToChecklist;
  final bool startApplication;
  final ScholarshipDetailTourHooks? tour;

  @override
  ConsumerState<_ApplySection> createState() => _ApplySectionState();
}

class _ApplySectionState extends ConsumerState<_ApplySection> {
  bool _isApplying = false;
  bool _openingApplication = false;
  bool _autoStartConsumed = false;

  /// Pre-apply confirmation dialog (Stitch scholaris_submit_application_review).
  Future<bool> _confirmApply() async {
    final confirmed = await SubmitApplicationReviewDialog.show(
      context,
      scholarship: widget.scholarship,
      onSaveDraft: _onSaveDraft,
    );
    return confirmed == true;
  }

  Future<void> _onSaveDraft() async {
    // Snapshot the palette: this body uses colors after awaits.
    final palette = context.colors;
    Color adaptNow(Color c) =>
        palette.isDark ? scholarisDarkVariant(c) : c;
    try {
      await ref
          .read(applicationsProvider.notifier)
          .saveDraft(widget.scholarship.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Icon(
                  Icons.bookmark_added_rounded,
                  color: adaptNow(Colors.white),
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Application saved as draft.',
                    style: AppTypography.style(
                      AppTextRole.body,
                      fontSize: 13,
                      color: adaptNow(Colors.white),
                      height: 1.25,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ],
            ),
            backgroundColor: adaptNow(Color(0xFF1B3A5C)),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  color: adaptNow(Colors.white),
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Could not save draft. Please try again.',
                    style: AppTypography.style(
                      AppTextRole.body,
                      fontSize: 13,
                      color: adaptNow(Colors.white),
                      height: 1.25,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ],
            ),
            backgroundColor: adaptNow(Color(0xFFBA1A1A)),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    }
  }

  Future<void> _apply() async {
    if (_isApplying || _openingApplication) return;
    _openingApplication = true;
    try {
      await _runApply();
    } finally {
      _openingApplication = false;
    }
  }

  Future<void> _runApply() async {
    // Snapshot the palette: this body uses colors after awaits.
    final palette = context.colors;
    Color adaptNow(Color c) =>
        palette.isDark ? scholarisDarkVariant(c) : c;
    final userId = ref.read(currentUserIdProvider);
    if (userId != null) {
      final avatarState = ref.read(avatarProvider(userId));
      if (!avatarState.isRealPhoto) {
        final photoUploaded = await IdentityPhotoRequiredDialog.show(
          context,
          userId: userId,
          scholarshipTitle: widget.scholarship.title,
        );
        if (!photoUploaded) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'A profile photo is required to submit your application.',
                ),
                backgroundColor: adaptNow(Color(0xFFBA1A1A)),
              ),
            );
          }
          return;
        }
        if (!mounted) return;
        final updatedAvatarState = ref.read(avatarProvider(userId));
        if (updatedAvatarState.isRealPhoto) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Profile photo added. Proceeding with application...',
              ),
              backgroundColor: adaptNow(Color(0xFF145131)),
              duration: Duration(seconds: 2),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Deliberation notice: Committee will require an official identity photo before final award.',
              ),
              backgroundColor: adaptNow(Color(0xFF5D4200)),
              duration: Duration(seconds: 3),
            ),
          );
        }
      }
    }

    final confirmed = await _confirmApply();
    if (!confirmed || !mounted) return;
    await _submit();
  }

  Future<void> _applySignedOut() async {
    if (_isApplying) return;
    await _submit();
  }

  Future<void> _submit() async {
    // Snapshot the palette: this body uses colors after awaits.
    final palette = context.colors;
    Color adaptNow(Color c) =>
        palette.isDark ? scholarisDarkVariant(c) : c;
    setState(() => _isApplying = true);
    try {
      await ref
          .read(applicationsProvider.notifier)
          .apply(widget.scholarship.id);
      HapticFeedback.mediumImpact();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                Icons.check_circle_rounded,
                color: adaptNow(Colors.white),
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Application submitted!',
                  style: AppTypography.style(
                    AppTextRole.body,
                    fontSize: 13,
                    color: adaptNow(Colors.white),
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: adaptNow(Color(0xFF0F4D2E)),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          duration: const Duration(seconds: 4),
        ),
      );
    } on ApplicationNotAuthenticatedException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                Icons.lock_outline_rounded,
                color: adaptNow(Colors.white),
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'You must be signed in to apply.',
                  style: AppTypography.style(
                    AppTextRole.body,
                    fontSize: 13,
                    color: adaptNow(Colors.white),
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: adaptNow(Color(0xFF2E312F)),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    } on ApplicationDuplicateException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                color: adaptNow(Colors.white),
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'You have already applied to this scholarship.',
                  style: AppTypography.style(
                    AppTextRole.body,
                    fontSize: 13,
                    color: adaptNow(Colors.white),
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: adaptNow(Color(0xFF404942)),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    } on PostgrestException catch (e) {
      if (!mounted) return;
      _showSubmitFailure(adaptNow, _submitFailureMessage(e),
          offerAddressUpdate: _isResidencyError(e));
    } on Exception {
      if (!mounted) return;
      _showSubmitFailure(adaptNow, _genericSubmitFailure);
    } finally {
      if (mounted) setState(() => _isApplying = false);
    }
  }

  static const _genericSubmitFailure =
      'Could not submit your application. Please try again.';

  static bool _isResidencyError(PostgrestException e) =>
      e.code == 'P0005' || e.hint == 'residency_requirement_not_met';

  /// Maps the server's submission guard errors (0051/0056) to a clear,
  /// student-readable explanation; anything else stays generic.
  static String _submitFailureMessage(PostgrestException e) {
    if (_isResidencyError(e)) {
      return 'This scholarship is limited to residents of specific cities or '
          'barangays, and your saved address does not match. Update your '
          'address if it is out of date.';
    }
    switch (e.code) {
      case 'P0003':
        return 'This scholarship is limited to students of specific partner '
            'schools, and your saved school is not on the list.';
      case 'P0004':
        return 'This scholarship is closed. Its deadline has passed or it is '
            'no longer accepting applications.';
    }
    return _genericSubmitFailure;
  }

  void _showSubmitFailure(
    Color Function(Color) adaptNow,
    String message, {
    bool offerAddressUpdate = false,
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              Icons.error_outline_rounded,
              color: adaptNow(Colors.white),
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: AppTypography.style(
                  AppTextRole.body,
                  fontSize: 13,
                  color: adaptNow(Colors.white),
                  height: 1.25,
                  letterSpacing: 0,
                ),
              ),
            ),
          ],
        ),
        action: offerAddressUpdate
            ? SnackBarAction(
                label: 'Update your address',
                textColor: adaptNow(Colors.white),
                onPressed: _openAddressUpdate,
              )
            : null,
        duration: Duration(seconds: offerAddressUpdate ? 8 : 4),
        backgroundColor: adaptNow(Color(0xFFBA1A1A)),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  Future<void> _openAddressUpdate() async {
    if (!mounted) return;
    await context.push('/profile-setup/personal');
    if (!mounted) return;
    // The address may have changed; refresh what eligibility is computed from.
    ref.invalidate(currentProfileProvider);
    ref.invalidate(scholarshipByIdProvider(widget.scholarship.id));
  }

  @override
  Widget build(BuildContext context) {
    final tour = widget.tour;
    if (tour != null) return _applyButtonRow(onPressed: tour.onApply);
    final applicationsAsync = ref.watch(applicationsProvider);
    if (widget.startApplication && !_autoStartConsumed) {
      final userId = ref.watch(currentUserIdProvider);
      final profile = userId == null ? null : ref.watch(currentProfileProvider);
      final schools = ref.watch(
        scholarshipEligibleSchoolsProvider(widget.scholarship.id),
      );
      final school = userId == null
          ? null
          : ref.watch(studentProfileSchoolIdProvider(userId));
      final capacity = ref.watch(
        scholarshipCapacityProvider(widget.scholarship.id),
      );
      if (applicationsAsync.isLoading ||
          profile?.isLoading == true ||
          schools.isLoading ||
          school?.isLoading == true ||
          capacity.isLoading) {
        return const Center(child: CircularProgressIndicator());
      }
      if (applicationsAsync.hasError ||
          profile?.hasError == true ||
          schools.hasError ||
          schools.valueOrNull == null ||
          school?.hasError == true ||
          capacity.hasError ||
          capacity.valueOrNull == null) {
        return _ReadinessNotice(
          icon: Icons.info_outline_rounded,
          title: 'We could not check your options',
          message: 'We could not check your eligibility or open slots.',
          actionLabel: 'Try again',
          onAction: () {
            ref.invalidate(applicationsProvider);
            ref.invalidate(currentProfileProvider);
            ref.invalidate(
              scholarshipEligibleSchoolsProvider(widget.scholarship.id),
            );
            ref.invalidate(scholarshipCapacityProvider(widget.scholarship.id));
            if (userId != null) {
              ref.invalidate(studentProfileSchoolIdProvider(userId));
            }
          },
        );
      }
      final existing = ref
          .read(applicationsProvider.notifier)
          .applicationFor(widget.scholarship.id);
      final readiness = evaluateApplicationReadiness(
        profile: profile?.valueOrNull,
        scholarship: widget.scholarship,
        referenceNow: DateTime.now(),
      );
      final eligibleSchools = schools.valueOrNull!;
      final schoolEligible =
          eligibleSchools.isEmpty ||
          (school?.valueOrNull != null &&
              eligibleSchools.contains(school!.valueOrNull));
      _autoStartConsumed = true;
      final alreadyApplied = ref
          .read(applicationsProvider.notifier)
          .hasApplied(widget.scholarship.id);
      if (userId != null &&
          readiness.canApply &&
          schoolEligible &&
          !capacity.valueOrNull!.isFull &&
          (!alreadyApplied || existing?.status == ApplicationStatus.draft) &&
          (existing == null || existing.status == ApplicationStatus.draft)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _apply();
        });
      }
    }
    final existingApp = ref
        .read(applicationsProvider.notifier)
        .applicationFor(widget.scholarship.id);

    if (existingApp != null) {
      if (existingApp.status == ApplicationStatus.draft) {
        return _DraftBanner(
          scholarship: widget.scholarship,
          onContinue: _apply,
        );
      }
      return _AppliedBanner(scholarship: widget.scholarship);
    }

    final applied = ref
        .read(applicationsProvider.notifier)
        .hasApplied(widget.scholarship.id);

    if (applied) return _AppliedBanner(scholarship: widget.scholarship);

    final userId = ref.watch(currentUserIdProvider);
    final profileAsync = userId == null
        ? null
        : ref.watch(currentProfileProvider);
    if (profileAsync != null && profileAsync.isLoading) {
      return const SizedBox.shrink();
    }
    final profile = profileAsync?.valueOrNull;
    final readiness = evaluateApplicationReadiness(
      profile: profile,
      scholarship: widget.scholarship,
      referenceNow: DateTime.now(),
    );

    // Authoritative slot capacity & school eligibility checks
    final eligibleSchoolIds = ref
        .watch(scholarshipEligibleSchoolsProvider(widget.scholarship.id))
        .valueOrNull;
    final userSchoolId = userId != null
        ? ref.watch(studentProfileSchoolIdProvider(userId)).valueOrNull
        : null;

    bool isSchoolRestricted =
        eligibleSchoolIds != null && eligibleSchoolIds.isNotEmpty;
    bool isSchoolIneligible = false;
    bool isSchoolLegacyUnlinked = false;
    if (isSchoolRestricted) {
      if (userSchoolId == null) {
        isSchoolLegacyUnlinked = true;
      } else if (!eligibleSchoolIds.contains(userSchoolId)) {
        isSchoolIneligible = true;
      }
    }

    final capacity = ref
        .watch(scholarshipCapacityProvider(widget.scholarship.id))
        .valueOrNull;
    final isCapacityReached = capacity != null && capacity.isFull;

    switch (readiness.state) {
      case ApplicationReadinessState.eligible:
        if (isSchoolLegacyUnlinked) {
          return _ReadinessNotice(
            icon: Icons.school_outlined,
            title: 'Add your school',
            message: 'This scholarship is limited to partner schools. Add your school to your profile to continue.',
            actionLabel: 'Update profile',
            onAction: () => context.go('/profile-setup/personal'),
          );
        }
        if (isSchoolIneligible) {
          return const _ReadinessNotice(
            icon: Icons.school_outlined,
            title: "Why you can't apply",
            message: 'This scholarship is limited to partner schools, and yours is not on the list.',
          );
        }
        if (isCapacityReached) {
          return const _ReadinessNotice(
            icon: Icons.group_off_rounded,
            title: 'This scholarship is full',
            message: 'All slots for this scholarship have been filled.',
          );
        }
        return _applyButtonRow(onPressed: _apply);

      case ApplicationReadinessState.closed:
        return const _ReadinessNotice(
          icon: Icons.event_busy_rounded,
          title: 'Applications closed',
          message: 'The deadline has passed, so you can no longer apply.',
        );

      case ApplicationReadinessState.inactive:
        return const _ReadinessNotice(
          icon: Icons.pause_circle_outline_rounded,
          title: 'Not accepting applications',
          message: 'This scholarship is not open right now. Try other scholarships instead.',
        );

      case ApplicationReadinessState.notEligible:
        return _ReadinessNotice(
          icon: Icons.info_outline_rounded,
          title: "Why you can't apply",
          message: 'Based on your profile, the requirements below are not met:',
          reasons: readiness.reasons,
        );

      case ApplicationReadinessState.profileIncomplete:
        if (userId == null) {
          return _applyButtonRow(onPressed: _applySignedOut);
        }
        return _ReadinessNotice(
          icon: Icons.person_add_alt_1_outlined,
          title: 'Finish your profile to apply',
          message: 'Your profile is incomplete, so we cannot check your eligibility yet.',
          actionLabel: 'Update profile',
          onAction: () => context.go('/profile-setup/personal'),
        );
    }
  }

  /// Action pair: [Eligibility breakdown] and [Start application]. The two
  /// stack vertically at large text sizes.
  Widget _applyButtonRow({required VoidCallback? onPressed}) {
    final stacked = MediaQuery.textScalerOf(context).scale(13) > 17;

    final breakdown = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: PressableScale(
        child: FilledButton.tonal(
          style: FilledButton.styleFrom(
            backgroundColor: context.adapt(kSurfaceContainer),
            foregroundColor: context.colors.onSurface,
            elevation: 0,
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: widget.onScrollToChecklist,
          child: Text(
            'Eligibility breakdown',
            textAlign: TextAlign.center,
            style: AppTypography.style(
              AppTextRole.button,
              fontSize: 13,
              color: context.colors.onSurface,
              height: 1.25,
              letterSpacing: 0,
            ),
          ),
        ),
      ),
    );

    final primary = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Semantics(
        button: true,
        label: 'Apply to this scholarship',
        child: PressableScale(
          child: ElevatedButton(
            key: widget.tour?.applyKey ?? const ValueKey('apply-now'),
            style: ElevatedButton.styleFrom(
              backgroundColor: context.colors.brand,
              foregroundColor: context.adapt(Colors.white),
              elevation: 2,
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _isApplying ? null : onPressed,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_isApplying) ...[
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: context.adapt(Colors.white),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Applying',
                      textAlign: TextAlign.center,
                      style: AppTypography.style(
                        AppTextRole.button,
                        fontSize: 13,
                        color: context.adapt(Colors.white),
                        height: 1.25,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ] else ...[
                  Flexible(
                    child: Text(
                      'Start application',
                      textAlign: TextAlign.center,
                      style: AppTypography.style(
                        AppTextRole.button,
                        fontSize: 13,
                        color: context.adapt(Colors.white),
                        height: 1.25,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 16,
                    color: context.adapt(Colors.white),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [primary, const SizedBox(height: 12), breakdown],
            )
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: breakdown),
                  const SizedBox(width: 12),
                  Expanded(child: primary),
                ],
              ),
            ),
    );
  }
}

/// Draft banner: shows draft status and a "Continue application" action.
class _DraftBanner extends StatelessWidget {
  const _DraftBanner({required this.scholarship, required this.onContinue});

  final Scholarship scholarship;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: context.colors.cardDecoration,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: context.colors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.edit_note_rounded,
                      size: 14,
                      color: context.colors.textSecondary,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'Draft in progress',
                        style: AppTypography.style(
                          AppTextRole.label,
                          fontSize: 11,
                          color: context.colors.textSecondary,
                          letterSpacing: 0,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                'Not submitted',
                style: AppTypography.style(
                  AppTextRole.badge,
                  fontSize: 11,
                  color: context.adapt(Color(0xFF92400E)),
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'You have a saved draft',
            style: AppTypography.style(
              AppTextRole.cardTitle,
              fontSize: 15,
              color: context.adapt(Color(0xFF161C27)),
              height: 1.25,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Finish your application and submit it before the deadline.',
            style: AppTypography.style(
              AppTextRole.caption,
              fontSize: 12,
              color: context.adapt(Color(0xFF404942)),
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              key: const ValueKey('continue-application'),
              style: ElevatedButton.styleFrom(
                backgroundColor: context.colors.brand,
                foregroundColor: context.adapt(Colors.white),
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 2,
              ),
              onPressed: onContinue,
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              label: Text(
                'Continue application',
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
      ),
    );
  }
}

/// Receipt using the application's saved status and attachments.
class _AppliedBanner extends ConsumerWidget {
  const _AppliedBanner({required this.scholarship});
  final Scholarship scholarship;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final application = ref
        .watch(applicationsProvider)
        .valueOrNull
        ?.where((a) => a.scholarshipId == scholarship.id)
        .firstOrNull;
    final documents = application == null
        ? null
        : ref.watch(applicationDocumentsProvider(application.id));
    final savedStatus =
        application?.status.dbValue.replaceAll('_', ' ') ?? 'saved';
    final submittedAt = application?.appliedAt?.toLocal();
    final localizations = MaterialLocalizations.of(context);
    final submittedLabel = submittedAt == null
        ? 'Not available'
        : '${localizations.formatMediumDate(submittedAt)} at ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(submittedAt))}';
    final statusLabel = application == null
        ? 'Status unavailable'
        : ApplicationStatusUi.of(application.status).label;
    final statusLine = submittedAt == null
        ? statusLabel
        : statusLabel == 'Submitted'
        ? 'Submitted $submittedLabel'
        : '$statusLabel · Submitted $submittedLabel';
    return Semantics(
      liveRegion: true,
      label: 'Application $savedStatus',
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: context.colors.cardDecoration,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Application receipt',
              style: AppTypography.style(
                AppTextRole.sectionTitle,
                fontSize: 15,
                color: context.colors.onSurface,
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Application $savedStatus',
              style: AppTypography.style(
                AppTextRole.cardTitle,
                fontSize: 13,
                color: context.colors.onSurface,
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Your application has been saved. Check the tracker for its current status.',
              style: AppTypography.style(
                AppTextRole.caption,
                fontSize: 13,
                color: context.colors.textSecondary,
                height: 1.45,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 16),
            Divider(height: 1, color: context.colors.divider),
            const SizedBox(height: 12),
            Text(
              'Reference number',
              style: AppTypography.style(
                AppTextRole.label,
                fontSize: 12,
                color: context.colors.textSecondary,
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    application?.id ?? 'Application unavailable',
                    style: AppTypography.style(
                      AppTextRole.body,
                      fontSize: 13,
                      color: context.colors.onSurface,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Copy tracking ID',
                  icon: Icon(
                    Icons.content_copy_rounded,
                    size: 18,
                    color: context.colors.textSecondary,
                  ),
                  onPressed: application == null
                      ? null
                      : () async {
                          await Clipboard.setData(
                            ClipboardData(text: application.id),
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Tracking ID copied')),
                          );
                        },
                ),
              ],
            ),
            Divider(height: 1, color: context.colors.divider),
            const SizedBox(height: 12),
            Text(
              'Attachments',
              style: AppTypography.style(
                AppTextRole.label,
                fontSize: 13,
                color: context.colors.onSurface,
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 6),
            if (documents?.isLoading == true)
              _attachment(context, 'Loading attachments'),
            if (documents?.hasError == true)
              _attachment(context, 'Could not load attachments'),
            for (final doc in documents?.valueOrNull ?? [])
              _attachment(context, doc.fileName),
            if (documents?.hasValue == true && documents!.valueOrNull!.isEmpty)
              _attachment(context, 'No documents attached'),
            if (documents == null) _attachment(context, 'Attachments unavailable'),
            const SizedBox(height: 12),
            Divider(height: 1, color: context.colors.divider),
            const SizedBox(height: 12),
            Text(
              statusLine,
              style: AppTypography.style(
                AppTextRole.caption,
                fontSize: 12,
                color: context.colors.textSecondary,
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: context.colors.brand,
                  foregroundColor: context.adapt(Colors.white),
                  minimumSize: const Size(0, 48),
                ),
                onPressed: () => context.go('/applications'),
                icon: const Icon(Icons.track_changes_rounded, size: 18),
                label: Text(
                  'Open application tracker',
                  textAlign: TextAlign.center,
                  style: AppTypography.style(
                    AppTextRole.button,
                    fontSize: 13,
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Center(
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: context.colors.textSecondary,
                  minimumSize: const Size(44, 44),
                ),
                onPressed: application == null
                    ? null
                    : () => context.push('/application/${application.id}'),
                child: Text(
                  'View application status',
                  textAlign: TextAlign.center,
                  style: AppTypography.style(
                    AppTextRole.button,
                    fontSize: 12,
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

  Widget _attachment(BuildContext context, String label) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Text(
      label,
      style: AppTypography.style(
        AppTextRole.button,
        fontSize: 12,
        color: context.colors.textSecondary,
        height: 1.4,
        letterSpacing: 0,
      ),
    ),
  );
}

/// Unavailable / readiness explanation notice.
class _ReadinessNotice extends StatelessWidget {
  const _ReadinessNotice({
    required this.icon,
    required this.title,
    required this.message,
    this.reasons = const [],
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final List<String> reasons;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: context.colors.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 22, color: context.colors.textSecondary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: AppTypography.style(
                    AppTextRole.cardTitle,
                    fontSize: 15,
                    color: context.colors.onSurface,
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            message,
            style: AppTypography.style(
              AppTextRole.body,
              fontSize: 13,
              color: context.adapt(Color(0xFF404942)),
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
          if (reasons.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: reasons.map((r) => _ReadinessReason(label: r)).toList(),
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 12),
            if (actionLabel == 'Try again')
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: context.colors.textSecondary,
                  minimumSize: const Size(44, 44),
                ),
                onPressed: onAction,
                child: Text(actionLabel!),
              )
            else
              OutlinedButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.edit_outlined),
                label: Text(actionLabel!),
              ),
          ],
        ],
      ),
    );
  }
}

class _ReadinessReason extends StatelessWidget {
  const _ReadinessReason({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final maxWidth = (MediaQuery.sizeOf(context).width - 90).clamp(
      180.0,
      480.0,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: context.adapt(Colors.white),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: context.adapt(Color(0xFF5F6368)).withValues(alpha: 0.25),
        ),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.remove_circle_outline,
              size: 14,
              color: context.adapt(Color(0xFF5F6368)),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                style: AppTypography.style(
                  AppTextRole.label,
                  fontSize: 11.5,
                  color: context.adapt(Color(0xFF5F6368)),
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
}

class _EligibilityChip extends StatelessWidget {
  const _EligibilityChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: context.colors.tagBackground,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: context.colors.tagForeground),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: AppTypography.style(
                AppTextRole.label,
                fontSize: 13,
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

String _yearLevelsLabel(List<int>? levels) {
  if (levels == null || levels.isEmpty) return 'Any year';
  if (levels.length == 5) return 'Years 1–5';
  if (levels.length == 1) return 'Year ${levels.first} only';
  return 'Years ${levels.map((l) => '$l').join(', ')}';
}

String _incomeBracketLabel(double? maxMonthlyIncome) {
  if (maxMonthlyIncome == null) return 'All income levels';
  return 'Max monthly income ${formatPeso(maxMonthlyIncome)}';
}

String _grantValue(Scholarship scholarship) {
  return scholarship.formattedAmount;
}

String _grantSubtext(Scholarship scholarship) {
  final freq = scholarship.formattedFrequency;
  final cov = scholarship.coverage.trim().isNotEmpty
      ? scholarship.coverage
      : 'Full educational grant and book support';
  return '$freq · $cov';
}
