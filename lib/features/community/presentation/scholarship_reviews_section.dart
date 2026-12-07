// lib/features/community/presentation/scholarship_reviews_section.dart
//
// Verified-applicant reviews on the scholarship detail screen.
//
// Averages come only from the server summary (released at five published
// reviews); below that the section shows the review count and a calm note.
// Nothing here computes or invents an average. Whether a student may review
// is decided by the server RPC; a refusal is shown inline in the sheet.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/theme/app_typography.dart';

import '../models/community_models.dart';
import '../providers/community_providers.dart';
import '../repositories/community_exception.dart';
import '../services/reviews_community_validator.dart';

const String kReviewsPendingNote =
    'Ratings appear once $kReviewSummaryThreshold verified applicants review this program';

/// Small green "Verified scholar" pill shared by reviews and posts.
class VerifiedScholarBadge extends StatelessWidget {
  const VerifiedScholarBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.brandSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.verified_rounded, size: 13, color: c.brandSoftInk),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              'Verified scholar',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.style(
                AppTextRole.badge,
                fontSize: 11,
                color: c.brandSoftInk,
                height: 1.2,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ScholarshipReviewsSection extends ConsumerWidget {
  const ScholarshipReviewsSection({super.key, required this.scholarshipId});

  final String scholarshipId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final summaryAsync = ref.watch(scholarshipReviewSummaryProvider(scholarshipId));
    final reviewsAsync = ref.watch(scholarshipReviewsProvider(scholarshipId));
    final summary = summaryAsync.valueOrNull;
    final reviews = reviewsAsync.valueOrNull;
    final hasMine = reviews?.any((r) => r.isMine) ?? false;

    return Container(
      key: const ValueKey('scholarship-reviews-section'),
      padding: const EdgeInsets.all(18),
      decoration: c.cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Verified reviews',
            style: AppTypography.style(
              AppTextRole.cardTitle,
              fontSize: 17,
              color: c.textPrimary,
              height: 1.25,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 12),
          if (summaryAsync.hasError && summary == null)
            _InlineRetry(
              message: 'Reviews could not be loaded.',
              onRetry: () {
                ref.invalidate(scholarshipReviewSummaryProvider(scholarshipId));
                ref.invalidate(scholarshipReviewsProvider(scholarshipId));
              },
            )
          else if (summary == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            _SummaryBlock(summary: summary),
          if (reviews != null && reviews.isNotEmpty) ...[
            const SizedBox(height: 16),
            for (final review in reviews) ...[
              _ReviewTile(review: review),
              const SizedBox(height: 10),
            ],
          ] else if (reviews != null && summary != null) ...[
            const SizedBox(height: 12),
            Text(
              'No reviews yet.',
              style: _supporting(context),
            ),
          ],
          if (!hasMine && reviews != null) ...[
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: const ValueKey('write-review-button'),
                onPressed: () => showWriteReviewSheet(
                  context,
                  scholarshipId: scholarshipId,
                ),
                icon: const Icon(Icons.rate_review_outlined, size: 18),
                label: const Text('Write a review'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

TextStyle _supporting(BuildContext context) => AppTypography.style(
  AppTextRole.body,
  fontSize: 13,
  color: context.colors.textSupporting,
  height: 1.4,
  letterSpacing: 0,
);

class _InlineRetry extends StatelessWidget {
  const _InlineRetry({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 8,
    children: [
      Text(message, style: _supporting(context)),
      TextButton(onPressed: onRetry, child: const Text('Retry')),
    ],
  );
}

class _SummaryBlock extends StatelessWidget {
  const _SummaryBlock({required this.summary});
  final ScholarshipReviewSummary summary;

  @override
  Widget build(BuildContext context) {
    final count = summary.reviewCount;
    final countText = count == 1 ? '1 verified review' : '$count reviews';
    if (!summary.hasAverages) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            countText,
            key: const ValueKey('reviews-count'),
            style: AppTypography.style(
              AppTextRole.bodyEmphasis,
              fontSize: 14,
              color: context.colors.textPrimary,
              height: 1.3,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            kReviewsPendingNote,
            key: const ValueKey('reviews-pending-note'),
            style: _supporting(context),
          ),
        ],
      );
    }
    return Column(
      key: const ValueKey('reviews-averages'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          countText,
          key: const ValueKey('reviews-count'),
          style: _supporting(context),
        ),
        const SizedBox(height: 8),
        _AverageRow(label: 'Clarity', value: summary.avgClarity),
        _AverageRow(label: 'Communication', value: summary.avgCommunication),
        _AverageRow(label: 'Process', value: summary.avgProcess),
      ],
    );
  }
}

class _AverageRow extends StatelessWidget {
  const _AverageRow({required this.label, required this.value});
  final String label;
  final double? value;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.style(
                AppTextRole.body,
                fontSize: 14,
                color: c.textPrimary,
                height: 1.3,
                letterSpacing: 0,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value == null ? '–' : '${value!.toStringAsFixed(1)} / 5',
            style: AppTypography.style(
              AppTextRole.metric,
              fontSize: 15,
              color: c.textPrimary,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewTile extends StatelessWidget {
  const _ReviewTile({required this.review});
  final ScholarshipReview review;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tip = review.tipText;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surfaceSubtle,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (review.isVerifiedScholar) const VerifiedScholarBadge(),
              if (review.isMine)
                Text(
                  'Your review',
                  style: AppTypography.style(
                    AppTextRole.label,
                    fontSize: 12,
                    color: c.textSupporting,
                    height: 1.2,
                    letterSpacing: 0,
                  ),
                ),
            ],
          ),
          if (review.isVerifiedScholar || review.isMine)
            const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              _Score('Clarity', review.clarityRating),
              _Score('Communication', review.communicationRating),
              _Score('Process', review.processRating),
            ],
          ),
          if (tip != null && tip.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              tip,
              style: AppTypography.style(
                AppTextRole.body,
                fontSize: 14,
                color: c.textPrimary,
                height: 1.45,
                letterSpacing: 0,
              ),
            ),
          ],
          if (review.hasProviderReply) ...[
            const SizedBox(height: 10),
            Container(
              key: const ValueKey('provider-reply'),
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.fromBorderSide(c.hairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Reply from the provider',
                    style: AppTypography.style(
                      AppTextRole.label,
                      fontSize: 12,
                      color: c.textSupporting,
                      height: 1.3,
                      letterSpacing: 0,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    review.providerReply!,
                    style: AppTypography.style(
                      AppTextRole.body,
                      fontSize: 13,
                      color: c.textPrimary,
                      height: 1.4,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Score extends StatelessWidget {
  const _Score(this.label, this.value);
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label ',
            style: AppTypography.style(
              AppTextRole.caption,
              fontSize: 12,
              color: c.textSupporting,
              height: 1.3,
              letterSpacing: 0,
            ),
          ),
          TextSpan(
            text: '$value/5',
            style: AppTypography.style(
              AppTextRole.metric,
              fontSize: 13,
              color: c.textPrimary,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens the review composer. Resolves once the sheet is closed.
Future<void> showWriteReviewSheet(
  BuildContext context, {
  required String scholarshipId,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: context.colors.surface,
  builder: (_) => WriteReviewSheet(scholarshipId: scholarshipId),
);

class WriteReviewSheet extends ConsumerStatefulWidget {
  const WriteReviewSheet({super.key, required this.scholarshipId});
  final String scholarshipId;

  @override
  ConsumerState<WriteReviewSheet> createState() => _WriteReviewSheetState();
}

class _WriteReviewSheetState extends ConsumerState<WriteReviewSheet> {
  final _tip = TextEditingController();
  int? _clarity;
  int? _communication;
  int? _process;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _tip.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final invalid = ReviewsCommunityValidator.validateReview(
      clarity: _clarity,
      communication: _communication,
      process: _process,
      tip: _tip.text,
    );
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = ref.read(reviewsRepositoryProvider);
    final id = widget.scholarshipId;
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await repo.submitReview(
        scholarshipId: id,
        clarity: _clarity!,
        communication: _communication!,
        process: _process!,
        tipText: _tip.text,
      );
      ref.invalidate(scholarshipReviewSummaryProvider(id));
      ref.invalidate(scholarshipReviewsProvider(id));
      ref.invalidate(myScholarshipReviewsProvider);
      if (!mounted) return;
      Navigator.of(context).pop();
      messenger?.showSnackBar(
        const SnackBar(content: Text('Thanks — your review was added.')),
      );
    } on ReviewsCommunityException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.isDuplicate
            ? 'You have already reviewed this scholarship.'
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
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + inset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Write a review',
            style: AppTypography.style(
              AppTextRole.screenTitle,
              fontSize: 20,
              color: c.textPrimary,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Only applicants can review. Your name is never shown.',
            style: _supporting(context),
          ),
          const SizedBox(height: 16),
          _RatingPicker(
            label: 'Clarity',
            value: _clarity,
            onChanged: (v) => setState(() => _clarity = v),
          ),
          _RatingPicker(
            label: 'Communication',
            value: _communication,
            onChanged: (v) => setState(() => _communication = v),
          ),
          _RatingPicker(
            label: 'Process',
            value: _process,
            onChanged: (v) => setState(() => _process = v),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('review-tip-field'),
            controller: _tip,
            minLines: 3,
            maxLines: 6,
            maxLength: kMaxReviewTipLength,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Tip for other students (optional)',
              alignLabelWithHint: true,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              key: const ValueKey('review-error'),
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
              key: const ValueKey('submit-review-button'),
              onPressed: _busy ? null : _submit,
              child: Text(_busy ? 'Submitting…' : 'Submit review'),
            ),
          ),
        ],
      ),
    );
  }
}

class _RatingPicker extends StatelessWidget {
  const _RatingPicker({
    required this.label,
    required this.value,
    required this.onChanged,
  });
  final String label;
  final int? value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTypography.style(
              AppTextRole.label,
              fontSize: 14,
              color: c.textPrimary,
              height: 1.3,
              letterSpacing: 0,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (var i = kMinRating; i <= kMaxRating; i++) ...[
                if (i > kMinRating) const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: value == i,
                    label: '$label $i of $kMaxRating',
                    excludeSemantics: true,
                    child: InkWell(
                      key: ValueKey('rating-$label-$i'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => onChanged(i),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: value == i ? c.brandFill : c.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.fromBorderSide(c.hairline),
                        ),
                        child: Text(
                          '$i',
                          style: AppTypography.style(
                            AppTextRole.metric,
                            fontSize: 15,
                            color: value == i ? c.onBrand : c.textPrimary,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
