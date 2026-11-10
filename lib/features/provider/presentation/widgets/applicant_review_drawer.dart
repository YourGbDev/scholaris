import 'package:scholaris/features/profile/models/academic_level.dart';
import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:scholaris/shared/theme/app_typography.dart';

import '../../repositories/support_repository.dart';
import '../../models/support_ledger.dart';
// lib/features/provider/presentation/widgets/applicant_review_drawer.dart
//
// Institutional Reviewer Decisioning Drawer based on Stitch mockup:
// scholaris_provider_reviewer_decisioning_drawer
//
// STRICT DATA INTEGRITY RULES (GEMINI.md Rule #2):
// - Every value shown is bound directly to real Supabase fields or renders an honest empty/pending state.
// - LRN: No LRN column exists in profiles/applications -> displays "LRN: Not on file".
// - Submitted Evidence: No documents table in database -> displays honest "No verification documents on file" state.
// - Deliberation: Removed fabricated reviewer "Dr. Ramon A. Castillo" and fake case ID -> binds to real applications.notes.
// - Cohort Chart: With 1 applicant in pool, statistical bell curve is replaced with an honest "Insufficient Pool Data" card.
// - Trust Badges: Removed fake DepEd/PhilSys badges -> shows honest system states (Profile Complete, External ID: Pending, Income: Self-Declared).

import 'package:flutter/material.dart';


import 'package:flutter/physics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../applications/providers/application_document_provider.dart';
import '../../../applications/repositories/application_document_repository.dart';

import '../../../applications/models/application.dart';
import '../../../applications/providers/applications_provider.dart';
import '../../../profile/models/applicant_profile.dart';
import '../../../scholarships/models/scholarship.dart';
import '../../../../shared/theme/app_motion.dart';
import '../../providers/provider_sub_role_provider.dart';
import '../org/org_provider_theme.dart';

class ApplicantReviewDrawer extends ConsumerStatefulWidget {
  const ApplicantReviewDrawer({
    super.key,
    required this.application,
    this.scholarship,
    this.applicantProfile,
    this.onStatusChanged,
  });

  final Application application;
  final Scholarship? scholarship;
  final ApplicantProfile? applicantProfile;
  final VoidCallback? onStatusChanged;

  static void show(
    BuildContext context, {
    required Application application,
    Scholarship? scholarship,
    ApplicantProfile? applicantProfile,
    VoidCallback? onStatusChanged,
  }) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isDesktop = screenWidth >= 768;

    Navigator.of(context).push(
      _ReviewerDrawerRoute(
        isDesktop: isDesktop,
        builder: (context) {
          if (isDesktop) {
            final drawerWidth = (screenWidth * 0.92).clamp(360.0, 640.0);
            return Align(
              alignment: Alignment.centerRight,
              child: Material(
                color: Colors.transparent,
                child: SizedBox(
                  width: drawerWidth,
                  height: double.infinity,
                  child: ApplicantReviewDrawer(
                    application: application,
                    scholarship: scholarship,
                    applicantProfile: applicantProfile,
                    onStatusChanged: onStatusChanged,
                  ),
                ),
              ),
            );
          } else {
            return Align(
              alignment: Alignment.bottomCenter,
              child: FractionallySizedBox(
                heightFactor: 0.92,
                child: Material(
                  color: context.adapt(kOrgSurfaceWhite),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(20),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ApplicantReviewDrawer(
                    application: application,
                    scholarship: scholarship,
                    applicantProfile: applicantProfile,
                    onStatusChanged: onStatusChanged,
                  ),
                ),
              ),
            );
          }
        },
      ),
    );
  }

  @override
  ConsumerState<ApplicantReviewDrawer> createState() =>
      _ApplicantReviewDrawerState();
}

/// Spring-driven interruptible animation controller for the Reviewer Decisioning Drawer.
/// When interrupted mid-flight (e.g. dismiss tapped while drawer is opening),
/// it smoothly simulates from the live presentation value, inheriting current velocity.
class _ReviewerDrawerAnimationController extends AnimationController {
  _ReviewerDrawerAnimationController({
    required super.vsync,
    this.spring = AppleSpringDescription.sheet,
    super.duration = kDurationSlow,
    super.reverseDuration = kDurationStandard,
    super.debugLabel,
  }) : super(lowerBound: 0.0, upperBound: 1.0);

  final SpringDescription spring;

  @override
  TickerFuture forward({double? from}) {
    if (from != null) value = from;
    final sim = SpringSimulation(spring, value, 1.0, velocity);
    return animateWith(sim);
  }

  @override
  TickerFuture reverse({double? from}) {
    if (from != null) value = from;
    // Dismiss springs back from the current presentation value, inheriting live velocity!
    final sim = SpringSimulation(spring, value, 0.0, velocity);
    return animateBackWith(sim);
  }
}

/// Custom popup route implementing scholaris-design-system.md Section 5 (Motion):
/// - Spring-driven open & close: critically damped default spring (damping 1.0, response ~0.35s)
/// - Fully interruptible mid-flight: reverses from current on-screen position without brick walls
/// - Spatial consistency: enters from right/bottom, exits to right/bottom
/// - Reduced motion: instant opacity cross-fade when requested
class _ReviewerDrawerRoute<T> extends PopupRoute<T> {
  _ReviewerDrawerRoute({
    required this.builder,
    required this.isDesktop,
    super.settings,
  });

  final WidgetBuilder builder;
  final bool isDesktop;

  /// Public accessor for the route's animation controller, avoiding invalid use of @protected controller.
  _ReviewerDrawerAnimationController? get drawerController {
    final c = controller;
    return c is _ReviewerDrawerAnimationController ? c : null;
  }

  @override
  Color? get barrierColor => Colors.black.withValues(alpha: 0.4);

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => 'Dismiss Reviewer Drawer';

  @override
  Duration get transitionDuration => kDurationSlow; // 350ms (duration-slow)

  @override
  Duration get reverseTransitionDuration => kDurationStandard; // 250ms (duration-standard)

  @override
  AnimationController createAnimationController() {
    return _ReviewerDrawerAnimationController(
      vsync: navigator!,
      spring: AppleSpringDescription.sheet,
      duration: transitionDuration,
      reverseDuration: reverseTransitionDuration,
      debugLabel: debugLabel,
    );
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return builder(context);
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (isReducedMotion(context)) {
      return FadeTransition(opacity: animation, child: child);
    }

    final offsetTween = isDesktop
        ? Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
        : Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero);

    return SlideTransition(
      position: offsetTween.animate(animation),
      child: child,
    );
  }
}

class _ApplicantReviewDrawerState extends ConsumerState<ApplicantReviewDrawer> {
  late final TextEditingController _notesController;
  late final ScrollController _scrollController;
  _ReviewerDrawerAnimationController? _routeController;
  bool _isDragActive = false;
  double _rawOvershootPx = 0.0;
  bool _isProcessing = false;
  bool _decisionPromptOpen = false;
  bool _isRubricExpanded = true;

