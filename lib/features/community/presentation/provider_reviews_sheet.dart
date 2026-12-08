// lib/features/community/presentation/provider_reviews_sheet.dart
//
// Provider-facing view of a scholarship's published, anonymous reviews with a
// single public reply per review. The server (migration 0055) decides who may
// reply; this UI only gives earlier, friendlier validation and error text.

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

/// Opens the reviews sheet for one scholarship.
Future<void> showProviderReviewsSheet(
  BuildContext context, {
  required String scholarshipId,
  required String scholarshipTitle,
}) => showDialog<void>(
  context: context,
  barrierColor: const Color(0x40171717),
  builder: (_) => ProviderReviewsSheet(
    scholarshipId: scholarshipId,
    scholarshipTitle: scholarshipTitle,
  ),
);

/// Plain-language line of the three structured scores, shared with the admin
/// moderation queue.
String reviewScoresText(ScholarshipReview r) =>
    'Clarity ${r.clarityRating}/5 · Communication ${r.communicationRating}/5 · '
    'Process ${r.processRating}/5';

class ProviderReviewsSheet extends ConsumerWidget {
  const ProviderReviewsSheet({
    super.key,
    required this.scholarshipId,
    required this.scholarshipTitle,
  });

  final String scholarshipId;
  final String scholarshipTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(scholarshipReviewSummaryProvider(scholarshipId));
    final reviews = ref.watch(scholarshipReviewsProvider(scholarshipId));

    void retry() {
      ref.invalidate(scholarshipReviewSummaryProvider(scholarshipId));
      ref.invalidate(scholarshipReviewsProvider(scholarshipId));
    }

    return WsDialog(
      title: 'Reviews',
      subtitle: scholarshipTitle,
      width: 640,
      footer: [
        WsButton(label: 'Close', onPressed: () => Navigator.of(context).pop()),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Reviews are anonymous and come from students with a real '
            'application. Your reply is public and you can post one per review.',
            style: WsText.small(context.adapt(WsColors.n500)),
          ),
          const SizedBox(height: WsSpace.x4),
          summary.when(
            data: (s) => _SummaryPanel(summary: s),
            loading: () => const _SummaryStatus(message: 'Loading review summary…'),
            error: (e, _) => _SummaryStatus(
              message: e is ReviewsCommunityException
                  ? e.message
                  : 'The review summary could not be loaded.',
              onRetry: retry,
            ),
          ),
          const SizedBox(height: WsSpace.x4),
          reviews.when(
            loading: () => const WsLoadingRows(count: 2),
            error: (e, _) => WsError(
              message: e is ReviewsCommunityException
                  ? e.message
                  : 'Reviews could not be loaded.',
              onRetry: retry,
            ),
            data: (list) => list.isEmpty
                ? Container(
                    decoration: wsPanel(context: context),
                    child: const WsEmpty(
                      icon: Icons.rate_review_outlined,
                      title: 'No reviews yet',
                      message:
                          'Verified applicants can review this scholarship '
                          'after they apply. Published reviews appear here.',
                    ),
                  )
                : WsList(
                    children: [
                      for (final r in list)
                        _ReviewRow(
                          review: r,
                          onReply: () => _openReply(context, ref, r),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _openReply(
    BuildContext context,
    WidgetRef ref,
    ScholarshipReview review,
  ) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierColor: const Color(0x40171717),
      builder: (_) => ReplyDialog(review: review),
    );
    if (saved == true) {
      ref.invalidate(scholarshipReviewsProvider(scholarshipId));
      if (context.mounted) showWsToast(context, 'Reply published.');
    }
  }
}

/// Quiet loading / error line shown in place of the summary panel.
class _SummaryStatus extends StatelessWidget {
  const _SummaryStatus({required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(WsSpace.x4),
      decoration: BoxDecoration(
        color: context.adapt(WsColors.n50),
        borderRadius: BorderRadius.circular(WsRadius.panel),
        border: Border.all(color: context.adapt(WsColors.n200)),
      ),
      child: Wrap(
        spacing: WsSpace.x3,
        runSpacing: WsSpace.x2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              message,
              style: WsText.small(context.adapt(WsColors.n600)),
            ),
          ),
          if (onRetry != null)
            WsButton(label: 'Retry', small: true, onPressed: onRetry),
        ],
      ),
    );
  }
}

class _SummaryPanel extends StatelessWidget {
  const _SummaryPanel({required this.summary});
  final ScholarshipReviewSummary summary;

