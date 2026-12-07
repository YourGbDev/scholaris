// lib/features/community/presentation/community_feed_screen.dart
//
// Scoped student community: moderated tips grouped by curated topic. Posts are
// shown by a first-name label only. There are no direct messages and no
// follower counts. Every new post waits for moderator approval.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/theme/app_typography.dart';

import '../models/community_models.dart';
import '../providers/community_providers.dart';
import '../repositories/community_exception.dart';
import '../services/reviews_community_validator.dart';
import 'scholarship_reviews_section.dart' show VerifiedScholarBadge;

const String kPostSubmittedMessage =
    'Submitted — your post will appear once reviewed.';

class CommunityFeedScreen extends ConsumerStatefulWidget {
  const CommunityFeedScreen({super.key});

  @override
  ConsumerState<CommunityFeedScreen> createState() =>
      _CommunityFeedScreenState();
}

class _CommunityFeedScreenState extends ConsumerState<CommunityFeedScreen> {
  CommunityTopic? _topic;
  bool _mine = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final async = _mine
        ? ref.watch(myCommunityPostsProvider)
        : ref.watch(communityFeedProvider(_topic));

    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        backgroundColor: c.canvas,
        surfaceTintColor: Colors.transparent,
        title: Text(
          'Community tips',
          style: AppTypography.style(
            AppTextRole.screenTitle,
            fontSize: 20,
            color: c.textPrimary,
            height: 1.25,
          ),
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            if (_mine) {
              ref.invalidate(myCommunityPostsProvider);
            } else {
              ref.invalidate(communityFeedProvider(_topic));
            }
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    key: const ValueKey('view-community'),
                    label: const Text('Community'),
                    selected: !_mine,
                    onSelected: (_) => setState(() => _mine = false),
                  ),
                  ChoiceChip(
                    key: const ValueKey('view-mine'),
                    label: const Text('My posts'),
                    selected: _mine,
                    onSelected: (_) => setState(() => _mine = true),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (!_mine) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _topicChip('All', null),
                      for (final t in CommunityTopic.values)
                        _topicChip(t.label, t),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const ValueKey('write-post-button'),
                  onPressed: () => showWritePostSheet(context),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Write a post'),
                ),
              ),
              const SizedBox(height: 16),
              ...async.when(
                loading: () => [
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ],
                error: (_, _) => [
                  Text(
                    'Posts could not be loaded. Pull down to try again.',
                    style: _muted(context),
                  ),
                ],
                data: (posts) => posts.isEmpty
                    ? [
                        Text(
                          _mine
                              ? 'You have not written a post yet.'
                              : 'No tips here yet. Be the first to share one.',
                          key: const ValueKey('community-empty'),
                          style: _muted(context),
                        ),
                      ]
                    : [
                        for (final p in posts) ...[
                          _PostCard(post: p, showStatus: _mine),
                          const SizedBox(height: 12),
                        ],
                      ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topicChip(String label, CommunityTopic? topic) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(
      key: ValueKey('topic-${topic?.code ?? 'all'}'),
      label: Text(label),
      selected: _topic == topic,
      onSelected: (_) => setState(() => _topic = topic),
    ),
  );
}

TextStyle _muted(BuildContext context) => AppTypography.style(
  AppTextRole.body,
  fontSize: 14,
  color: context.colors.textSupporting,
  height: 1.45,
  letterSpacing: 0,
);

