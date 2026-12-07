// lib/features/community/providers/community_providers.dart
//
// Riverpod entry points for scholarship reviews and the student community.
// Tests and previews override [reviewsRepositoryProvider] and
// [communityRepositoryProvider] with repositories built on fake data
// sources; nothing here touches Supabase directly.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/controllers/auth_controller.dart';
import '../models/community_models.dart';
import '../repositories/community_repository.dart';
import '../repositories/reviews_repository.dart';

final reviewsRepositoryProvider = Provider<ReviewsRepository>(
  (ref) =>
      ReviewsRepository(currentUserId: () => ref.read(currentUserIdProvider)),
);

final communityRepositoryProvider = Provider<CommunityRepository>(
  (ref) =>
      CommunityRepository(currentUserId: () => ref.read(currentUserIdProvider)),
);

/// Review count and gated averages for a scholarship id. Empty when signed
/// out. Invalidate after submitting or moderating a review.
final scholarshipReviewSummaryProvider = FutureProvider.autoDispose
    .family<ScholarshipReviewSummary, String>((ref, scholarshipId) async {
      final userId = ref.watch(currentUserIdProvider);
      if (userId == null) return ScholarshipReviewSummary.empty;
      return ref.watch(reviewsRepositoryProvider).fetchSummary(scholarshipId);
    });

/// Published reviews for a scholarship id, newest first, without reviewer
/// identities. Invalidate after submitting, replying or moderating.
final scholarshipReviewsProvider = FutureProvider.autoDispose
    .family<List<ScholarshipReview>, String>((ref, scholarshipId) async {
      final userId = ref.watch(currentUserIdProvider);
      if (userId == null) return const [];
      return ref.watch(reviewsRepositoryProvider).fetchReviews(scholarshipId);
    });

/// The signed-in student's own reviews in any status.
final myScholarshipReviewsProvider =
    FutureProvider.autoDispose<List<ScholarshipReview>>((ref) async {
      final userId = ref.watch(currentUserIdProvider);
      if (userId == null) return const [];
      return ref.watch(reviewsRepositoryProvider).fetchMyReviews();
    });

/// Admin queue: every review, newest first (empty for non-admins via RLS).
final reviewModerationQueueProvider =
    FutureProvider.autoDispose<List<ScholarshipReview>>((ref) async {
      final userId = ref.watch(currentUserIdProvider);
      if (userId == null) return const [];
      return ref.watch(reviewsRepositoryProvider).fetchReviewsForModeration();
    });

/// Approved posts, optionally for one topic (null = all topics).
final communityFeedProvider = FutureProvider.autoDispose
    .family<List<CommunityPost>, CommunityTopic?>((ref, topic) async {
      final userId = ref.watch(currentUserIdProvider);
      if (userId == null) return const [];
      return ref.watch(communityRepositoryProvider).fetchFeed(topic: topic);
    });

/// Approved posts anchored to one scholarship id (per-scholarship Q&A).
final scholarshipCommunityPostsProvider = FutureProvider.autoDispose
    .family<List<CommunityPost>, String>((ref, scholarshipId) async {
      final userId = ref.watch(currentUserIdProvider);
      if (userId == null) return const [];
      return ref
          .watch(communityRepositoryProvider)
          .fetchFeed(scholarshipId: scholarshipId);
    });

/// The signed-in student's own posts (pending, approved and rejected).
/// Invalidate after creating a post.
final myCommunityPostsProvider =
    FutureProvider.autoDispose<List<CommunityPost>>((ref) async {
      final userId = ref.watch(currentUserIdProvider);
      if (userId == null) return const [];
      return ref.watch(communityRepositoryProvider).fetchMyPosts();
    });

/// Admin queue: pending posts, oldest first. Invalidate after moderating.
final pendingModerationPostsProvider =
    FutureProvider.autoDispose<List<CommunityPost>>((ref) async {
      final userId = ref.watch(currentUserIdProvider);
      if (userId == null) return const [];
      return ref.watch(communityRepositoryProvider).fetchPendingPosts();
    });
