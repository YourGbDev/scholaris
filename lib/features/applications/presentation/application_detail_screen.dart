import 'package:scholaris/shared/theme/app_typography.dart';

import 'student_support_concerns.dart';
import 'student_support_receipts.dart';
// lib/features/applications/presentation/application_detail_screen.dart
//
// First-class application-level detail surface. Reached by tapping an
// application card in the tracking surface; it focuses on the application
// itself (status, application date, scholarship deadline, notes) rather than
// the scholarship, while still providing a clear path back to the scholarship
// detail.
//
// Rebuilt to match Stitch design language with crisp white cards, 16px corner
// radius, and subtle borders.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:scholaris/features/applications/models/application.dart';
import 'package:scholaris/features/applications/providers/application_document_provider.dart';
import 'package:scholaris/features/applications/presentation/widgets/document_upload_sheet.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/applications/repositories/application_repository.dart';

import 'application_decision_letter.dart';

import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/features/scholarships/presentation/scholarship_detail_screen.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:go_router/go_router.dart';
import 'package:scholaris/shared/theme/app_motion.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/utils/constants.dart';
import 'package:scholaris/shared/widgets/mascot_pose_view.dart';
import 'package:scholaris/shared/widgets/primary_button.dart';
import 'package:scholaris/shared/widgets/responsive_container.dart';
import 'package:scholaris/shared/widgets/state_views.dart';

import 'application_status_chip.dart';

class ApplicationDetailScreen extends ConsumerWidget {
  const ApplicationDetailScreen({
    super.key,
    required this.applicationId,
    this.initial,
  });

  final String applicationId;
  final Application? initial;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: context.colors.canvas,
      appBar: AppBar(
        // Deep links open this screen with nothing to pop back to, so the
        // back button falls back to the tracker.
        leading: BackButton(
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              context.go('/tracker');
            }
          },
        ),
        title: const Text('Application'),
      ),
      body: ResponsiveContainer(child: _buildBody(context, ref)),
    );
  }

  Widget _buildBody(BuildContext context, WidgetRef ref) {
    final applicationsAsync = ref.watch(applicationsProvider);
    final scholarshipsAsync = ref.watch(scholarshipsProvider);

    return applicationsAsync.when(
      loading: () => const LoadingView(),
      error: (_, _) => ErrorView(
        message: 'Could not load your application.',
        onRetry: () => ref.invalidate(applicationsProvider),
      ),
      data: (applications) {
        final application =
            applications.where((a) => a.id == applicationId).firstOrNull ??
            initial;
        if (application == null) {
          return const EmptyView(
            icon: Icons.search_off_rounded,
            title: 'Application not found',
            message: 'This application is no longer available.',
          );
        }

        return scholarshipsAsync.when(
          loading: () => const LoadingView(),
          error: (_, _) => ErrorView(
            message: 'Could not load scholarship details.',
            onRetry: () => ref.invalidate(scholarshipsProvider),
          ),
          data: (all) {
            Scholarship? scholarship;
            for (final s in all) {
              if (s.id == application.scholarshipId) {
                scholarship = s;
                break;
              }
            }
            return _DetailBody(
              application: application,
              scholarship: scholarship,
            );
          },
        );
      },
    );
  }
}

class _DetailBody extends ConsumerStatefulWidget {
  const _DetailBody({required this.application, required this.scholarship});

  final Application application;
  final Scholarship? scholarship;

  @override
  ConsumerState<_DetailBody> createState() => _DetailBodyState();
}

class _DetailBodyState extends ConsumerState<_DetailBody> {
  late final TextEditingController _notesController;
  bool _savingNotes = false;
  bool _withdrawing = false;

