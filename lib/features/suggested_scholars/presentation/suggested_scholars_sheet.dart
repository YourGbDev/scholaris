// lib/features/suggested_scholars/presentation/suggested_scholars_sheet.dart
//
// "Suggested scholars" for one active scholarship: opted-in adult students
// who match its academic criteria and have not applied or been invited.
// Sponsors see academic and showcase fields only; income, PWD and indigenous
// criteria are never evaluated here (see SuggestedScholarMatch). Inviting is
// an explicit, confirmed action that goes through the repository's RPC.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/theme/scholaris_colors.dart';
import '../../profile/models/academic_level.dart';
import '../../profile/models/portfolio.dart';
import '../../profile/models/student_profile.dart';
import '../../provider/presentation/workspace/ws_components.dart';
import '../../provider/presentation/workspace/ws_tokens.dart';
import '../../scholarships/models/scholarship.dart';
import '../../scholarships/services/matching_engine.dart';
import '../models/scholarship_invitation.dart';
import '../models/suggested_scholar.dart';
import '../providers/suggested_scholars_providers.dart';
import '../repositories/suggested_scholars_repository.dart';
import '../services/suggested_scholars_service.dart';
import 'showcase_section.dart';

/// Opens the Suggested Scholars dialog for [scholarship].
Future<void> showSuggestedScholarsSheet(
  BuildContext context,
  Scholarship scholarship,
) => showDialog<void>(
  context: context,
  barrierColor: const Color(0x40171717),
  builder: (_) => SuggestedScholarsSheet(scholarship: scholarship),
);

String criterionLabel(EligibilityCriterion c) => switch (c) {
  EligibilityCriterion.gpa => 'GWA requirement',
  EligibilityCriterion.yearLevel => 'Year level',
  EligibilityCriterion.course => 'Course',
  EligibilityCriterion.region => 'Region',
  EligibilityCriterion.city => 'City/municipality',
  EligibilityCriterion.barangay => 'Barangay',
  EligibilityCriterion.income => 'household income',
  EligibilityCriterion.pwd => 'PWD status',
  EligibilityCriterion.indigenous => 'indigenous status',
};

String _confirmNote(List<EligibilityCriterion> criteria) {
  final names = criteria.map(criterionLabel).toList();
  final joined = names.length <= 1
      ? names.join()
      : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
  return 'To confirm when applying: $joined. You cannot see these details, '
      'so the student confirms them on the application.';
}

/// First name only; sponsors see full names after a student applies.
/// Empty when the profile has no usable name.
String scholarFirstName(String fullName) {
  final trimmed = fullName.trim();
  if (trimmed.isEmpty) return '';
  return trimmed.split(RegExp(r'\s+')).first;
}

class SuggestedScholarsSheet extends ConsumerWidget {
  const SuggestedScholarsSheet({super.key, required this.scholarship});

  final Scholarship scholarship;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final matches = ref.watch(suggestedScholarsProvider(scholarship));
    final invitations = ref
        .watch(scholarshipInvitationsProvider(scholarship.id))
        .valueOrNull;
    final byStudent = <String, ScholarshipInvitation>{
      for (final i in invitations ?? const <ScholarshipInvitation>[])
        i.studentId: i,
    };

    return WsDialog(
      title: 'Suggested scholars',
      subtitle: scholarship.title,
      width: 760,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Students who chose to be suggested to sponsors and meet this '
            "program's academic criteria. An invitation is optional for the "
            'student, who decides whether to apply.',
            style: WsText.small(context.adapt(WsColors.n500)),
          ),
          const SizedBox(height: 4),
          Text(
            'Only first names are shown until a student applies.',
            style: WsText.small(context.adapt(WsColors.n500)),
          ),
          const SizedBox(height: 16),
          matches.when(
            loading: () => const WsLoadingRows(count: 3),
            error: (error, _) => WsError(
              message: error is InvitationException
                  ? error.message
                  : 'Suggested scholars could not be loaded. Please try again.',
              onRetry: () =>
                  ref.invalidate(suggestedScholarsProvider(scholarship)),
            ),
            data: (list) {
              if (list.isEmpty) {
                return Container(
                  decoration: wsPanel(context: context),
                  child: const WsEmpty(
                    icon: Icons.person_search_outlined,
                    title: 'No opted-in scholars match this program yet',
                    message: 'New students appear here when they opt in and meet your criteria.',
                  ),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  WsList(
                    children: [
                      for (final match in list)
                        _ScholarRow(
                          scholarship: scholarship,
                          match: match,
                          invitation: byStudent[match.scholar.id],
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    kShowcaseFairnessNote,
                    style: WsText.small(context.adapt(WsColors.n500)),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ScholarRow extends StatelessWidget {
  const _ScholarRow({
    required this.scholarship,
    required this.match,
    required this.invitation,
  });

  final Scholarship scholarship;
  final SuggestedScholarMatch match;
  final ScholarshipInvitation? invitation;

  SuggestedScholar get scholar => match.scholar;

  @override
  Widget build(BuildContext context) {
    final first = scholarFirstName(scholar.fullName);
    final name = first.isEmpty ? 'Unnamed student' : first;
    final academic = [
      if (scholar.school?.trim().isNotEmpty ?? false) scholar.school!.trim(),
      if (scholar.course.trim().isNotEmpty) scholar.course.trim(),
      yearLevelLabel(scholar.yearLevel),
    ].join(' · ');
    final detail = [
      if (scholar.gpa > 0)
        'Recorded grade ${scholar.gpa.toStringAsFixed(2)}'
            '${scholar.gpaScale == null ? '' : ' (${gradingScaleLabel(scholar.gpaScale)})'}',
      if (scholar.region.trim().isNotEmpty) scholar.region.trim(),
    ].join(' · ');
    final showcase = ShowcaseContent(
      bio: scholar.bio,
      links: scholar.portfolioLinks,
      items: scholar.showcaseItems,
    );
    final action = _InviteAction(
      scholarship: scholarship,
      scholar: scholar,
      invitation: invitation,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: LayoutBuilder(
        builder: (context, c) {
          final narrow = c.maxWidth < 520;
          final info = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: WsText.rowTitle(context.adapt(WsColors.n900))),
              if (academic.isNotEmpty)
                Text(
                  academic,
                  style: WsText.small(context.adapt(WsColors.n600)),
                ),
              if (detail.isNotEmpty)
                Text(detail, style: WsText.small(context.adapt(WsColors.n500))),
              if (match.matchedCriteria.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final criterion in match.matchedCriteria)
                      WsBadge('Meets ${criterionLabel(criterion)}', dot: false),
                  ],
                ),
              ],
              if (match.toConfirmOnApplication.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  _confirmNote(match.toConfirmOnApplication),
                  style: WsText.small(context.adapt(WsColors.n400)),
                ),
              ],
              if (!showcase.isEmpty) ...[const SizedBox(height: 12), showcase],
            ],
          );
          if (narrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    WsAvatar(name: name, size: 36),
                    const SizedBox(width: 12),
                    Expanded(child: info),
                  ],
                ),
                const SizedBox(height: 12),
                Align(alignment: Alignment.centerLeft, child: action),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              WsAvatar(name: name, size: 36),
              const SizedBox(width: 12),
              Expanded(child: info),
              const SizedBox(width: 16),
              action,
            ],
          );
        },
      ),
    );
  }
}

