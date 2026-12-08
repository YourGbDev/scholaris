// lib/features/community/presentation/admin_moderation_queue_screen.dart
//
// Platform-admin queue for community posts awaiting approval and for hiding
// or restoring scholarship reviews. Decisions go through the moderation RPCs
// (migration 0055); the server enforces admin-only access, so this UI only
// shows the outcome the server confirmed.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/theme/scholaris_colors.dart';
import '../../provider/presentation/workspace/ws_components.dart';
import '../../provider/presentation/workspace/ws_format.dart';
import '../../provider/presentation/workspace/ws_tokens.dart';
import '../models/community_models.dart';
import '../providers/community_providers.dart';
import '../repositories/community_exception.dart';
import '../services/reviews_community_validator.dart';
import 'provider_reviews_sheet.dart' show reviewScoresText;

enum _Queue { posts, reviews }

String _errorText(Object e) => e is ReviewsCommunityException
    ? e.message
    : 'That did not go through. Try again.';

/// Standalone page wrapper.
class AdminModerationQueueScreen extends StatelessWidget {
  const AdminModerationQueueScreen({super.key});

  @override
  Widget build(BuildContext context) => const WsPage(
    children: [
      WsPageHeader(
        title: 'Community & review moderation',
        subtitle:
            'Approve student posts before they appear and hide reviews that '
            'break the community rules.',
      ),
      SizedBox(height: WsSpace.x8),
      AdminModerationQueueBody(),
    ],
  );
}

/// Embeddable queue (no page chrome), used inside Reports & safety.
class AdminModerationQueueBody extends ConsumerStatefulWidget {
  const AdminModerationQueueBody({super.key});

  @override
  ConsumerState<AdminModerationQueueBody> createState() =>
      _AdminModerationQueueBodyState();
}

