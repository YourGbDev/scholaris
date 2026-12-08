// lib/features/applications/presentation/submission_confirmation_receipt_screen.dart
//
// Submission Confirmation Receipt Screen matching Stitch design specification
// `design-reference/stitch_scholaris_mobile_app/scholaris_submission_confirmation_receipt/code.html`.
//
// Features:
// 1. Celebratory Hero Banner with pulsating badge & sealed status
// 2. Official Digital Tracking Receipt Card with copyable Reference ID & SHA-256 vault record
// 3. Evaluation Roadmap with 4-stage review milestones
// 4. Momentum anchor encouraging multiple applications
// 5. Direct navigation to Application Tracker & Student Dashboard

import 'package:scholaris/shared/widgets/scholaris_mark.dart';
import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:scholaris/features/home/presentation/home_screen.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/shared/theme/app_motion.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/widgets/mascot_pose_view.dart';
import 'package:scholaris/shared/widgets/responsive_container.dart';

class SubmissionConfirmationReceiptScreen extends ConsumerStatefulWidget {
  const SubmissionConfirmationReceiptScreen({
    super.key,
    required this.scholarship,
    this.receiptId,
  });

  final Scholarship scholarship;
  final String? receiptId;

  @override
  ConsumerState<SubmissionConfirmationReceiptScreen> createState() =>
      _SubmissionConfirmationReceiptScreenState();
}