class _InviteAction extends ConsumerWidget {
  const _InviteAction({
    required this.scholarship,
    required this.scholar,
    required this.invitation,
  });

  final Scholarship scholarship;
  final SuggestedScholar scholar;
  final ScholarshipInvitation? invitation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final existing = invitation;
    if (existing != null) {
      final (label, tone) = switch (existing.status) {
        InvitationStatus.pending => ('Invited', WsTone.info),
        InvitationStatus.accepted => ('Accepted', WsTone.success),
        InvitationStatus.declined => ('Declined', WsTone.muted),
      };
      return WsBadge(label, tone: tone);
    }
    return WsButton.primary(
      label: 'Invite to apply',
      icon: Icons.mail_outline_rounded,
      small: true,
      onPressed: () async {
        final messenger = ScaffoldMessenger.maybeOf(context);
        final sent = await showDialog<bool>(
          context: context,
          barrierColor: const Color(0x40171717),
          builder: (_) =>
              InviteScholarDialog(scholarship: scholarship, scholar: scholar),
        );
        if (sent == true) {
          final first = scholarFirstName(scholar.fullName);
          messenger?.showSnackBar(
            SnackBar(
              content: Text(
                first.isEmpty ? 'Invitation sent.' : 'Invitation sent to $first.',
              ),
            ),
          );
        }
      },
    );
  }
}

/// Confirmation dialog with an optional message. Stays open while the
/// request is in flight and shows server refusals inline.
class InviteScholarDialog extends ConsumerStatefulWidget {
  const InviteScholarDialog({
    super.key,
    required this.scholarship,
    required this.scholar,
  });

  final Scholarship scholarship;
  final SuggestedScholar scholar;

  @override
  ConsumerState<InviteScholarDialog> createState() =>
      _InviteScholarDialogState();
}

class _InviteScholarDialogState extends ConsumerState<InviteScholarDialog> {
  final _message = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final scholarship = widget.scholarship;
    final repository = ref.read(suggestedScholarsRepositoryProvider);
    try {
      await repository.invite(
        scholarshipId: scholarship.id,
        studentId: widget.scholar.id,
        message: _message.text,
      );
    } on InvitationException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
      return;
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'The invitation could not be sent. Please try again.';
      });
      return;
    }
    ref.invalidate(suggestedScholarsProvider(scholarship));
    ref.invalidate(scholarshipInvitationsProvider(scholarship.id));
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final first = scholarFirstName(widget.scholar.fullName);
    final name = first.isEmpty ? 'this student' : first;
    return PopScope(
      canPop: !_busy,
      child: WsDialog(
        title: 'Invite to apply',
        width: 460,
        footer: [
          WsButton(
            label: 'Cancel',
            onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          ),
          WsButton.primary(
            label: 'Send invitation',
            busy: _busy,
            onPressed: _busy ? null : _send,
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Invite $name to apply to ${widget.scholarship.title}? '
              'They will be notified and can choose whether to apply. '
              'An invitation is not an approval.',
              style: WsText.body(context.adapt(WsColors.n600)),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _message,
              enabled: !_busy,
              minLines: 3,
              maxLines: 5,
              maxLength: kMaxInvitationMessageLength,
              decoration: wsInputDecoration(
                hint: 'Add a short message (optional)',
                context: context,
              ),
              style: WsText.body(context.adapt(WsColors.n900)),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: Text(
                  _error!,
                  style: WsText.small(context.adapt(WsColors.red700)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Whether the "Suggested scholars" entry point applies to [s].
bool canSuggestScholars(Scholarship s) => SuggestedScholarsService.isOpen(s);