  @override
  Widget build(BuildContext context) {
    final count = summary.reviewCount;
    final headline = summary.hasAverages
        ? '${summary.avgOverall!.toStringAsFixed(1)} / 5 overall'
        : '${wsPlural(count, 'review')} so far';
    final detail = summary.hasAverages
        ? 'Clarity ${summary.avgClarity?.toStringAsFixed(1) ?? '-'} · '
              'Communication ${summary.avgCommunication?.toStringAsFixed(1) ?? '-'} · '
              'Process ${summary.avgProcess?.toStringAsFixed(1) ?? '-'} · '
              '${wsPlural(count, 'review')}, ${summary.verifiedCount} from verified scholars'
        : 'Averages appear after $kReviewSummaryThreshold published reviews '
              '(${summary.reviewsUntilAverages} more needed).';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(WsSpace.x4),
      decoration: BoxDecoration(
        color: context.adapt(WsColors.n50),
        borderRadius: BorderRadius.circular(WsRadius.panel),
        border: Border.all(color: context.adapt(WsColors.n200)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(headline, style: WsText.section(context.adapt(WsColors.n950))),
          const SizedBox(height: WsSpace.x1),
          Text(detail, style: WsText.small(context.adapt(WsColors.n500))),
        ],
      ),
    );
  }
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({required this.review, required this.onReply});
  final ScholarshipReview review;
  final VoidCallback onReply;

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
              Text(
                '${review.overallRating.toStringAsFixed(1)} / 5',
                style: WsText.rowTitle(context.adapt(WsColors.n900)),
              ),
              if (review.isVerifiedScholar)
                const WsBadge('Verified Scholar', tone: WsTone.success),
              Text(
                wsShortDate(review.createdAt),
                style: WsText.small(context.adapt(WsColors.n500)),
              ),
            ],
          ),
          const SizedBox(height: WsSpace.x1),
          Text(
            reviewScoresText(review),
            style: WsText.small(context.adapt(WsColors.n600)),
          ),
          if (tip != null && tip.isNotEmpty) ...[
            const SizedBox(height: WsSpace.x2),
            Text(tip, style: WsText.body(context.adapt(WsColors.n700))),
          ],
          if (review.hasProviderReply) ...[
            const SizedBox(height: WsSpace.x3),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(WsSpace.x3),
              decoration: BoxDecoration(
                color: context.adapt(WsColors.n50),
                borderRadius: BorderRadius.circular(WsRadius.control),
                border: Border.all(color: context.adapt(WsColors.n200)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Your public reply',
                    style: WsText.label(context.adapt(WsColors.n500)),
                  ),
                  const SizedBox(height: WsSpace.x1),
                  Text(
                    review.providerReply!,
                    style: WsText.body(context.adapt(WsColors.n700)),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: WsSpace.x3),
          WsButton(
            label: review.hasProviderReply ? 'Edit reply' : 'Reply',
            icon: Icons.reply_rounded,
            small: true,
            onPressed: onReply,
          ),
        ],
      ),
    );
  }
}

/// Reply editor. Pops `true` once the server confirmed the reply.
class ReplyDialog extends ConsumerStatefulWidget {
  const ReplyDialog({super.key, required this.review});
  final ScholarshipReview review;

  @override
  ConsumerState<ReplyDialog> createState() => _ReplyDialogState();
}

class _ReplyDialogState extends ConsumerState<ReplyDialog> {
  late final TextEditingController _text = TextEditingController(
    text: widget.review.providerReply ?? '',
  );
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final invalid = ReviewsCommunityValidator.validateReply(_text.text);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    final repository = ref.read(reviewsRepositoryProvider);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await repository.reply(reviewId: widget.review.id, reply: _text.text);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ReviewsCommunityException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'The reply could not be saved. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.review.hasProviderReply;
    return WsDialog(
      title: editing ? 'Edit your reply' : 'Reply to this review',
      subtitle: 'Visible to every student. Keep it factual and courteous.',
      width: 520,
      footer: [
        WsButton(
          label: 'Cancel',
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
        ),
        WsButton.primary(
          label: editing ? 'Save reply' : 'Publish reply',
          busy: _saving,
          onPressed: _saving ? null : _submit,
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _text,
            enabled: !_saving,
            minLines: 3,
            maxLines: 6,
            maxLength: kMaxProviderReplyLength,
            maxLengthEnforcement: MaxLengthEnforcement.none,
            style: WsText.body(context.adapt(WsColors.n900)),
            decoration: wsInputDecoration(
              context: context,
              hint: 'Write a public reply',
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