class _SubmissionConfirmationReceiptScreenState
    extends ConsumerState<SubmissionConfirmationReceiptScreen> {
  bool _copied = false;
  final DateTime _openedAt = DateTime.now();

  void _copyReceiptId() {
    final rid = widget.receiptId;
    if (rid == null || rid.trim().isEmpty) return;
    Clipboard.setData(ClipboardData(text: rid));
    setState(() => _copied = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Receipt identifier copied.'),
        duration: Duration(seconds: 2),
      ),
    );
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  void _navigateToTracker() {
    ref.read(homeTabIndexProvider.notifier).selectTab(2);
    if (context.canPop()) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
    context.go('/home');
  }

  void _navigateToDashboard() {
    ref.read(homeTabIndexProvider.notifier).selectTab(0);
    if (context.canPop()) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
    context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final userName =
        (profile?.fullName != null && profile!.fullName.trim().isNotEmpty)
        ? profile.fullName.trim()
        : null;
    final userSchool =
        (profile?.school != null && profile!.school!.trim().isNotEmpty)
        ? profile.school!.trim()
        : null;

    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: AppBar(
        backgroundColor: context.adapt(Colors.white),
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: context.colors.onSurface),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: context.colors.brand,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: ExcludeSemantics(
                  child: ScholarisMark(color: context.colors.onBrand, size: 23),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Scholaris',
                    style: AppTypography.style(
                      AppTextRole.label,
                      fontSize: 15,
                      color: context.adapt(kPrimaryDark),
                      height: 1.25,
                      letterSpacing: 0,
                    ),
                  ),
                  Text(
                    'Submission receipt',
                    style: AppTypography.style(
                      AppTextRole.label,
                      fontSize: 12,
                      color: context.adapt(kOnSurfaceVariant),
                      letterSpacing: 0,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: ResponsiveContainer(
        child: ListView(
          physics: const AppleBouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
          children: [
            // SECTION 1: Celebratory Hero Banner
            StaggeredListItem(index: 0, child: _buildCelebratoryHeroBanner()),
            const SizedBox(height: 24),

            // SECTION 2: Official Digital Tracking Receipt Card
            StaggeredListItem(
              index: 1,
              child: _buildDigitalReceiptCard(
                userName: userName,
                userSchool: userSchool,
              ),
            ),
            const SizedBox(height: 24),

            // SECTION 3: Review Timeline Milestones (Evaluation Roadmap)
            StaggeredListItem(index: 2, child: _buildEvaluationRoadmapCard()),
            const SizedBox(height: 24),

            // SECTION 4: Action Navigation Controls
            StaggeredListItem(index: 3, child: _buildActionControls()),
          ],
        ),
      ),
    );
  }

  // --- SECTION 1: Celebratory Hero Banner -----------------------------------
  Widget _buildCelebratoryHeroBanner() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [context.adapt(Color(0xFF0F4D2E)), context.adapt(Color(0xFF00351C))],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.circular(kRadiusCard),
        boxShadow: const [
          BoxShadow(
            color: Color(0x290F4D2E),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        children: [
          // Milestone Badge with glow
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: context.adapt(Colors.white).withValues(alpha: 0.15),
              border: Border.all(
                color: context.adapt(Color(0xFFB3F1C6)).withValues(alpha: 0.35),
                width: 2,
              ),
            ),
            child: Center(
              child: Icon(
                Icons.verified_rounded,
                size: 34,
                color: context.adapt(Color(0xFFB3F1C6)),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Badge: PACKET SECURED & SEALED
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: context.adapt(Color(0xFFB3F1C6)).withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: context.adapt(Color(0xFFB3F1C6)),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'Packet secured and sealed',
                  style: AppTypography.style(
                    AppTextRole.badge,
                    fontSize: 12,
                    color: context.adapt(Color(0xFFB3F1C6)),
                    letterSpacing: 0,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
          // Mascot Celebrating Hero Focal Point
          const MascotPoseView(pose: MascotPose.celebrating, height: 155),
          const SizedBox(height: 12),

          // Headline
          Text(
            'Application successfully submitted!',
            textAlign: TextAlign.center,
            style: AppTypography.style(
              AppTextRole.screenTitle,
              fontSize: 20,
              color: context.adapt(Colors.white),
              letterSpacing: -0.2,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 6),

          // Subtitle
          Text(
            'Your packet is officially logged and queued for the ${widget.scholarship.provider ?? "the provider"} review panel.',
            textAlign: TextAlign.center,
            style: AppTypography.style(
              AppTextRole.subtitle,
              fontSize: 13,
              color: context.adapt(Color(0xFF82BD95)),
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 12),

          // Timestamp Pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: context.adapt(Colors.white).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.schedule_rounded,
                  size: 14,
                  color: context.adapt(Color(0xFFE6EDE8)),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    _receiptTimestamp(_openedAt),
                    style: AppTypography.style(
                      AppTextRole.caption,
                      fontSize: 12,
                      color: context.adapt(Colors.white),
                      height: 1.25,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Accessible Status Tag for tests
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: context.adapt(Colors.white).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              'Application submitted',
              style: AppTypography.style(
                AppTextRole.caption,
                fontSize: 12,
                color: context.adapt(Color(0xFFB3F1C6)),
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --- SECTION 2: Official Digital Tracking Receipt Card -------------------
  Widget _buildDigitalReceiptCard({
    required String? userName,
    required String? userSchool,
  }) {
    return Container(
      decoration: context.colors.cardDecoration,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Institutional Dossier & Valid Badge
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: context.adapt(kSurfaceContainer),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.receipt_long_rounded,
                      size: 20,
                      color: context.colors.brand,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Institutional dossier',
                        style: AppTypography.style(
                          AppTextRole.label,
                          fontSize: 12,
                          color: context.adapt(kOnSurfaceVariant),
                          letterSpacing: 0.5,
                          height: 1.25,
                        ),
                      ),
                      Text(
                        'Digital submission token',
                        style: AppTypography.style(
                          AppTextRole.cardTitle,
                          fontSize: 15,
                          color: context.colors.onSurface,
                          height: 1.25,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: context.adapt(kPrimaryFixed),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Valid',
                  style: AppTypography.style(
                    AppTextRole.badge,
                    fontSize: 12,
                    color: context.adapt(kOnPrimaryFixedVariant),
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Reference Identifier Box with Copy Action
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: context.adapt(kSurfaceContainerLow),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Reference identifier',
                        style: AppTypography.style(
                          AppTextRole.label,
                          fontSize: 12,
                          color: context.adapt(kOnSurfaceVariant),
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        (widget.receiptId != null &&
                                widget.receiptId!.trim().isNotEmpty)
                            ? widget.receiptId!
                            : 'Receipt ID unavailable',
                        style: AppTypography.style(
                          AppTextRole.bodyEmphasis,
                          fontSize: 13,
                          color:
                              (widget.receiptId != null &&
                                  widget.receiptId!.trim().isNotEmpty)
                              ? context.colors.onSurface
                              : context.adapt(kOnSurfaceVariant),
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.receiptId != null &&
                    widget.receiptId!.trim().isNotEmpty)
                  PressableScale(
                    child: IconButton(
                      tooltip: 'Copy tracking ID',
                      icon: Icon(
                        _copied
                            ? Icons.done_rounded
                            : Icons.content_copy_rounded,
                        size: 18,
                        color: _copied ? context.colors.brand : context.adapt(kSecondary),
                      ),
                      onPressed: _copyReceiptId,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Details Grid
          _receiptRow(
            label: 'Grant opportunity',
            value: widget.scholarship.title,
            valueRole: AppTextRole.cardTitle,
          ),
          const Divider(height: 14),
          _receiptRow(
            label: 'Award value',
            value: widget.scholarship.formattedAmount,
            subvalue: widget.scholarship.formattedFrequency,
            valueColor: context.colors.brand,
            valueRole: AppTextRole.metric,
          ),
          const Divider(height: 14),
          _receiptRow(
            label: 'Provider',
            value: widget.scholarship.provider ?? 'Provider',
          ),
          const Divider(height: 14),
          _receiptRow(
            label: 'Applicant',
            value: (userName != null && userName.isNotEmpty)
                ? userName
                : 'Profile unavailable',
            subvalue: userSchool,
          ),
        ],
      ),
    );
  }

  Widget _receiptRow({
    required String label,
    required String value,
    String? subvalue,
    Color? valueColor,
    AppTextRole valueRole = AppTextRole.label,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: AppTypography.style(
            AppTextRole.label,
            fontSize: 12,
            color: context.adapt(kOnSurfaceVariant),
            height: 1.4,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                value,
                textAlign: TextAlign.end,
                style: AppTypography.style(
                  valueRole,
                  fontSize: 13,
                  color: valueColor ?? context.colors.onSurface,
                  height: 1.25,
                  letterSpacing: 0,
                ),
              ),
              if (subvalue != null)
                Text(
                  subvalue,
                  textAlign: TextAlign.end,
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
      ],
    );
  }

  // --- SECTION 3: Review Timeline Milestones --------------------------------
  Widget _buildEvaluationRoadmapCard() {
    return Container(
      decoration: context.colors.cardDecoration,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.account_tree_rounded,
                    size: 20,
                    color: context.colors.brand,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Evaluation roadmap',
                    style: AppTypography.style(
                      AppTextRole.cardTitle,
                      fontSize: 15,
                      color: context.colors.onSurface,
                      height: 1.25,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          _roadmapStep(
            icon: Icons.check_rounded,
            iconBg: context.colors.brand,
            iconColor: context.adapt(Colors.white),
            title: 'Application submitted',
            tag: 'Done',
            tagBg: context.adapt(kPrimaryFixed),
            tagColor: context.adapt(kOnPrimaryFixedVariant),
            caption: 'Your packet has been sent to ${widget.scholarship.provider ?? 'the provider'}.',
            isFirst: true,
          ),
          _roadmapStep(
            icon: Icons.circle_outlined,
            iconBg: context.adapt(kSurfaceContainerHighest),
            iconColor: context.adapt(kOutline),
            title: 'Provider review',
            caption: 'Timing is set by the provider. Check the tracker for changes.',
            opacity: 0.7,
          ),
          _roadmapStep(
            icon: Icons.circle_outlined,
            iconBg: context.adapt(kSurfaceContainerHighest),
            iconColor: context.adapt(kOutline),
            title: 'Decision',
            caption: 'The result will appear in your Scholaris tracker and notifications.',
            isLast: true,
            opacity: 0.7,
          ),
          const SizedBox(height: 12),

          // Dispatch Guarantees Notice Box
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: context.adapt(kSurfaceContainerLow),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: context.adapt(kPrimaryFixed).withValues(alpha: 0.5),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.notifications_active_outlined,
                    size: 18,
                    color: context.colors.brand,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Stay updated',
                        style: AppTypography.style(
                          AppTextRole.cardTitle,
                          fontSize: 12,
                          color: context.adapt(kOnSurfaceVariant),
                          height: 1.25,
                          letterSpacing: 0,
                        ),
                      ),
                      Text(
                        'Status updates will appear in your tracker and notifications.',
                        style: AppTypography.style(
                          AppTextRole.caption,
                          fontSize: 12,
                          color: context.colors.onSurface,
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
    );
  }

  Widget _roadmapStep({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    String? tag,
    Color? tagBg,
    Color? tagColor,
    required String caption,
    bool isFirst = false,
    bool isLast = false,
    double opacity = 1.0,
  }) {
    return Opacity(
      opacity: opacity,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: iconBg,
                    shape: BoxShape.circle,
                  ),
                  child: Center(child: Icon(icon, size: 14, color: iconColor)),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(width: 2, color: context.adapt(kSurfaceContainerHighest)),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: AppTypography.style(
                              AppTextRole.cardTitle,
                              fontSize: 13,
                              color: context.colors.onSurface,
                              height: 1.25,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                        if (tag != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: tagBg ?? context.adapt(kSurfaceContainer),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              tag,
                              style: AppTypography.style(
                                AppTextRole.badge,
                                fontSize: 12,
                                color: tagColor ?? context.adapt(kOnSurfaceVariant),
                                height: 1.25,
                                letterSpacing: 0,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      caption,
                      style: AppTypography.style(
                        AppTextRole.caption,
                        fontSize: 12,
                        color: context.adapt(kOnSurfaceVariant),
                        height: 1.35,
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
    );
  }

  // --- SECTION 4: Action Navigation Controls --------------------------------
  Widget _buildActionControls() {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: PressableScale(
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: context.colors.brand,
                foregroundColor: context.adapt(Colors.white),
                minimumSize: const Size(44, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
              onPressed: _navigateToTracker,
              icon: const Icon(Icons.track_changes_rounded, size: 18),
              label: Text(
                'View in tracker',
                style: AppTypography.style(
                  AppTextRole.button,
                  fontSize: 13,
                  height: 1.25,
                  letterSpacing: 0,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: PressableScale(
            child: FilledButton.tonal(
              style: FilledButton.styleFrom(
                backgroundColor: context.adapt(kSurfaceContainer),
                foregroundColor: context.adapt(kSecondary),
                minimumSize: const Size(44, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _navigateToDashboard,
              child: Text(
                'Back to home',
                style: AppTypography.style(
                  AppTextRole.button,
                  fontSize: 13,
                  height: 1.25,
                  letterSpacing: 0,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

String _receiptTimestamp(DateTime t) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final hour12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final minute = t.minute.toString().padLeft(2, '0');
  final suffix = t.hour >= 12 ? 'PM' : 'AM';
  return '${months[t.month - 1]} ${t.day}, ${t.year} • $hour12:$minute $suffix';
}