class _PostCard extends StatelessWidget {
  const _PostCard({required this.post, required this.showStatus});
  final CommunityPost post;
  final bool showStatus;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final note = post.moderationNote?.trim();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: c.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Tag(post.topic.label),
              if (showStatus) _StatusBadge(post.moderationStatus),
              if (post.isVerifiedScholar) const VerifiedScholarBadge(),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            post.title,
            style: AppTypography.style(
              AppTextRole.cardTitle,
              fontSize: 16,
              color: c.textPrimary,
              height: 1.3,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            post.body,
            style: AppTypography.style(
              AppTextRole.body,
              fontSize: 14,
              color: c.textPrimary,
              height: 1.45,
              letterSpacing: 0,
            ),
          ),
          if (post.scholarshipTitle != null) ...[
            const SizedBox(height: 8),
            Text(
              'About ${post.scholarshipTitle}',
              style: _muted(context).copyWith(fontSize: 12),
            ),
          ],
          if (!showStatus) ...[
            const SizedBox(height: 8),
            Text(
              post.isMine ? 'You' : post.displayAuthor,
              style: _muted(context).copyWith(fontSize: 12),
            ),
          ],
          if (showStatus && post.isRejected && note != null && note.isNotEmpty)
            Container(
              key: const ValueKey('moderation-note'),
              width: double.infinity,
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.surfaceSubtle,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Moderator note: $note',
                style: _muted(context).copyWith(fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.tagBackground,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.style(
          AppTextRole.badge,
          fontSize: 11,
          color: c.tagForeground,
          height: 1.2,
          letterSpacing: 0,
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge(this.status);
  final ModerationStatus status;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (label, bg, fg) = switch (status) {
      ModerationStatus.pending => ('Pending review', c.goldSurface, c.goldInk),
      ModerationStatus.approved => ('Approved', c.brandSoft, c.brandSoftInk),
      ModerationStatus.rejected => ('Rejected', c.errorSoft, c.error),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.style(
          AppTextRole.badge,
          fontSize: 11,
          color: fg,
          height: 1.2,
          letterSpacing: 0,
        ),
      ),
    );
  }
}

/// Opens the post composer.
Future<void> showWritePostSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: context.colors.surface,
      builder: (_) => const WritePostSheet(),
    );

class WritePostSheet extends ConsumerStatefulWidget {
  const WritePostSheet({super.key});

  @override
  ConsumerState<WritePostSheet> createState() => _WritePostSheetState();
}

class _WritePostSheetState extends ConsumerState<WritePostSheet> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  CommunityTopic? _topic;
  String? _scholarshipId;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final invalid = ReviewsCommunityValidator.validatePost(
      topic: _topic,
      title: _title.text,
      body: _body.text,
    );
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = ref.read(communityRepositoryProvider);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await repo.createPost(
        topic: _topic!,
        title: _title.text,
        body: _body.text,
        scholarshipId: _scholarshipId,
      );
      ref.invalidate(myCommunityPostsProvider);
      if (!mounted) return;
      Navigator.of(context).pop();
      messenger?.showSnackBar(const SnackBar(content: Text(kPostSubmittedMessage)));
    } on ReviewsCommunityException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.isRateLimited
            ? 'You have reached today\'s post limit. Try again tomorrow.'
            : e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Something went wrong. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final scholarships = ref.watch(scholarshipsProvider).valueOrNull;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + inset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Write a post',
            style: AppTypography.style(
              AppTextRole.screenTitle,
              fontSize: 20,
              color: c.textPrimary,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Posts are reviewed before they appear. Only your first name is shown.',
            style: _muted(context).copyWith(fontSize: 13),
          ),
          const SizedBox(height: 16),
          Text(
            'Topic',
            style: AppTypography.style(
              AppTextRole.label,
              fontSize: 14,
              color: c.textPrimary,
              height: 1.3,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in CommunityTopic.values)
                ChoiceChip(
                  key: ValueKey('compose-topic-${t.code}'),
                  label: Text(t.label),
                  selected: _topic == t,
                  onSelected: (_) => setState(() => _topic = t),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('post-title-field'),
            controller: _title,
            maxLength: kMaxPostTitleLength,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Title'),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('post-body-field'),
            controller: _body,
            minLines: 4,
            maxLines: 8,
            maxLength: kMaxPostBodyLength,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Your tip',
              alignLabelWithHint: true,
            ),
          ),
          if (scholarships != null && scholarships.isNotEmpty) ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<String?>(
              key: const ValueKey('post-scholarship-field'),
              isExpanded: true,
              initialValue: _scholarshipId,
              decoration: const InputDecoration(
                labelText: 'Link a scholarship (optional)',
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('None'),
                ),
                for (final s in scholarships)
                  DropdownMenuItem<String?>(
                    value: s.id,
                    child: Text(
                      s.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _scholarshipId = v),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              key: const ValueKey('post-error'),
              style: AppTypography.style(
                AppTextRole.body,
                fontSize: 13,
                color: c.error,
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const ValueKey('submit-post-button'),
              onPressed: _busy ? null : _submit,
              child: Text(_busy ? 'Submitting…' : 'Submit for review'),
            ),
          ),
        ],
      ),
    );
  }
}