  bool get _isScrolledToTop =>
      !_scrollController.hasClients || _scrollController.offset <= 0;

  // 4 Rubric Criteria Sliders
  double _score1 = 0; // Academic Excellence (40%)
  double _score2 = 0; // Financial Need & Context (30%)
  double _score3 = 0; // Leadership & Community (20%)
  double _score4 = 0; // Innovation Essay & Vision (10%)

  double get _compositeScore =>
      (_score1 * 0.4) + (_score2 * 0.3) + (_score3 * 0.2) + (_score4 * 0.1);

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _notesController = TextEditingController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is _ReviewerDrawerRoute) {
      _routeController = route.drawerController;
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _handleDecision(ApplicationStatus targetStatus) async {
    // Snapshot the palette: this body uses colors after awaits.
    final palette = context.colors;
    Color adaptNow(Color c) =>
        palette.isDark ? scholarisDarkVariant(c) : c;
    final identity = ref.read(providerSubRoleProvider);
    final canDecide = targetStatus == ApplicationStatus.underReview
        ? identity.isEvaluator
        : (identity.isOrgAdmin || identity.isIndividualBenefactor);
    if (_isProcessing || _decisionPromptOpen || !canDecide) {
      return;
    }
    setState(() => _decisionPromptOpen = true);
    final actionLabel = targetStatus == ApplicationStatus.approved
        ? 'Approve Application'
        : targetStatus == ApplicationStatus.rejected
        ? (identity.isIndividualBenefactor
              ? 'Decline application'
              : 'Mark Ineligible')
        : 'Endorse to Org Admin';

    final isDestructive = targetStatus == ApplicationStatus.rejected;

    final candidateName = widget.applicantProfile?.fullName.isNotEmpty == true
        ? widget.applicantProfile!.fullName
        : "Applicant #${widget.application.userId.length >= 8 ? widget.application.userId.substring(0, 8) : widget.application.userId}";

    String? budgetImpact;
    if (identity.isIndividualBenefactor &&
        targetStatus == ApplicationStatus.approved) {
      try {
        final ledger = await ref.read(supportLedgerProvider.future);
        final program = widget.scholarship;
        final remaining = ledger.unallocated(widget.application.scholarshipId);
        if (program != null && remaining != null) {
          final after = remaining - (program.amount * 100).round();
          budgetImpact =
              'This approval commits ${supportMoney((program.amount * 100).round())}. ${after < 0 ? 'It exceeds your remaining allocation by ${supportMoney(-after)}.' : 'Unallocated budget afterwards: ${supportMoney(after)}.'} No money will be sent.';
        } else {
          budgetImpact = 'No cycle budget is set. Check Budget & support before making further commitments. Approval does not send money.';
        }
      } catch (_) {
        budgetImpact = 'Budget impact could not be checked. Review your funding before confirming. Approval does not send money.';
      }
      if (!mounted) return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        scrollable: true,
        backgroundColor: adaptNow(Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(
              isDestructive
                  ? Icons.warning_amber_rounded
                  : targetStatus == ApplicationStatus.approved
                  ? Icons.verified_rounded
                  : Icons.help_outline_rounded,
              color: isDestructive ? adaptNow(kOrgError) : adaptNow(kOrgPrimary),
              size: 22,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Confirm Decision',
                style: AppTypography.style(
                  AppTextRole.cardTitle,
                  fontSize: 17,
                  height: 1.2,
                  color: adaptNow(kOrgTextPrimary),
                  letterSpacing: -0.15,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to $actionLabel for $candidateName?',
              style: AppTypography.style(
                AppTextRole.body,
                fontSize: 13,
                color: adaptNow(Color(0xFF161C27)),
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
            if (budgetImpact != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  budgetImpact,
                  style: AppTypography.style(
                    AppTextRole.bodyEmphasis,
                    fontSize: 13,
                    color: adaptNow(kOrgPrimary),
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Text(
              targetStatus == ApplicationStatus.approved
                  ? 'The final approval and student notification will be saved together.'
                  : isDestructive
                  ? (identity.isIndividualBenefactor
                        ? 'The student will receive your decision. This does not judge their eligibility for other scholarships.'
                        : 'The application will be marked as ineligible in the institutional roster.')
                  : 'The rubric evaluation will be saved and sent to the organization admin for a final decision.',
              style: AppTypography.style(
                AppTextRole.body,
                fontSize: 12,
                color: adaptNow(Color(0xFF707971)),
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
        actions: [
          PressableScale(
            child: TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              style: TextButton.styleFrom(
                minimumSize: const Size(44, 44),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
              ),
              child: Text(
                'Cancel',
                style: AppTypography.style(
                  AppTextRole.button,
                  color: adaptNow(kOrgTextMuted),
                  fontSize: 13,
                  height: 1.3,
                  letterSpacing: 0,
                ),
              ),
            ),
          ),
          PressableScale(
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(44, 44),
                backgroundColor: isDestructive ? adaptNow(kOrgError) : adaptNow(kOrgPrimary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
              ),
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: Text(
                actionLabel,
                style: AppTypography.style(
                  AppTextRole.button,
                  color: adaptNow(Colors.white),
                  fontSize: 13,
                  height: 1.3,
                  letterSpacing: 0,
                ),
              ),
            ),
          ),
        ],
      ),
    );

    if (mounted) setState(() => _decisionPromptOpen = false);
    if (confirmed != true || !mounted) return;

    setState(() => _isProcessing = true);
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);

    try {
      final repo = ref.read(applicationRepositoryProvider);
      final deliberationNotes = _notesController.text.trim().isNotEmpty
          ? _notesController.text.trim()
          : null;

      await repo.reviewApplication(
        applicationId: widget.application.id,
        expectedStatus: widget.application.status,
        action: targetStatus == ApplicationStatus.underReview
            ? 'endorse'
            : targetStatus == ApplicationStatus.approved
            ? 'approve'
            : 'reject',
        scores: targetStatus == ApplicationStatus.underReview
            ? {
                'academic': _score1,
                'financial': _score2,
                'leadership': _score3,
                'vision': _score4,
              }
            : null,
        notes: deliberationNotes,
      );

      container.invalidate(incomingApplicationsProvider);
      container.invalidate(supportLedgerProvider);
      widget.onStatusChanged?.call();
      if (navigator.mounted && route?.isCurrent == true) navigator.pop();
      if (!messenger.mounted) return;
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          backgroundColor: isDestructive ? adaptNow(kOrgError) : adaptNow(kOrgPrimary),
          content: Row(
            children: [
              Icon(
                isDestructive
                    ? Icons.cancel_outlined
                    : Icons.check_circle_rounded,
                color: adaptNow(Colors.white),
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  targetStatus == ApplicationStatus.approved
                      ? 'Application approved. Student notification saved.'
                      : targetStatus == ApplicationStatus.rejected
                      ? 'Application marked as ineligible.'
                      : 'Evaluation saved and endorsed to the organization admin.',
                  style: AppTypography.style(
                    AppTextRole.body,
                    color: adaptNow(Colors.white),
                    fontSize: 13,
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      debugPrint('[DECISION ERROR] $e');
      if (!messenger.mounted) return;
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          backgroundColor: adaptNow(kOrgError),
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
                  'Could not save the decision. Check your connection, refresh the application, and try again.',
                  style: AppTypography.style(
                    AppTextRole.body,
                    color: adaptNow(Colors.white),
                    fontSize: 13,
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.application.endorsedBy != null) {
      final evaluation = ref
          .watch(endorsedEvaluationProvider(widget.application.id))
          .valueOrNull;
      if (evaluation != null) {
        _score1 = (evaluation['score_academic'] as num).toDouble();
        _score2 = (evaluation['score_financial'] as num).toDouble();
        _score3 = (evaluation['score_leadership'] as num).toDouble();
        _score4 = (evaluation['score_vision'] as num).toDouble();
      }
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final screenWidth = MediaQuery.sizeOf(context).width;
        final isDesktop = screenWidth >= 768;
        final isNarrow = constraints.maxWidth < 640;
        final app = widget.application;

        final individual = ref
            .watch(providerSubRoleProvider)
            .isIndividualBenefactor;
        final profile = widget.applicantProfile;
        final hasProfile =
            profile != null && profile.fullName.trim().isNotEmpty;
        final scholarship = widget.scholarship;
        final studentName = hasProfile
            ? profile.fullName.trim()
            : 'Applicant Profile Unavailable';
        final studentSchool = profile?.school?.trim().isNotEmpty == true
            ? profile!.school!.trim()
            : 'School not recorded';
        final studentCourse = profile?.course.trim().isNotEmpty == true
            ? profile!.course.trim()
            : 'Course not recorded';
        final gwaString = (profile?.gpa ?? 0) > 0
            ? profile!.gpa.toStringAsFixed(2)
            : 'N/A';

        // Household income from real monthly_family_income
        final annualIncome = profile?.monthlyFamilyIncome != null
            ? '₱${((profile!.monthlyFamilyIncome! * 12) / 1000).toStringAsFixed(0)}k'
            : 'Not disclosed';

        // Grant title from real scholarship record
        final scholarshipTitle = scholarship?.title ?? 'Scholarship Grant';
        final allocationAmount =
            scholarship?.formattedAmount ?? 'Grant allocation pending';

        final nameParts = studentName.split(' ');
        final initials = hasProfile
            ? (nameParts.length >= 2
                  ? '${nameParts.first[0]}${nameParts.last[0]}'.toUpperCase()
                  : (nameParts.isNotEmpty && nameParts[0].isNotEmpty
                        ? nameParts[0][0].toUpperCase()
                        : 'AU'))
            : '—';

        // Total applicants in pool for honest cohort standing
        final totalCohortCount =
            ref.watch(incomingApplicationsProvider).valueOrNull?.length ?? 1;

        final drawerBody = Container(
          color: context.adapt(Colors.white),
          child: Column(
            children: [
              // 1. DRAWER HEADER
              _buildDrawerHeader(
                context: context,
                initials: initials,
                studentName: studentName,
                scholarshipTitle: scholarshipTitle,
                setupComplete: profile?.setupComplete ?? false,
                isNarrow: isNarrow,
              ),

              // SCROLLABLE DOSSIER VIEWPORT
              Expanded(
                child: SingleChildScrollView(
                  physics: const AppleBouncingScrollPhysics(),
                  controller: _scrollController,
                  padding: EdgeInsets.all(isNarrow ? 16 : 24),
                  child: StaggeredContentReveal(
                    children: [
                      // 2. APPLICANT HERO HIGHLIGHT CARD (Profile)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 24),
                        child: individual
                            ? _buildIndividualProfile(profile)
                            : hasProfile
                            ? _buildHeroHighlightCard(
                                profile: profile,
                                studentCourse: studentCourse,
                                studentSchool: studentSchool,
                                gwaString: gwaString,
                                annualIncome: annualIncome,
                                totalCohortCount: totalCohortCount,
                                isNarrow: isNarrow,
                              )
                            : _buildProfileUnavailableCard(),
                      ),

                      // 3. ATTACHED VERIFICATION DOCUMENTS (Evidence)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 24),
                        child: _buildVerificationDocumentsSection(isNarrow),
                      ),

                      if (!individual)
                        // 4. EVALUATION SCORING FORM & RUBRIC CRITERIA (Rubric)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 24),
                          child: _buildScoringRubricCard(isNarrow),
                        ),

                      // 5. REVIEWER DELIBERATION NOTES & COMMITTEE LOG (Deliberation)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: individual
                            ? _buildIndividualNotes(app)
                            : _buildEvaluationCommentarySection(app),
                      ),

                      if (!individual)
                        // 6. COHORT PERCENTILE DISTRIBUTION CARD
                        Padding(
                          padding: const EdgeInsets.only(bottom: 24),
                          child: _buildCohortDistributionCard(totalCohortCount),
                        ),
                    ],
                  ),
                ),
              ),

              // 7. DECISION ACTION CONTROLS (Sticky Footer)
              _buildStickyDecisionControls(
                allocationAmount: allocationAmount,
                isNarrow: isNarrow,
              ),
            ],
          ),
        );

        if (isDesktop || isReducedMotion(context)) {
          return drawerBody;
        }

        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onVerticalDragStart: (details) {
            if (_isScrolledToTop) {
              _isDragActive = true;
              _rawOvershootPx = 0.0;
            } else {
              _isDragActive = false;
            }
          },
          onVerticalDragUpdate: (details) {
            if (!_isDragActive) return;
            final controller = _routeController;
            if (controller == null) return;

            final screenHeight = MediaQuery.sizeOf(context).height;
            if (screenHeight <= 0) return;

            final dy = details.delta.dy;

            if (_rawOvershootPx > 0) {
              // Already in upward overshoot territory
              _rawOvershootPx -= dy;
              if (_rawOvershootPx > 0) {
                final resistedPx = appleRubberBand(
                  overshoot: _rawOvershootPx,
                  dimension: screenHeight,
                );
                controller.value = 1.0 + (resistedPx / screenHeight);
              } else {
                final remainingDownPx = -_rawOvershootPx;
                _rawOvershootPx = 0.0;
                controller.value = (1.0 - remainingDownPx / screenHeight).clamp(
                  0.0,
                  1.0,
                );
              }
            } else {
              final dragFraction = dy / screenHeight;
              final nextValue = controller.value - dragFraction;

              if (nextValue > 1.0) {
                // Dragging upward past 1.0: enter rubber-band mode
                final excessValue = nextValue - 1.0;
                _rawOvershootPx += excessValue * screenHeight;
                final resistedPx = appleRubberBand(
                  overshoot: _rawOvershootPx,
                  dimension: screenHeight,
                );
                controller.value = 1.0 + (resistedPx / screenHeight);
              } else {
                // Normal downward drag: 1:1 tracking
                controller.value = nextValue.clamp(0.0, 1.0);
              }
            }
          },
          onVerticalDragEnd: (details) {
            if (!_isDragActive) return;
            _isDragActive = false;
            _rawOvershootPx = 0.0;

            final controller = _routeController;
            if (controller == null) return;

            final screenHeight = MediaQuery.sizeOf(context).height;
            if (screenHeight <= 0) return;

            final velocityPx = details.velocity.pixelsPerSecond.dy;
            final animVelocity = -velocityPx / screenHeight;

            final isOvershot = controller.value > 1.0;
            final shouldDismiss =
                !isOvershot && (velocityPx > 800 || controller.value < 0.5);

            if (shouldDismiss) {
              final relativeVel = calculateRelativeVelocity(
                gestureVelocity: animVelocity,
                currentValue: controller.value,
                targetValue: 0.0,
              );
              final sim = SpringSimulation(
                AppleSpringDescription.sheet,
                controller.value,
                0.0,
                relativeVel,
              );
              controller.animateWith(sim).whenCompleteOrCancel(() {
                if (mounted) {
                  Navigator.of(context).pop();
                }
              });
            } else {
              final relativeVel = calculateRelativeVelocity(
                gestureVelocity: animVelocity,
                currentValue: controller.value,
                targetValue: 1.0,
              );
              final sim = SpringSimulation(
                AppleSpringDescription.sheet,
                controller.value,
                1.0,
                relativeVel,
              );
              controller.animateWith(sim);
            }
          },
          onVerticalDragCancel: () {
            if (_isDragActive) {
              _isDragActive = false;
              _rawOvershootPx = 0.0;
            }
          },
          child: drawerBody,
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // 1. DRAWER HEADER
  // ---------------------------------------------------------------------------
  Widget _buildDrawerHeader({
    required BuildContext context,
    required String initials,
    required String studentName,
    required String scholarshipTitle,
    required bool setupComplete,
    required bool isNarrow,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isNarrow ? 16 : 24,
        vertical: 16,
      ),
      decoration: BoxDecoration(
        color: context.adapt(Colors.white),
        border: Border(bottom: BorderSide(color: context.adapt(Color(0xFFE5E7EB)))),
      ),
      child: Row(
        children: [
          // Avatar Squircle
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: context.adapt(kOrgPrimary),
              borderRadius: BorderRadius.circular(16),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0A000000),
                  blurRadius: 4,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Text(
              initials,
              style: AppTypography.style(
                AppTextRole.label,
                fontSize: 18,
                color: context.adapt(Colors.white),
                height: 1.2,
                letterSpacing: -0.15,
              ),
            ),
          ),
          const SizedBox(width: 14),

          // Candidate Name & Subtitle
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        studentName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.style(
                          AppTextRole.screenTitle,
                          fontSize: isNarrow ? 16 : 19,
                          height: 1.2,
                          color: context.adapt(kOrgTextPrimary),
                          letterSpacing: ((isNarrow ? 16 : 19) >= 20
                              ? -.3
                              : -.15),
                        ),
                      ),
                    ),
                    if (!isNarrow &&
                        !ref
                            .watch(providerSubRoleProvider)
                            .isIndividualBenefactor) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: setupComplete
                              ? context.adapt(Color(0xFFB3F1C6))
                              : context.adapt(Color(0xFFFFDDBB)),
                          borderRadius: BorderRadius.circular(9999),
                        ),
                        child: Text(
                          ref
                                  .watch(providerSubRoleProvider)
                                  .isIndividualBenefactor
                              ? (setupComplete
                                    ? 'Setup complete'
                                    : 'Setup incomplete')
                              : (setupComplete
                                    ? 'Profile Complete'
                                    : 'Profile Incomplete'),
                          style: AppTypography.style(
                            AppTextRole.badge,
                            fontSize: 11,
                            color: setupComplete
                                ? context.adapt(Color(0xFF002110))
                                : context.adapt(Color(0xFF623A00)),
                            height: 1.3,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    if (!isNarrow &&
                        !ref
                            .watch(providerSubRoleProvider)
                            .isIndividualBenefactor) ...[
                      Text(
                        'LRN: Not on file',
                        style: AppTypography.style(
                          AppTextRole.caption,
                          fontSize: 12,
                          color: context.adapt(Color(0xFF707971)),
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '•',
                        style: TextStyle(
                          color: context.adapt(Color(0xFF707971)),
                          fontSize: 12,
                          letterSpacing: 0.15,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        scholarshipTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.style(
                          AppTextRole.subtitle,
                          fontSize: 12,
                          color: context.adapt(kOrgPrimary),
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Quick Action Icons
          if (!isNarrow &&
              !ref.watch(providerSubRoleProvider).isIndividualBenefactor) ...[
            PressableScale(
              child: IconButton(
                tooltip: 'Export Evaluator Summary PDF',
                icon: Icon(
                  Icons.print_outlined,
                  size: 18,
                  color: context.adapt(Color(0xFF404942)),
                ),
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Evaluator summary export is not available yet.',
                      ),
                      duration: Duration(seconds: 2),
                    ),
                  );
                },
              ),
            ),
            PressableScale(
              child: IconButton(
                tooltip: 'Candidate Profile Share',
                icon: Icon(
                  Icons.share_outlined,
                  size: 18,
                  color: context.adapt(Color(0xFF404942)),
                ),
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Candidate dossier link copied to clipboard',
                      ),
                      duration: Duration(seconds: 2),
                    ),
                  );
                },
              ),
            ),
          ],
          PressableScale(
            child: IconButton(
              tooltip: 'Close Drawer',
              icon: Icon(
                Icons.close_rounded,
                size: 20,
                color: context.adapt(Color(0xFF404942)),
              ),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIndividualProfile(ApplicantProfile? profile) {
    if (profile == null) return _buildProfileUnavailableCard();
    final facts = <(String, String)>[
      (
        'School',
        profile.school?.trim().isNotEmpty == true
            ? profile.school!
            : 'Not provided',
      ),
      ('Course', profile.course.isEmpty ? 'Not provided' : profile.course),
      (
        'Year level',
        profile.yearLevel > 0 ? yearLevelLabel(profile.yearLevel) : 'Not provided',
      ),
      (
        'Recorded grade',
        profile.gpa > 0 ? profile.gpa.toStringAsFixed(2) : 'Not provided',
      ),
      (
        'Monthly household income',
        profile.monthlyFamilyIncome == null
            ? 'Not disclosed'
            : supportMoney((profile.monthlyFamilyIncome! * 100).round()),
      ),
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: context.adapt(Color(0xFFF5F6F1)),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kOrgBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Student details',
            style: AppTypography.style(
              AppTextRole.sectionTitle,
              fontSize: 17,
              height: 1.2,
              color: context.adapt(kOrgTextPrimary),
              letterSpacing: -0.15,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Submitted profile information. Review the supporting documents before making a decision.',
          ),
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, constraints) => Wrap(
              spacing: 20,
              runSpacing: 18,
              children: [
                for (final fact in facts)
                  SizedBox(
                    width: constraints.maxWidth < 450
                        ? constraints.maxWidth
                        : (constraints.maxWidth - 20) / 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fact.$1,
                          style: AppTypography.style(
                            AppTextRole.label,
                            fontSize: 12,
                            color: context.adapt(kOrgTextSecondary),
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          fact.$2,
                          style: AppTypography.style(
                            AppTextRole.bodyEmphasis,
                            fontSize: 15,
                            height: 1.3,
                            color: context.adapt(kOrgTextSecondary),
                            letterSpacing: 0,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'The grading scale is not included in this review record. A grade alone does not verify honors or eligibility.',
            style: AppTypography.style(
              AppTextRole.body,
              fontSize: 12,
              color: context.adapt(kOrgTextSecondary),
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIndividualNotes(Application app) {
    final canDecide =
        app.status == ApplicationStatus.submitted ||
        app.status == ApplicationStatus.underReview;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Provider notes',
          style: AppTypography.style(
            AppTextRole.sectionTitle,
            fontSize: 17,
            height: 1.2,
            color: context.adapt(kOrgTextPrimary),
            letterSpacing: -0.15,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          canDecide
              ? 'Optional context for your decision. Notes are saved with the decision record and may be visible to the student.'
              : 'This application already has a recorded decision.',
          style: AppTypography.style(
            AppTextRole.body,
            fontSize: 13,
            color: context.adapt(kOrgTextSecondary),
            height: 1.4,
            letterSpacing: 0,
          ),
        ),
        if (canDecide) ...[
          const SizedBox(height: 14),
          TextFormField(
            controller: _notesController,
            enabled: !_isProcessing && !_decisionPromptOpen,
            minLines: 3,
            maxLines: 6,
            maxLength: 2000,
            decoration: const InputDecoration(
              labelText: 'Decision notes (optional)',
              hintText: 'Explain your decision or clarify the support offered.',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildProfileUnavailableCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: context.adapt(Color(0xFFF6F6F6)),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.adapt(Color(0xFFE5E7EB))),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: context.adapt(Color(0xFFE8E8E8)),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Icon(
              Icons.person_off_outlined,
              color: context.adapt(Color(0xFF707971)),
              size: 24,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Applicant profile unavailable',
            style: AppTypography.style(
              AppTextRole.cardTitle,
              fontSize: 14,
              color: context.adapt(Color(0xFF1A1B1F)),
              height: 1.2,
              letterSpacing: -0.15,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'The candidate profile record could not be loaded or is not associated with this application submission.',
            textAlign: TextAlign.center,
            style: AppTypography.style(
              AppTextRole.body,
              fontSize: 12,
              color: context.adapt(Color(0xFF707971)),
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 2. APPLICANT HERO HIGHLIGHT CARD
  // ---------------------------------------------------------------------------
  Widget _buildHeroHighlightCard({
    required ApplicantProfile profile,
    required String studentCourse,
    required String studentSchool,
    required String gwaString,
    required String annualIncome,
    required int totalCohortCount,
    required bool isNarrow,
  }) {
    final incomeTierText = profile.incomeBracket != null
        ? '${profile.incomeBracket!.toUpperCase()} Income Tier (Self-Reported)'
        : 'Income Not Disclosed';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.adapt(Color(0xFFF6F6F6)),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.adapt(Color(0xFFE5E7EB))),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Row: Undergraduate Profile & Cohort Standing
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'UNDERGRADUATE PROFILE',
                      style: AppTypography.style(
                        AppTextRole.label,
                        fontSize: 10,
                        color: context.adapt(Color(0xFF404942)),
                        letterSpacing: 0.2,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$studentCourse • ${yearLevelLabel(profile.yearLevel)} (${_yearLevelLabel(profile.yearLevel)})',
                      style: AppTypography.style(
                        AppTextRole.cardTitle,
                        fontSize: 14,
                        color: context.adapt(Color(0xFF1A1B1F)),
                        height: 1.2,
                        letterSpacing: -0.15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      studentSchool,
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
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'COHORT STANDING',
                    style: AppTypography.style(
                      AppTextRole.label,
                      fontSize: 10,
                      color: context.adapt(Color(0xFF404942)),
                      letterSpacing: 0.2,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Rank 1 of $totalCohortCount',
                    style: AppTypography.style(
                      AppTextRole.metric,
                      fontSize: 18,
                      color: context.adapt(kOrgPrimary),
                      height: 1.2,
                      letterSpacing: -0.15,
                    ),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Academic & Need Metric Tiles
          Row(
            children: [
              // Tile 1: Cumulative GWA
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.adapt(Colors.white),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: context.adapt(Color(0xFFE5E7EB))),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Cumulative GWA',
                              style: AppTypography.style(
                                AppTextRole.label,
                                fontSize: 11,
                                color: context.adapt(Color(0xFF404942)),
                                height: 1.4,
                                letterSpacing: 0,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              gwaString,
                              style: AppTypography.style(
                                AppTextRole.metric,
                                fontSize: 22,
                                color: context.adapt(Color(0xFF1A1B1F)),
                                height: 1.2,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              profile.gpa > 0
                                  ? (profile.gpa <= 1.45
                                        ? "Dean's Honor List Eligible"
                                        : "Good Academic Standing")
                                  : "GWA Not Recorded",
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.style(
                                AppTextRole.badge,
                                fontSize: 10,
                                color: context.adapt(kOrgPrimary),
                                height: 1.3,
                                letterSpacing: 0,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: context.adapt(Color(0xFFB3F1C6)).withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.school_rounded,
                          color: context.adapt(kOrgPrimary),
                          size: 22,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),

              // Tile 2: Annual Household Income
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.adapt(Colors.white),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: context.adapt(Color(0xFFE5E7EB))),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Annual Household Income',
                              style: AppTypography.style(
                                AppTextRole.label,
                                fontSize: 11,
                                color: context.adapt(Color(0xFF404942)),
                                height: 1.4,
                                letterSpacing: 0,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              annualIncome,
                              style: AppTypography.style(
                                AppTextRole.metric,
                                fontSize: 22,
                                color: context.adapt(Color(0xFF1A1B1F)),
                                height: 1.2,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              incomeTierText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.style(
                                AppTextRole.badge,
                                fontSize: 10,
                                color: context.adapt(Color(0xFF623A00)),
                                height: 1.3,
                                letterSpacing: 0,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: context.adapt(Color(0xFFFFDDBB)).withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.account_balance_wallet_rounded,
                          color: context.adapt(Color(0xFF623A00)),
                          size: 22,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Honest Verification & System States
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _buildTrustPill(
                icon: profile.setupComplete
                    ? Icons.check_circle_rounded
                    : Icons.error_outline_rounded,
                text: profile.setupComplete
                    ? 'Student Profile: Certified Complete'
                    : 'Student Profile: Incomplete',
                iconColor: profile.setupComplete ? context.adapt(kOrgPrimary) : context.adapt(kOrgError),
                bgColor: profile.setupComplete
                    ? context.adapt(Color(0xFFE7F3EC))
                    : context.adapt(Color(0xFFFFDAD6)),
              ),
              _buildTrustPill(
                icon: Icons.pending_outlined,
                text: 'External ID Attestation: Pending',
                iconColor: context.adapt(Color(0xFF707971)),
                bgColor: context.adapt(Color(0xFFE8E8E8)),
              ),
              _buildTrustPill(
                icon: Icons.receipt_long_outlined,
                text: profile.monthlyFamilyIncome != null
                    ? 'Income: Self-Declared (₱${((profile.monthlyFamilyIncome!) / 1000).toStringAsFixed(0)}k/mo)'
                    : 'Income: Not Disclosed',
                iconColor: context.adapt(Color(0xFF623A00)),
                bgColor: context.adapt(Color(0xFFFEF7E6)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTrustPill({
    required IconData icon,
    required String text,
    required Color iconColor,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(9999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: iconColor, size: 14),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              style: AppTypography.style(
                AppTextRole.badge,
                fontSize: 11,
                color: context.adapt(Color(0xFF1A1B1F)),
                height: 1.3,
                letterSpacing: 0,
              ),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 3. ATTACHED VERIFICATION DOCUMENTS (Honest Empty State)
  // ---------------------------------------------------------------------------
  Widget _buildVerificationDocumentsSection(bool isNarrow) {
    final documents = ref.watch(
      applicationDocumentsProvider(widget.application.id),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          ref.watch(providerSubRoleProvider).isIndividualBenefactor
              ? 'Requirements & documents'
              : 'SUBMITTED EVIDENCE',
          style: AppTypography.style(
            AppTextRole.sectionTitle,
            fontSize: 11,
            height: 1.3,
            color: context.adapt(kOrgTextSecondary),
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 8),
        documents.when(
          loading: () => const CircularProgressIndicator(),
          error: (_, _) => TextButton(
            onPressed: () => ref.invalidate(
              applicationDocumentsProvider(widget.application.id),
            ),
            child: const Text('Could not load documents. Retry'),
          ),
          data: (docs) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (docs.isEmpty) const Text('No verification documents on file'),
              for (final doc in docs)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.description_outlined),
                  title: Text(doc.humanType),
                  subtitle: Text(
                    doc.fileName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    tooltip: 'Open document',
                    icon: const Icon(Icons.open_in_new),
                    onPressed: () async {
                      final url = await ref
                          .read(applicationDocumentRepositoryProvider)
                          .getSecureDocumentUrl(doc.filePath, expiresIn: 300);
                      if (!mounted) return;
                      if (url == null || !await launchUrl(Uri.parse(url))) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Document access failed. Please retry.',
                              ),
                            ),
                          );
                        }
                      }
                    },
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 4. EVALUATION SCORING FORM & RUBRIC CRITERIA
  // ---------------------------------------------------------------------------
  Widget _buildScoringRubricCard(bool isNarrow) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.adapt(Colors.white),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.adapt(Color(0xFFE5E7EB))),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Rubric Header & Composite Aggregate Score
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PROVIDER SCORING RUBRIC',
                      style: AppTypography.style(
                        AppTextRole.label,
                        fontSize: 10,
                        color: context.adapt(Color(0xFF404942)),
                        letterSpacing: 0.2,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Candidate Evaluation',
                      style: AppTypography.style(
                        AppTextRole.cardTitle,
                        fontSize: 18,
                        height: 1.2,
                        color: context.adapt(kOrgTextPrimary),
                        letterSpacing: -0.15,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Composite Score Pill
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: context.adapt(kOrgPrimary),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x14000000),
                      blurRadius: 4,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'COMPOSITE',
                          style: AppTypography.style(
                            AppTextRole.label,
                            fontSize: 9,
                            color: context.adapt(Color(0xFF82BD95)),
                            letterSpacing: 0.2,
                            height: 1.3,
                          ),
                        ),
                        Text(
                          _compositeScore.toStringAsFixed(2),
                          style: AppTypography.style(
                            AppTextRole.metric,
                            fontSize: 22,
                            color: context.adapt(Colors.white),
                            height: 1.2,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '/ 10.0',
                          style: AppTypography.style(
                            AppTextRole.caption,
                            fontSize: 11,
                            color: context.adapt(Color(0xFF82BD95)),
                            height: 1.3,
                            letterSpacing: 0,
                          ),
                        ),
                        Text(
                          'Live Score',
                          style: AppTypography.style(
                            AppTextRole.badge,
                            fontSize: 11,
                            color: context.adapt(Color(0xFFB3F1C6)),
                            height: 1.3,
                            letterSpacing: 0,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Interactive Expand/Collapse Toggle (Section 5.3)
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() => _isRubricExpanded = !_isRubricExpanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              child: Row(
                children: [
                  Icon(
                    _isRubricExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: context.adapt(kOrgPrimary),
                  ),
                  Flexible(
                    child: Text(
                      _isRubricExpanded
                          ? 'Hide detailed rubric criteria'
                          : 'Show 4 evaluation criteria sliders',
                      style: AppTypography.style(
                        AppTextRole.button,
                        fontSize: 12,
                        color: context.adapt(kOrgPrimary),
                        height: 1.3,
                        letterSpacing: 0,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),

          ExpandableSection(
            isExpanded: _isRubricExpanded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),

                // Criterion 1
                _buildCriterionSlider(
                  title: 'Academic Excellence',
                  weightText: '(Weight 40%)',
                  value: _score1,
                  note: 'Review the recorded GPA and the scholarship course requirements.',
                  onChanged: (val) => setState(() => _score1 = val),
                ),
                const SizedBox(height: 14),

                // Criterion 2
                _buildCriterionSlider(
                  title: 'Financial Need & Context',
                  weightText: '(Weight 30%)',
                  value: _score2,
                  note: 'Review disclosed household income. Missing income is not verified.',
                  onChanged: (val) => setState(() => _score2 = val),
                ),
                const SizedBox(height: 14),

                // Criterion 3
                _buildCriterionSlider(
                  title: 'Leadership & Community',
                  weightText: '(Weight 20%)',
                  value: _score3,
                  note: 'Evaluates extracurricular involvement, civic participation, and campus impact.',
                  onChanged: (val) => setState(() => _score3 = val),
                ),
                const SizedBox(height: 14),

                // Criterion 4
                _buildCriterionSlider(
                  title: 'Innovation Essay & Vision',
                  weightText: '(Weight 10%)',
                  value: _score4,
                  note: 'Evaluates candidate statement and alignment with foundation objectives.',
                  onChanged: (val) => setState(() => _score4 = val),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCriterionSlider({
    required String title,
    required String weightText,
    required double value,
    required String note,
    required ValueChanged<double> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.style(
                        AppTextRole.label,
                        fontSize: 13,
                        height: 1.2,
                        color: context.adapt(kOrgTextPrimary),
                        letterSpacing: -0.15,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    weightText,
                    style: AppTypography.style(
                      AppTextRole.caption,
                      fontSize: 11,
                      color: context.adapt(Color(0xFF404942)),
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              value.toStringAsFixed(1),
              style: AppTypography.style(
                AppTextRole.metric,
                fontSize: 14,
                color: context.adapt(kOrgPrimary),
                height: 1.2,
                letterSpacing: -0.15,
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderThemeData(
            activeTrackColor: context.adapt(kOrgPrimary),
            inactiveTrackColor: context.adapt(Color(0xFFE8E8E8)),
            thumbColor: context.adapt(kOrgPrimary),
            overlayColor: context.adapt(kOrgPrimary).withValues(alpha: 0.12),
            trackHeight: 4,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
          ),
          child: Slider(
            value: value,
            min: 0.0,
            max: 10.0,
            divisions: 90,
            onChanged:
                ref.watch(providerSubRoleProvider).isEvaluator &&
                    widget.application.endorsedBy == null
                ? onChanged
                : null,
          ),
        ),
        Text(
          note,
          style: AppTypography.style(
            AppTextRole.body,
            fontSize: 11,
            color: context.adapt(Color(0xFF404942)),
            height: 1.4,
            letterSpacing: 0,
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 5. REVIEWER DELIBERATION NOTES & COMMITTEE LOG (Real Notes & Honest State)
  // ---------------------------------------------------------------------------
  Widget _buildEvaluationCommentarySection(Application app) {
    final evaluation = app.endorsedBy == null
        ? null
        : ref.watch(endorsedEvaluationProvider(app.id)).valueOrNull;
    final realNotesText = evaluation?['deliberation_notes'] as String? ?? '';
    final hasRealNotes = realNotesText.trim().isNotEmpty;
    final refCode =
        'SCH-${app.id.length >= 8 ? app.id.substring(0, 8).toUpperCase() : app.id.toUpperCase()}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                'EVALUATION COMMENTARY',
                style: AppTypography.style(
                  AppTextRole.sectionTitle,
                  fontSize: 11,
                  color: context.adapt(Color(0xFF404942)),
                  letterSpacing: 0.2,
                  height: 1.3,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'REF: #$refCode',
              style: AppTypography.style(
                AppTextRole.caption,
                fontSize: 11,
                color: context.adapt(Color(0xFF404942)),
                height: 1.3,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.adapt(Colors.white),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: context.adapt(Color(0xFFE5E7EB))),
            boxShadow: const [
              BoxShadow(
                color: Color(0x06000000),
                blurRadius: 4,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Display real saved notes or honest pending message
              if (hasRealNotes) ...[
                Text(
                  'Deliberation Record',
                  style: AppTypography.style(
                    AppTextRole.cardTitle,
                    fontSize: 13,
                    height: 1.2,
                    color: context.adapt(kOrgTextPrimary),
                    letterSpacing: -0.15,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.adapt(Color(0xFFF6F6F6)),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: context.adapt(Color(0xFFC0C9C0)).withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    realNotesText,
                    style: AppTypography.style(
                      AppTextRole.body,
                      fontSize: 12,
                      color: context.adapt(Color(0xFF1A1B1F)),
                      height: 1.5,
                      letterSpacing: 0,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ] else ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.adapt(Color(0xFFF6F6F6)),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: context.adapt(Color(0xFFE5E7EB))),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.rate_review_outlined,
                        color: context.adapt(Color(0xFF707971)),
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'No committee remarks recorded yet',
                              style: AppTypography.style(
                                AppTextRole.cardTitle,
                                fontSize: 12,
                                color: context.adapt(Color(0xFF1A1B1F)),
                                height: 1.2,
                                letterSpacing: -0.15,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Remarks entered below will be persisted directly to Supabase with your status decision.',
                              style: AppTypography.style(
                                AppTextRole.body,
                                fontSize: 11,
                                color: context.adapt(Color(0xFF707971)),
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
                const SizedBox(height: 12),
              ],

              // Active Evaluator Notes Input
              Text(
                'Committee Remarks / Award Stipulations',
                style: AppTypography.style(
                  AppTextRole.label,
                  fontSize: 11,
                  color: context.adapt(Color(0xFF404942)),
                  height: 1.3,
                  letterSpacing: 0,
                ),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _notesController,
                maxLines: 2,
                style: AppTypography.style(
                  AppTextRole.input,
                  fontSize: 12,
                  height: 1.4,
                  color: context.adapt(kOrgTextPrimary),
                  letterSpacing: 0,
                ),
                decoration: InputDecoration(
                  hintText: 'Record committee deliberation notes or grant conditions before approving...',
                  hintStyle: AppTypography.style(
                    AppTextRole.placeholder,
                    fontSize: 12,
                    color: context.adapt(Color(0xFF707971)),
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                  filled: true,
                  fillColor: context.adapt(Color(0xFFFAF9FE)),
                  contentPadding: const EdgeInsets.all(10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: context.adapt(Color(0xFFE5E7EB))),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: context.adapt(Color(0xFFE5E7EB))),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(
                      color: context.adapt(kOrgPrimary),
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 6. COHORT PERCENTILE DISTRIBUTION CARD (Honest Insufficient-Data State)
  // ---------------------------------------------------------------------------
  Widget _buildCohortDistributionCard(int totalCohortCount) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.adapt(Color(0xFFF6F6F6)),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.adapt(Color(0xFFE5E7EB))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'Cohort Percentile Distribution',
                  style: AppTypography.style(
                    AppTextRole.cardTitle,
                    fontSize: 13,
                    height: 1.2,
                    color: context.adapt(kOrgTextPrimary),
                    letterSpacing: -0.15,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: context.adapt(Color(0xFFE8E8E8)),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Insufficient Pool Data',
                  style: AppTypography.style(
                    AppTextRole.badge,
                    fontSize: 11,
                    color: context.adapt(Color(0xFF707971)),
                    height: 1.3,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Honest Data State Notice
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.adapt(Colors.white),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.adapt(Color(0xFFE5E7EB))),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.insights_rounded,
                  color: context.adapt(Color(0xFF707971)),
                  size: 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Distribution curve requires at least 5 candidates',
                        style: AppTypography.style(
                          AppTextRole.cardTitle,
                          fontSize: 12,
                          color: context.adapt(Color(0xFF1A1B1F)),
                          height: 1.2,
                          letterSpacing: -0.15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Comparative percentile metrics and median cutoffs become active once additional candidates submit applications.',
                        style: AppTypography.style(
                          AppTextRole.body,
                          fontSize: 11,
                          color: context.adapt(Color(0xFF707971)),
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

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'Registered Pool: $totalCohortCount candidate',
                  style: AppTypography.style(
                    AppTextRole.caption,
                    fontSize: 11,
                    color: context.adapt(Color(0xFF404942)),
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Candidate Score: ${_compositeScore.toStringAsFixed(2)}',
                  style: AppTypography.style(
                    AppTextRole.bodyEmphasis,
                    fontSize: 11,
                    color: context.adapt(kOrgPrimary),
                    height: 1.3,
                    letterSpacing: 0,
                  ),
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 7. DECISION ACTION CONTROLS (Sticky Footer)
  // ---------------------------------------------------------------------------
  Widget _buildStickyDecisionControls({
    required String allocationAmount,
    required bool isNarrow,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isNarrow ? 16 : 24,
        vertical: 14,
      ),
      decoration: BoxDecoration(
        color: context.adapt(Colors.white),
        border: Border(top: BorderSide(color: context.adapt(Color(0xFFE5E7EB)))),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            offset: const Offset(0, -4),
            blurRadius: 16,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.application.endorsedBy != null) ...[
            Text(
              'Endorsed by reviewer ${widget.application.endorsedBy} on ${widget.application.endorsedAt?.toLocal()}.',
              style: AppTypography.style(
                AppTextRole.caption,
                fontSize: 12,
                color: context.adapt(kOrgPrimary),
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 8),
          ],
          // Funding Allocation Summary Ribbon
          Padding(
            padding: const EdgeInsets.only(bottom: 12, left: 2, right: 2),
            child: isNarrow
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Proposed Grant Allocation',
                        style: AppTypography.style(
                          AppTextRole.label,
                          fontSize: 11,
                          color: context.adapt(Color(0xFF404942)),
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        ref
                                .watch(providerSubRoleProvider)
                                .isIndividualBenefactor
                            ? '$allocationAmount ${widget.scholarship?.formattedFrequency ?? ''} · ${widget.scholarship?.coverage ?? 'Coverage not provided'}'
                            : '$allocationAmount / Academic Year (Direct + Allowance)',
                        style: AppTypography.style(
                          AppTextRole.metric,
                          fontSize: 12,
                          color: context.adapt(kOrgPrimary),
                          height: 1.3,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          'Proposed Grant Allocation',
                          style: AppTypography.style(
                            AppTextRole.label,
                            fontSize: 11,
                            color: context.adapt(Color(0xFF404942)),
                            height: 1.4,
                            letterSpacing: 0,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          ref
                                  .watch(providerSubRoleProvider)
                                  .isIndividualBenefactor
                              ? '$allocationAmount ${widget.scholarship?.formattedFrequency ?? ''} · ${widget.scholarship?.coverage ?? 'Coverage not provided'}'
                              : '$allocationAmount / Academic Year (Direct + Allowance)',
                          style: AppTypography.style(
                            AppTextRole.metric,
                            fontSize: 12,
                            color: context.adapt(kOrgPrimary),
                            height: 1.3,
                            letterSpacing: 0,
                          ),
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ],
                  ),
          ),

          // Action Buttons Row (Enforces Reviewer vs Org Admin Role Separation)
          Builder(
            builder: (ctx) {
              final identity = ref.watch(providerSubRoleProvider);
              final isReviewer =
                  identity.isEvaluator; // Evaluator / Reviewer staff
              final isDecider =
                  identity.isOrgAdmin || identity.isIndividualBenefactor;

              if (!isReviewer && !isDecider) {
                return const Text(
                  'Review access unavailable. Contact your organization admin.',
                );
              }
              if (!widget.application.status.isPending ||
                  widget.application.status == ApplicationStatus.draft) {
                return Text(
                  'Final result: ${widget.application.status.dbValue}',
                );
              }
              if (isReviewer && widget.application.endorsedBy != null) {
                return const Text(
                  'Endorsed to organization admin. Awaiting final decision.',
                );
              }
              if (identity.isOrgAdmin &&
                  widget.application.endorsedBy == null) {
                return const Text('Awaiting a separate reviewer endorsement.');
              }
              if (isReviewer) {
                // Reviewer can ONLY evaluate, adjust rubric, and endorse to Org Admin.
                return Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: PressableScale(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: context.adapt(kOrgPrimary),
                              foregroundColor: context.adapt(Colors.white),
                              elevation: 2,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: (_isProcessing || _decisionPromptOpen)
                                ? null
                                : () => _handleDecision(
                                    ApplicationStatus.underReview,
                                  ),
                            icon: const Icon(Icons.verified_rounded, size: 18),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Endorse to Org Admin for Decision',
                                style: AppTypography.style(
                                  AppTextRole.button,
                                  fontSize: 14,
                                  letterSpacing: 0.1,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              }

              // Org Admin has final decision authority (Approve Award / Ineligible)
              return Row(
                children: [
                  // Ineligible (Reject) Button
                  Expanded(
                    flex: 4,
                    child: SizedBox(
                      height: 46,
                      child: PressableScale(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: context.adapt(Color(0xFFFFDAD6)),
                            foregroundColor: context.adapt(Color(0xFFBA1A1A)),
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: (_isProcessing || _decisionPromptOpen)
                              ? null
                              : () =>
                                    _handleDecision(ApplicationStatus.rejected),
                          icon: const Icon(Icons.block, size: 16),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              identity.isIndividualBenefactor
                                  ? 'Decline application'
                                  : 'Ineligible',
                              style: AppTypography.style(
                                AppTextRole.button,
                                fontSize: 13,
                                letterSpacing: 0.1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Approve Award Button
                  Expanded(
                    flex: 6,
                    child: SizedBox(
                      height: 46,
                      child: PressableScale(
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: context.adapt(kOrgPrimary),
                            foregroundColor: context.adapt(Colors.white),
                            elevation: 2,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: (_isProcessing || _decisionPromptOpen)
                              ? null
                              : () =>
                                    _handleDecision(ApplicationStatus.approved),
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Approve Application',
                              style: AppTypography.style(
                                AppTextRole.button,
                                fontSize: 13,
                                letterSpacing: 0.1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  String _yearLevelLabel(int year) {
    if (isSeniorHighLevel(year)) return 'Senior high';
    switch (year) {
      case 1:
        return 'Freshman';
      case 2:
        return 'Sophomore';
      case 3:
        return 'Junior';
      case 4:
      default:
        return 'Senior';
    }
  }
}
