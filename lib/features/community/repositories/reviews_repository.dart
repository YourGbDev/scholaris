// lib/features/community/repositories/reviews_repository.dart
//
// Verified-applicant scholarship reviews (migration 0055).
//
// SECURITY: every write is a SECURITY DEFINER RPC bound to auth.uid(). The
// server decides who may review (a real non-draft, non-withdrawn
// application), computes the verified-scholar badge, gates averages behind
// five published reviews, limits replies to verified owners and moderation
// to active admins. Client checks here only give earlier, friendlier errors.
//
// The data source is injectable so UI and unit tests run without Supabase.

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/community_models.dart';
import '../services/reviews_community_validator.dart';
import 'community_exception.dart';

/// Low-level calls returning raw rows exactly as Supabase does.
abstract class ReviewsDataSource {
  /// rpc scholarship_review_summary(p_scholarship_id) -> one row.
  Future<Map<String, dynamic>?> fetchSummary(String scholarshipId);

  /// rpc list_scholarship_reviews(p_scholarship_id): published, no ids.
  Future<List<Map<String, dynamic>>> fetchPublishedReviews(
    String scholarshipId,
  );

  /// rpc submit_scholarship_review(...)
  Future<Map<String, dynamic>> submitReview({
    required String scholarshipId,
    required int clarity,
    required int communication,
    required int process,
    String? tipText,
  });

  /// rpc reply_to_scholarship_review(p_review_id, p_reply)
  Future<Map<String, dynamic>> replyToReview({
    required String reviewId,
    required String reply,
  });

  /// rpc moderate_scholarship_review(p_review_id, p_status)
  Future<Map<String, dynamic>> moderateReview({
    required String reviewId,
    required String status,
  });

  /// scholarship_reviews table rows, newest first. RLS returns only the
  /// caller's own reviews, or every review for an active admin.
  Future<List<Map<String, dynamic>>> fetchReviewRows({String? status});
}

class SupabaseReviewsDataSource implements ReviewsDataSource {
  SupabaseReviewsDataSource({SupabaseClient? client})
    : _overrideClient = client;
  final SupabaseClient? _overrideClient;
  SupabaseClient get _client => _overrideClient ?? Supabase.instance.client;

  @override
  Future<Map<String, dynamic>?> fetchSummary(String scholarshipId) async {
    final rows = communityRows(
      await _client.rpc(
        'scholarship_review_summary',
        params: {'p_scholarship_id': scholarshipId},
      ),
    );
    return rows.isEmpty ? null : rows.first;
  }

  @override
  Future<List<Map<String, dynamic>>> fetchPublishedReviews(
    String scholarshipId,
  ) async => communityRows(
    await _client.rpc(
      'list_scholarship_reviews',
      params: {'p_scholarship_id': scholarshipId},
    ),
  );

  @override
  Future<Map<String, dynamic>> submitReview({
    required String scholarshipId,
    required int clarity,
    required int communication,
    required int process,
    String? tipText,
  }) async => singleCommunityRow(
    await _client.rpc(
      'submit_scholarship_review',
      params: {
        'p_scholarship_id': scholarshipId,
        'p_clarity': clarity,
        'p_communication': communication,
        'p_process': process,
        'p_tip_text': tipText,
      },
    ),
  );

  @override
  Future<Map<String, dynamic>> replyToReview({
    required String reviewId,
    required String reply,
  }) async => singleCommunityRow(
    await _client.rpc(
      'reply_to_scholarship_review',
      params: {'p_review_id': reviewId, 'p_reply': reply},
    ),
  );

  @override
  Future<Map<String, dynamic>> moderateReview({
    required String reviewId,
    required String status,
  }) async => singleCommunityRow(
    await _client.rpc(
      'moderate_scholarship_review',
      params: {'p_review_id': reviewId, 'p_status': status},
    ),
  );

  @override
  Future<List<Map<String, dynamic>>> fetchReviewRows({String? status}) async {
    var query = _client.from('scholarship_reviews').select();
    if (status != null) query = query.eq('status', status);
    final rows = await query.order('created_at', ascending: false).limit(200);
    return List<Map<String, dynamic>>.from(rows);
  }
}

class ReviewsRepository {
  ReviewsRepository({
    ReviewsDataSource? dataSource,
    String? Function()? currentUserId,
  }) : _dataSource = dataSource ?? SupabaseReviewsDataSource(),
       _currentUserId =
           currentUserId ??
           (() => Supabase.instance.client.auth.currentUser?.id);