  @override
  void initState() {
    super.initState();
    _notesController = TextEditingController(
      text: widget.application.notes ?? '',
    );
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _saveNotes() async {
    final notes = _notesController.text.trim();
    setState(() => _savingNotes = true);
    try {
      await ref
          .read(applicationsProvider.notifier)
          .updateNotes(widget.application.id, notes);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Notes saved.')));
    } on ApplicationNotAuthenticatedException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You must be signed in to save notes.')),
      );
    } on Exception {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save your notes. Try again.')),
      );
    } finally {
      if (mounted) setState(() => _savingNotes = false);
    }
  }

  Future<void> _confirmWithdraw() async {
    // Snapshot the palette: this body uses colors after awaits.
    final palette = context.colors;
    Color adaptNow(Color c) =>
        palette.isDark ? scholarisDarkVariant(c) : c;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: adaptNow(Colors.white),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kRadiusCard),
        ),
        title: const Text('Withdraw application?'),
        content: Text(
          'You are about to withdraw your application for '
          '"${widget.scholarship?.title ?? 'this scholarship'}". '
          'Withdrawal is permanent, but the application stays in your '
          'history under Withdrawn.',
        ),
        actions: [
          TextButton(
            key: const ValueKey('withdraw-cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const ValueKey('withdraw-confirm'),
            style: TextButton.styleFrom(foregroundColor: palette.error),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Withdraw'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _withdrawing = true);
    try {
      await ref
          .read(applicationsProvider.notifier)
          .withdraw(widget.application.id);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Application withdrawn.')));
    } on ApplicationWithdrawalException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This application can no longer be withdrawn.'),
        ),
      );
    } on ApplicationNotAuthenticatedException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You must be signed in to withdraw.')),
      );
    } on Exception catch (e, st) {
      debugPrint('[WITHDRAW ERROR] $e\n$st');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Couldn't withdraw right now. Try again later."),
        ),
      );
    } finally {
      if (mounted) setState(() => _withdrawing = false);
    }
  }

  void _openScholarship() {
    final scholarship = widget.scholarship;
    if (scholarship == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ScholarshipDetailScreen(
          scholarshipId: scholarship.id,
          initial: scholarship,
        ),
      ),
    );
  }

  void _openDecisionLetter(BuildContext context) {
    HapticFeedback.selectionClick();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ApplicationDecisionLetter(
          application: widget.application,
          scholarshipTitle: widget.scholarship?.title ?? 'Scholarship',
          providerName: widget.scholarship?.provider,
          studentName: ref.read(currentProfileProvider).valueOrNull?.fullName,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(applicationsProvider);
    ref.watch(currentProfileProvider);
    final application = widget.application;
    final scholarship = widget.scholarship;
    final scholarshipKnown = scholarship != null;

    return ListView(
      physics: const AppleBouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
      children: [
        if (scholarshipKnown)
          StaggeredListItem(
            index: 0,
            child: PressableScale(
              child: Semantics(
                button: true,
                label: 'View scholarship details',
                child: Material(
                  color: context.adapt(Colors.white),
                  borderRadius: BorderRadius.circular(kRadiusCard),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(kRadiusCard),
                    onTap: _openScholarship,
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: context.colors.cardDecoration,
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  scholarship.title,
                                  style: AppTypography.style(
                                    AppTextRole.screenTitle,
                                    fontSize: 17,
                                    color: context.colors.brand,
                                    height: 1.2,
                                    letterSpacing: -0.15,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  scholarship.provider ??
                                      'Scholarship provider',
                                  style: AppTypography.style(
                                    AppTextRole.subtitle,
                                    fontSize: 13,
                                    color: context.adapt(Color(0xFF404942)),
                                    height: 1.4,
                                    letterSpacing: 0,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: context.adapt(Color(0xFF707971)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          )
        else
          StaggeredListItem(
            index: 0,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: context.colors.cardDecoration,
              child: Text(
                'This scholarship is no longer active.',
                style: AppTypography.style(
                  AppTextRole.body,
                  fontSize: 13,
                  color: context.adapt(Color(0xFF404942)),
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
            ),
          ),
        const SizedBox(height: 24),
        if (application.status == ApplicationStatus.rejected) ...[
          StaggeredListItem(
            index: 1,
            child: _RejectedConsolingBanner(
              programName: scholarship?.title ?? 'Scholarship program',
              reason: application.notes,
            ),
          ),
          const SizedBox(height: 24),
        ],
        if (application.status == ApplicationStatus.approved ||
            application.status == ApplicationStatus.awarded) ...[
          StaggeredListItem(
            index: 1,
            child: _DecisionLetterCard(
              scholarshipTitle: scholarship?.title ?? 'Scholarship program',
              awarded: application.status == ApplicationStatus.awarded,
              onOpen: () => _openDecisionLetter(context),
            ),
          ),
          const SizedBox(height: 24),
        ],
        StaggeredListItem(
          index: 2,
          child: _StatusSection(application: application),
        ),
        if (application.status == ApplicationStatus.approved ||
            application.status == ApplicationStatus.awarded) ...[
          const SizedBox(height: 24),
          StudentSupportReceipts(applicationId: application.id),
        ],
        if (application.status == ApplicationStatus.draft &&
            scholarshipKnown) ...[
          const SizedBox(height: 24),
          StaggeredListItem(
            index: 3,
            child: _ContinueApplicationCard(onContinue: _openScholarship),
          ),
        ],
        const SizedBox(height: 24),
        StaggeredListItem(
          index: 4,
          child: _FactsCard(application: application, scholarship: scholarship),
        ),
        const SizedBox(height: 24),
        StaggeredListItem(
          index: 5,
          child: _SubmittedDocumentsCard(applicationId: application.id),
        ),
        const SizedBox(height: 24),
        StaggeredListItem(
          index: 6,
          child: _NotesCard(
            controller: _notesController,
            readOnly: !application.status.isPending,
            saving: _savingNotes,
            onSave: _saveNotes,
          ),
        ),
        const SizedBox(height: 24),
        StaggeredListItem(
          index: 7,
          child: application.status.isPending
              ? _WithdrawCard(
                  withdrawing: _withdrawing,
                  onWithdraw: _confirmWithdraw,
                )
              : _TerminalNote(application: application),
        ),
        if (application.status != ApplicationStatus.draft) ...[
          const SizedBox(height: 24),
          StudentSupportConcerns(applicationId: application.id),
        ],
      ],
    );
  }
}

class _StatusSection extends StatelessWidget {
  const _StatusSection({required this.application});

  final Application application;

  @override
  Widget build(BuildContext context) {
    final ui = ApplicationStatusUi.of(application.status, context: context);
    final isCelebratory =
        application.status == ApplicationStatus.approved ||
        application.status == ApplicationStatus.awarded;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: context.colors.cardDecoration,
      child: Row(
        children: [
          if (isCelebratory)
            const Padding(
              padding: EdgeInsets.only(right: 6),
              child: MascotPoseView(
                pose: MascotPose.celebrating,
                height: 48,
                width: 48,
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: ui.background,
                shape: BoxShape.circle,
              ),
              child: Icon(ui.icon, color: ui.foreground, size: 22),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Status',
                  style: AppTypography.style(
                    AppTextRole.label,
                    fontSize: 12,
                    color: context.adapt(Color(0xFF707971)),
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  ui.label,
                  style: AppTypography.style(
                    AppTextRole.badge,
                    fontSize: 15,
                    color: ui.foreground,
                    height: 1.2,
                    letterSpacing: -0.15,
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

class _DecisionLetterCard extends StatelessWidget {
  const _DecisionLetterCard({
    required this.scholarshipTitle,
    required this.onOpen,
    required this.awarded,
  });

  final String scholarshipTitle;
  final VoidCallback onOpen;
  final bool awarded;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: context.colors.cardDecoration.copyWith(
        border: Border.all(color: context.colors.brand, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const MascotPoseView(
                pose: MascotPose.celebrating,
                height: 52,
                width: 52,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: context.adapt(Color(0xFFDCF3E5)),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        awarded
                            ? 'Scholarship awarded'
                            : 'Application approved',
                        style: AppTypography.style(
                          AppTextRole.badge,
                          fontSize: 12,
                          color: context.adapt(Color(0xFF0F4D2E)),
                          letterSpacing: 0,
                          height: 1.25,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      awarded
                          ? 'Your scholarship has been awarded'
                          : 'Your application is approved',
                      style: AppTypography.style(
                        AppTextRole.cardTitle,
                        fontSize: 15,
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
          const SizedBox(height: 12),
          Text(
            'View your saved decision for $scholarshipTitle and contact your provider for the next steps.',
            style: AppTypography.style(
              AppTextRole.subtitle,
              fontSize: 13,
              color: context.adapt(Color(0xFF404942)),
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: PressableScale(
              child: FilledButton.icon(
                key: const ValueKey('view-decision-letter-btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: context.adapt(Color(0xFF0F4D2E)),
                  foregroundColor: context.adapt(Colors.white),
                  elevation: 0,
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: onOpen,
                icon: const Icon(Icons.description_outlined, size: 20),
                label: Text(
                  awarded ? 'View award certificate' : 'View approval letter',
                  textAlign: TextAlign.center,
                  style: AppTypography.style(
                    AppTextRole.button,
                    fontSize: 13,
                    letterSpacing: 0,
                    height: 1.25,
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

class _RejectedConsolingBanner extends StatelessWidget {
  const _RejectedConsolingBanner({required this.programName, this.reason});

  final String programName;
  final String? reason;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: context.colors.cardDecoration,
      child: Column(
        children: [
          const MascotPoseView(pose: MascotPose.consoling, height: 120),
          const SizedBox(height: 12),
          Text(
            '"Hindi ito ang katapusan."',
            textAlign: TextAlign.center,
            style: AppTypography.style(
              AppTextRole.cardTitle,
              fontSize: 19,
              color: context.adapt(Color(0xFF161C27)),
              height: 1.2,
              letterSpacing: -0.15,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            "This isn't the end of the road.",
            textAlign: TextAlign.center,
            style: AppTypography.style(
              AppTextRole.caption,
              fontSize: 13.5,
              color: context.adapt(Color(0xFF404942)),
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: context.colors.surfaceSubtle,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.colors.divider),
            ),
            child: Text(
              '$programName — Not selected',
              textAlign: TextAlign.center,
              style: AppTypography.style(
                AppTextRole.cardTitle,
                fontSize: 13,
                color: context.colors.onSurface,
                height: 1.2,
                letterSpacing: -0.15,
              ),
            ),
          ),
          if (reason != null && reason!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              reason!.trim(),
              textAlign: TextAlign.center,
              style: AppTypography.style(
                AppTextRole.body,
                fontSize: 12.5,
                color: context.adapt(Color(0xFF707971)),
                fontStyle: FontStyle.italic,
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: PressableScale(
              child: ElevatedButton(
                onPressed: () => context.go('/discover'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.colors.brand,
                  foregroundColor: context.adapt(Colors.white),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  'See other scholarships you may qualify for',
                  textAlign: TextAlign.center,
                  style: AppTypography.style(
                    AppTextRole.button,
                    fontSize: 13.5,
                    height: 1.25,
                    letterSpacing: 0,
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

class _FactsCard extends StatelessWidget {
  const _FactsCard({required this.application, required this.scholarship});

  final Application application;
  final Scholarship? scholarship;

  @override
  Widget build(BuildContext context) {
    final facts = <(IconData, String)>[
      if (application.appliedAt != null)
        (Icons.send_rounded, 'Applied ${_formatDate(application.appliedAt!)}'),
      if (scholarship != null && application.status.isPending)
        (Icons.event_rounded, deadlineLabel(scholarship!.deadline)),
      if (scholarship != null)
        (
          Icons.account_balance_wallet_outlined,
          scholarship!.slots == null
              ? 'Slots not specified'
              : '${scholarship!.slots} slot(s)',
        ),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: context.colors.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Application details',
            style: AppTypography.style(
              AppTextRole.sectionTitle,
              fontSize: 15,
              color: context.adapt(Color(0xFF161C27)),
              height: 1.2,
              letterSpacing: -0.15,
            ),
          ),
          const SizedBox(height: 12),
          for (final fact in facts) ...[
            Row(
              children: [
                Icon(fact.$1, size: 16, color: context.colors.brand),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    fact.$2,
                    style: AppTypography.style(
                      AppTextRole.body,
                      fontSize: 13,
                      color: context.adapt(Color(0xFF404942)),
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
        ],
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

class _SubmittedDocumentsCard extends ConsumerWidget {
  const _SubmittedDocumentsCard({required this.applicationId});

  final String applicationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docsAsync = ref.watch(applicationDocumentsProvider(applicationId));

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: context.colors.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.attach_file_rounded, size: 18, color: context.colors.brand),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Attached documents',
                  style: AppTypography.style(
                    AppTextRole.sectionTitle,
                    fontSize: 14.5,
                    color: context.adapt(Color(0xFF161C27)),
                    height: 1.2,
                    letterSpacing: -0.15,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              PressableScale(
                child: TextButton.icon(
                  onPressed: () => showDocumentUploadSheet(
                    context,
                    preselectedApplicationId: applicationId,
                  ),
                  icon: const Icon(Icons.add_rounded, size: 15),
                  label: Text(
                    'Upload',
                    style: AppTypography.style(
                      AppTextRole.button,
                      fontSize: 12,
                      height: 1.25,
                      letterSpacing: 0,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: context.colors.brand,
                    minimumSize: const Size(44, 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          docsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
            error: (e, _) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                'Could not load attached documents.',
                style: AppTypography.style(
                  AppTextRole.body,
                  fontSize: 12.5,
                  color: context.colors.error,
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
            ),
            data: (docs) {
              if (docs.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    'No documents uploaded yet. Tap "Upload" to attach transcripts or certificates.',
                    style: AppTypography.style(
                      AppTextRole.body,
                      fontSize: 12.5,
                      color: context.adapt(Color(0xFF707971)),
                      fontStyle: FontStyle.italic,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                );
              }

              return Column(
                children: [
                  for (var i = 0; i < docs.length; i++) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: context.colors.brand.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              Icons.description_outlined,
                              size: 18,
                              color: context.colors.brand,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  docs[i].humanType,
                                  style: AppTypography.style(
                                    AppTextRole.label,
                                    fontSize: 13,
                                    color: context.adapt(Color(0xFF161C27)),
                                    height: 1.2,
                                    letterSpacing: -0.15,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${docs[i].fileName}${docs[i].formattedSize.isNotEmpty ? ' • ${docs[i].formattedSize}' : ''}',
                                  style: AppTypography.style(
                                    AppTextRole.caption,
                                    fontSize: 12,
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
                    if (i < docs.length - 1)
                      Divider(
                        height: 12,
                        thickness: 0.5,
                        color: context.adapt(Color(0xFFE2E8E5)),
                      ),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _NotesCard extends StatelessWidget {
  const _NotesCard({
    required this.controller,
    required this.saving,
    required this.onSave,
    this.readOnly = false,
  });

  final bool readOnly;
  final TextEditingController controller;
  final bool saving;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: context.colors.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Notes',
            style: AppTypography.style(
              AppTextRole.sectionTitle,
              fontSize: 15,
              color: context.adapt(Color(0xFF161C27)),
              height: 1.2,
              letterSpacing: -0.15,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            readOnly
                ? 'Notes are read-only now that this application is closed.'
                : 'Notes shared with authorized organization reviewers.',
            style: AppTypography.style(
              AppTextRole.caption,
              fontSize: 12,
              color: context.adapt(Color(0xFF707971)),
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('application-notes-field'),
            controller: controller,
            readOnly: readOnly,
            minLines: 3,
            maxLines: 6,
            textInputAction: TextInputAction.newline,
            style: AppTypography.style(
              AppTextRole.input,
              fontSize: 13.5,
              color: context.adapt(Color(0xFF161C27)),
              height: 1.4,
              letterSpacing: 0,
            ),
            decoration: InputDecoration(
              hintText: readOnly
                  ? 'No notes were added.'
                  : 'Add notes about this application…',
              hintStyle: AppTypography.style(
                AppTextRole.placeholder,
                fontSize: 13.5,
                color: context.adapt(Color(0xFF707971)),
                height: 1.4,
                letterSpacing: 0,
              ),
              filled: true,
              fillColor: context.colors.surfaceSubtle,
              contentPadding: const EdgeInsets.all(12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: context.adapt(Color(0xFFE2E8E5))),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: context.adapt(Color(0xFFE2E8E5))),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: context.colors.brand, width: 1.5),
              ),
            ),
          ),
          if (!readOnly) ...[
            const SizedBox(height: 12),
            PressableScale(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: SizedBox(
                  width: double.infinity,
                  child: PrimaryButton(
                    label: saving ? 'Saving…' : 'Save notes',
                    onPressed: saving ? null : onSave,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _WithdrawCard extends StatelessWidget {
  const _WithdrawCard({required this.withdrawing, required this.onWithdraw});

  final bool withdrawing;
  final VoidCallback onWithdraw;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: context.colors.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Withdraw application',
            style: AppTypography.style(
              AppTextRole.cardTitle,
              fontSize: 15,
              color: context.colors.onSurface,
              height: 1.2,
              letterSpacing: -0.15,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'If you no longer want to pursue this scholarship, you can '
            'withdraw. It will stay in your history as Withdrawn.',
            style: AppTypography.style(
              AppTextRole.body,
              fontSize: 13,
              color: context.adapt(Color(0xFF404942)),
              height: 1.4,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: PressableScale(
              child: OutlinedButton.icon(
                key: const ValueKey('withdraw-action'),
                onPressed: withdrawing ? null : onWithdraw,
                icon: withdrawing
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.unsubscribe_rounded),
                label: const Text('Withdraw application'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: context.colors.onSurface,
                  minimumSize: const Size(44, 44),
                  side: BorderSide(color: context.colors.divider),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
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

class _TerminalNote extends StatelessWidget {
  const _TerminalNote({required this.application});

  final Application application;

  @override
  Widget build(BuildContext context) {
    final message = switch (application.status) {
      ApplicationStatus.approved =>
        'This application has been approved. No '
            'further action is available.',
      ApplicationStatus.rejected =>
        'This application was not approved. '
            'It is kept here for your records.',
      ApplicationStatus.withdrawn =>
        'You withdrew this application. It is '
            'kept in your history for your records.',
      _ => '',
    };
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(kRadiusCard),
        border: Border.all(color: context.adapt(Color(0xFFE2E8E5)), width: 1.0),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, color: context.adapt(kOnSurfaceVariant), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: AppTypography.style(
                AppTextRole.body,
                fontSize: 13,
                color: context.adapt(kOnSurfaceVariant),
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

class _ContinueApplicationCard extends StatelessWidget {
  const _ContinueApplicationCard({required this.onContinue});

  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: context.colors.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.edit_note_rounded,
                size: 20,
                color: context.colors.brand,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Draft in progress',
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
            'This application has not been submitted yet. Complete and submit your application packet before the deadline.',
            style: AppTypography.style(
              AppTextRole.caption,
              fontSize: 13,
              color: context.adapt(Color(0xFF404942)),
              height: 1.35,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: PressableScale(
              child: ElevatedButton.icon(
                key: const ValueKey('detail-continue-application'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.colors.brand,
                  foregroundColor: context.adapt(Colors.white),
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: onContinue,
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: Text(
                  'Continue application',
                  style: AppTypography.style(
                    AppTextRole.button,
                    fontSize: 13,
                    height: 1.2,
                    letterSpacing: -0.15,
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
