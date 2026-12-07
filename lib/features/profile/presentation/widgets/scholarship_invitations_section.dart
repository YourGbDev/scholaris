// Pending sponsor invitations, shown at the top of the student notifications
// sheet. Accepting only records interest and opens the scholarship; the
// student still applies normally. Declining removes it from the list.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/features/suggested_scholars/models/scholarship_invitation.dart';
import 'package:scholaris/features/suggested_scholars/providers/suggested_scholars_providers.dart';
import 'package:scholaris/features/suggested_scholars/repositories/suggested_scholars_repository.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/theme/app_typography.dart';

class ScholarshipInvitationsSection extends ConsumerWidget {
  const ScholarshipInvitationsSection({super.key, this.onOpenScholarship});

  /// Called with the scholarship id after the student accepts.
  final void Function(String scholarshipId)? onOpenScholarship;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending =
        (ref.watch(studentInvitationsProvider).valueOrNull ?? const [])
            .where((i) => i.isPending)
            .toList();
    if (pending.isEmpty) return const SizedBox.shrink();
    final scholarships = ref.watch(scholarshipsProvider).valueOrNull ?? const [];
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Scholarship invitations',
            style: AppTypography.style(
              AppTextRole.sectionTitle,
              fontSize: 15,
              color: colors.onSurface,
              height: 1.3,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 8),
          for (final invitation in pending)
            InvitationCard(
              key: ValueKey(invitation.id),
              invitation: invitation,
              scholarshipTitle: scholarships
                  .where((s) => s.id == invitation.scholarshipId)
                  .map((s) => s.title)
                  .firstOrNull,
              onOpenScholarship: onOpenScholarship,
            ),
        ],
      ),
    );
  }
}

class InvitationCard extends ConsumerStatefulWidget {
  const InvitationCard({
    super.key,
    required this.invitation,
    this.scholarshipTitle,
    this.onOpenScholarship,
  });

  final ScholarshipInvitation invitation;
  final String? scholarshipTitle;
  final void Function(String scholarshipId)? onOpenScholarship;

  @override
  ConsumerState<InvitationCard> createState() => _InvitationCardState();
}

class _InvitationCardState extends ConsumerState<InvitationCard> {
  bool _busy = false;
  String? _error;

  Future<void> _respond(InvitationStatus status) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(suggestedScholarsRepositoryProvider)
          .respond(invitationId: widget.invitation.id, status: status);
      ref.invalidate(studentInvitationsProvider);
      if (status == InvitationStatus.accepted) {
        widget.onOpenScholarship?.call(widget.invitation.scholarshipId);
      }
    } on InvitationException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not send your response. Please retry.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  TextStyle _body(Color c) => AppTypography.style(
    AppTextRole.body,
    fontSize: 12.5,
    color: c,
    height: 1.4,
    letterSpacing: 0,
  );

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final message = (widget.invitation.message ?? '').trim();
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: colors.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.scholarshipTitle ?? 'A sponsor invited you to apply',
            style: AppTypography.style(
              AppTextRole.cardTitle,
              fontSize: 14,
              color: colors.onSurface,
              height: 1.3,
              letterSpacing: 0,
            ),
          ),
          if (widget.scholarshipTitle != null) ...[
            const SizedBox(height: 2),
            Text('A sponsor invited you to apply.', style: _body(colors.textSupporting)),
          ],
          if (message.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('“$message”', style: _body(colors.onSurface)),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: _body(colors.error)),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  backgroundColor: colors.brand,
                  foregroundColor: colors.onBrand,
                ),
                onPressed: _busy ? null : () => _respond(InvitationStatus.accepted),
                child: const Text('View & apply'),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  foregroundColor: colors.onSurface,
                  side: BorderSide(color: colors.divider, width: 1.2),
                ),
                onPressed: _busy ? null : () => _respond(InvitationStatus.declined),
                child: const Text('Decline'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