  final ReviewsDataSource _dataSource;
  final String? Function() _currentUserId;

  String _requireUser() {
    final id = _currentUserId();
    if (id == null) {
      throw const ReviewsCommunityException('Sign in to continue.');
    }
    return id;
  }

  /// Review count and (from five published reviews) averages.
  Future<ScholarshipReviewSummary> fetchSummary(String scholarshipId) async {
    _requireUser();
    final row = await guardCommunityCall(
      () => _dataSource.fetchSummary(scholarshipId),
    );
    return row == null
        ? ScholarshipReviewSummary.empty
        : ScholarshipReviewSummary.fromJson(row);
  }

  /// Published reviews for [scholarshipId], newest first, without
  /// reviewer identities. [ScholarshipReview.isMine] marks the caller's own.
  Future<List<ScholarshipReview>> fetchReviews(String scholarshipId) async {
    _requireUser();
    final rows = await guardCommunityCall(
      () => _dataSource.fetchPublishedReviews(scholarshipId),
    );
    return [
      for (final row in rows)
        if (row['scholarship_id'] == scholarshipId)
          ScholarshipReview.fromJson(row),
    ];
  }

  /// Submits the signed-in student's single review for [scholarshipId].
  /// Duplicate reviews surface as [ReviewsCommunityException.isDuplicate].
  Future<ScholarshipReview> submitReview({
    required String scholarshipId,
    required int clarity,
    required int communication,
    required int process,
    String? tipText,
  }) async {
    final userId = _requireUser();
    final error = ReviewsCommunityValidator.validateReview(
      clarity: clarity,
      communication: communication,
      process: process,
      tip: tipText,
    );
    if (error != null) throw ReviewsCommunityException(error);
    final row = await guardCommunityCall(
      () => _dataSource.submitReview(
        scholarshipId: scholarshipId,
        clarity: clarity,
        communication: communication,
        process: process,
        tipText: ReviewsCommunityValidator.normalizeOptional(tipText),
      ),
    );
    final review = ScholarshipReview.fromJson(row);
    if (review.scholarshipId != scholarshipId ||
        (review.studentId != null && review.studentId != userId)) {
      throw StateError('The server did not confirm this review.');
    }
    return review.copyWith(isMine: true);
  }

  /// Posts or replaces the owner's single public reply.
  Future<ScholarshipReview> reply({
    required String reviewId,
    required String reply,
  }) async {
    _requireUser();
    final error = ReviewsCommunityValidator.validateReply(reply);
    if (error != null) throw ReviewsCommunityException(error);
    final clean = ReviewsCommunityValidator.normalize(reply);
    final row = await guardCommunityCall(
      () => _dataSource.replyToReview(reviewId: reviewId, reply: clean),
    );
    final review = ScholarshipReview.fromJson(row);
    if (review.id != reviewId || review.providerReply == null) {
      throw StateError('The server did not confirm this reply.');
    }
    return review;
  }

  /// Hides or restores a review (active platform admins only).
  Future<ScholarshipReview> moderate({
    required String reviewId,
    required ReviewStatus status,
  }) async {
    _requireUser();
    final row = await guardCommunityCall(
      () => _dataSource.moderateReview(reviewId: reviewId, status: status.code),
    );
    final review = ScholarshipReview.fromJson(row);
    if (review.id != reviewId || review.status != status) {
      throw StateError('The server did not confirm this change.');
    }
    return review;
  }

  /// The signed-in student's own reviews (any status), newest first.
  Future<List<ScholarshipReview>> fetchMyReviews() async {
    final userId = _currentUserId();
    if (userId == null) return const [];
    final rows = await guardCommunityCall(_dataSource.fetchReviewRows);
    return [
      for (final row in rows)
        if (row['student_id'] == userId)
          ScholarshipReview.fromJson(row).copyWith(isMine: true),
    ];
  }

  /// Every review for the admin moderation queue (RLS returns nothing to
  /// non-admins), optionally filtered by [status].
  Future<List<ScholarshipReview>> fetchReviewsForModeration({
    ReviewStatus? status,
  }) async {
    _requireUser();
    final rows = await guardCommunityCall(
      () => _dataSource.fetchReviewRows(status: status?.code),
    );
    return [
      for (final row in rows)
        if (status == null || row['status'] == status.code)
          ScholarshipReview.fromJson(row),
    ];
  }
}