class _AdminModerationQueueBodyState
    extends ConsumerState<AdminModerationQueueBody> {
  _Queue _queue = _Queue.posts;

  @override
  Widget build(BuildContext context) {
    final posts = ref.watch(pendingModerationPostsProvider);
    final reviews = ref.watch(reviewModerationQueueProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WsSegmented<_Queue>(
          segments: [
            WsSegment(
              _Queue.posts,
              'Pending community posts',
              count: posts.valueOrNull?.length,
            ),
            WsSegment(
              _Queue.reviews,
              'Scholarship reviews',
              count: reviews.valueOrNull?.length,
            ),
          ],
          value: _queue,
          onChanged: (v) => setState(() => _queue = v),
        ),
        const SizedBox(height: WsSpace.x4),
        if (_queue == _Queue.posts)
          _PostsQueue(posts: posts)
        else
          _ReviewsQueue(reviews: reviews),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Community posts
// ---------------------------------------------------------------------------

class _PostsQueue extends ConsumerWidget {
  const _PostsQueue({required this.posts});
  final AsyncValue<List<CommunityPost>> posts;

  @override
  Widget build(BuildContext context, WidgetRef ref) => posts.when(
    loading: () => const WsLoadingRows(),
    error: (e, _) => WsError(
      message: _errorText(e),
      onRetry: () => ref.invalidate(pendingModerationPostsProvider),
    ),
    data: (list) => list.isEmpty
        ? Container(
            decoration: wsPanel(context: context),
            child: const WsEmpty(
              icon: Icons.forum_outlined,
              title: 'No posts waiting',
              message: 'New community posts appear here for approval.',
            ),
          )
        : WsList(children: [for (final p in list) _PostRow(post: p)]),
  );
}

class _PostRow extends ConsumerWidget {
  const _PostRow({required this.post});
  final CommunityPost post;

  Future<void> _decide(
    BuildContext context,
    WidgetRef ref,
    ModerationStatus status,
  ) async {
    final done = await showDialog<bool>(
      context: context,
      barrierColor: const Color(0x40171717),
      builder: (_) => _PostDecisionDialog(post: post, status: status),
    );
    if (done == true) {
      ref.invalidate(pendingModerationPostsProvider);
      if (context.mounted) {
        showWsToast(
          context,
          status == ModerationStatus.approved
              ? 'Post approved and published.'
              : 'Post rejected.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => WsRow(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: WsSpace.x2,
          runSpacing: WsSpace.x1,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            WsBadge(post.topic.label, dot: false),
            if (post.isVerifiedScholar)
              const WsBadge('Verified Scholar', tone: WsTone.success),
            Text(
              '${post.displayAuthor} · ${wsShortDate(post.createdAt)}',
              style: WsText.small(context.adapt(WsColors.n500)),
            ),
          ],
        ),
        const SizedBox(height: WsSpace.x2),
        Text(post.title, style: WsText.rowTitle(context.adapt(WsColors.n900))),
        const SizedBox(height: WsSpace.x1),
        Text(post.body, style: WsText.body(context.adapt(WsColors.n700))),
        const SizedBox(height: WsSpace.x3),
        Wrap(
          spacing: WsSpace.x2,
          runSpacing: WsSpace.x2,
          children: [
            WsButton.primary(
              label: 'Approve',
              small: true,
              onPressed: () => _decide(context, ref, ModerationStatus.approved),
            ),
            WsButton(
              label: 'Reject',
              small: true,
              onPressed: () => _decide(context, ref, ModerationStatus.rejected),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Approve/reject confirmation with an optional note. Pops `true` once the
/// server confirmed the decision.
class _PostDecisionDialog extends ConsumerStatefulWidget {
  const _PostDecisionDialog({required this.post, required this.status});
  final CommunityPost post;
  final ModerationStatus status;

  @override
  ConsumerState<_PostDecisionDialog> createState() =>
      _PostDecisionDialogState();
}

class _PostDecisionDialogState extends ConsumerState<_PostDecisionDialog> {
  final _note = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final invalid = ReviewsCommunityValidator.validateModerationNote(
      _note.text,
    );
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    final repository = ref.read(communityRepositoryProvider);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await repository.moderate(
        postId: widget.post.id,
        status: widget.status,
        note: _note.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _errorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final approve = widget.status == ModerationStatus.approved;
    return WsDialog(
      title: approve ? 'Approve this post?' : 'Reject this post?',
      subtitle: widget.post.title,
      width: 480,
      footer: [
        WsButton(
          label: 'Cancel',
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
        ),
        WsButton(
          label: approve ? 'Approve post' : 'Reject post',
          variant: approve ? WsButtonVariant.primary : WsButtonVariant.danger,
          busy: _saving,
          onPressed: _saving ? null : _confirm,
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            approve ? 'It becomes visible to all students right away.' : 'It stays hidden from the feed. The author sees it as not published.',
            style: WsText.body(context.adapt(WsColors.n600)),
          ),
          const SizedBox(height: WsSpace.x4),
          Text(
            'Moderation note (optional)',
            style: WsText.label(context.adapt(WsColors.n500)),
          ),
          const SizedBox(height: WsSpace.x2),
          TextField(
            controller: _note,
            enabled: !_saving,
            minLines: 2,
            maxLines: 4,
            maxLength: kMaxModerationNoteLength,
            maxLengthEnforcement: MaxLengthEnforcement.none,
            style: WsText.body(context.adapt(WsColors.n900)),
            decoration: wsInputDecoration(
              context: context,
              hint: 'Reason, visible to the author',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: WsSpace.x2),
            Text(_error!, style: WsText.small(context.adapt(WsColors.red700))),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Scholarship reviews
// ---------------------------------------------------------------------------

class _ReviewsQueue extends ConsumerStatefulWidget {
  const _ReviewsQueue({required this.reviews});
  final AsyncValue<List<ScholarshipReview>> reviews;

  @override
  ConsumerState<_ReviewsQueue> createState() => _ReviewsQueueState();
}

class _ReviewsQueueState extends ConsumerState<_ReviewsQueue> {
  String? _busyId;
  final Map<String, String> _errors = {};

  Future<bool> _confirmHide() async {
    final ok = await showDialog<bool>(
      context: context,
      barrierColor: const Color(0x40171717),
      builder: (ctx) => WsDialog(
        title: 'Hide this review?',
        width: 440,
        footer: [
          WsButton(label: 'Cancel', onPressed: () => Navigator.of(ctx).pop(false)),
          WsButton(
            label: 'Hide review',
            variant: WsButtonVariant.danger,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
        child: Text(
          'It will no longer be visible to students. You can restore it later.',
          style: WsText.body(ctx.adapt(WsColors.n600)),
        ),
      ),
    );
    return ok == true;
  }

  Future<void> _moderate(ScholarshipReview r, ReviewStatus status) async {
    if (status == ReviewStatus.hidden && !await _confirmHide()) return;
    if (!mounted) return;
    final repository = ref.read(reviewsRepositoryProvider);
    setState(() {
      _busyId = r.id;
      _errors.remove(r.id);
    });
    try {
      await repository.moderate(reviewId: r.id, status: status);
      ref.invalidate(reviewModerationQueueProvider);
      if (!mounted) return;
      setState(() => _busyId = null);
      showWsToast(
        context,
        status == ReviewStatus.hidden ? 'Review hidden.' : 'Review restored.',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyId = null;
        _errors[r.id] = _errorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) => widget.reviews.when(
    loading: () => const WsLoadingRows(),
    error: (e, _) => WsError(
      message: _errorText(e),
      onRetry: () => ref.invalidate(reviewModerationQueueProvider),
    ),
    data: (list) => list.isEmpty
        ? Container(
            decoration: wsPanel(context: context),
            child: const WsEmpty(
              icon: Icons.rate_review_outlined,
              title: 'No reviews yet',
              message:
                  'Scholarship reviews appear here once students post them.',
            ),
          )
        : WsList(
            children: [
              for (final r in list)
                _ReviewRow(
                  review: r,
                  busy: _busyId == r.id,
                  error: _errors[r.id],
                  onHide: () => _moderate(r, ReviewStatus.hidden),
                  onRestore: () => _moderate(r, ReviewStatus.published),
                ),
            ],
          ),
  );
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({
    required this.review,
    required this.busy,
    required this.error,
    required this.onHide,
    required this.onRestore,
  });
  final ScholarshipReview review;
  final bool busy;
  final String? error;
  final VoidCallback onHide, onRestore;

  @override
  Widget build(BuildContext context) {
    final tip = review.tipText;
    return WsRow(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: WsSpace.x2,
            runSpacing: WsSpace.x1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              WsBadge(
                review.isHidden ? 'Hidden' : 'Published',
                tone: review.isHidden ? WsTone.muted : WsTone.success,
              ),
              if (review.isVerifiedScholar)
                const WsBadge('Verified Scholar', tone: WsTone.success),
              Text(
                wsShortDate(review.createdAt),
                style: WsText.small(context.adapt(WsColors.n500)),
              ),
            ],
          ),
          const SizedBox(height: WsSpace.x2),
          Text(
            reviewScoresText(review),
            style: WsText.rowTitle(context.adapt(WsColors.n900)),
          ),
          if (tip != null && tip.isNotEmpty) ...[
            const SizedBox(height: WsSpace.x1),
            Text(tip, style: WsText.body(context.adapt(WsColors.n700))),
          ],
          if (review.hasProviderReply) ...[
            const SizedBox(height: WsSpace.x1),
            Text(
              'Provider reply: ${review.providerReply}',
              style: WsText.small(context.adapt(WsColors.n500)),
            ),
          ],
          const SizedBox(height: WsSpace.x3),
          WsButton(
            label: review.isHidden ? 'Restore' : 'Hide',
            small: true,
            busy: busy,
            variant: review.isHidden
                ? WsButtonVariant.secondary
                : WsButtonVariant.danger,
            onPressed: review.isHidden ? onRestore : onHide,
          ),
          if (error != null) ...[
            const SizedBox(height: WsSpace.x2),
            Text(error!, style: WsText.small(context.adapt(WsColors.red700))),
          ],
        ],
      ),
    );
  }
}
