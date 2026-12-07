// lib/features/community/repositories/community_repository.dart
//
// Moderated student community posts (migration 0055).
//
// SECURITY: posts are created and moderated only through SECURITY DEFINER
// RPCs. Every post starts pending; the verified-scholar badge is computed by
// the server. The public feed (community_feed_posts) exposes approved posts
// with a first-name label only. There are no direct messages.
//
// The data source is injectable so UI and unit tests run without Supabase.

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/community_models.dart';
import '../services/reviews_community_validator.dart';
import 'community_exception.dart';

/// Low-level calls returning raw rows exactly as Supabase does.
abstract class CommunityDataSource {
  /// community_feed_posts rows (approved only), newest first.
  Future<List<Map<String, dynamic>>> fetchFeed({
    String? topic,
    String? scholarshipId,
  });

  /// community_posts table rows, newest first. RLS returns the caller's own
  /// posts, or every post for an active admin.
  Future<List<Map<String, dynamic>>> fetchPostRows({
    String? authorId,
    String? moderationStatus,
  });

  /// rpc create_community_post(p_topic, p_title, p_body, p_scholarship_id)
  Future<Map<String, dynamic>> createPost({
    required String topic,
    required String title,
    required String body,
    String? scholarshipId,
  });

  /// rpc moderate_community_post(p_post_id, p_status, p_note)
  Future<Map<String, dynamic>> moderatePost({
    required String postId,
    required String status,
    String? note,
  });
}

class SupabaseCommunityDataSource implements CommunityDataSource {
  SupabaseCommunityDataSource({SupabaseClient? client})
    : _overrideClient = client;
  final SupabaseClient? _overrideClient;
  SupabaseClient get _client => _overrideClient ?? Supabase.instance.client;

  @override
  Future<List<Map<String, dynamic>>> fetchFeed({
    String? topic,
    String? scholarshipId,
  }) async {
    var query = _client.from('community_feed_posts').select();
    if (topic != null) query = query.eq('topic', topic);
    if (scholarshipId != null) {
      query = query.eq('scholarship_id', scholarshipId);
    }
    final rows = await query.order('created_at', ascending: false).limit(100);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchPostRows({
    String? authorId,
    String? moderationStatus,
  }) async {
    var query = _client.from('community_posts').select();
    if (authorId != null) query = query.eq('author_id', authorId);
    if (moderationStatus != null) {
      query = query.eq('moderation_status', moderationStatus);
    }
    final rows = await query.order('created_at', ascending: false).limit(200);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<Map<String, dynamic>> createPost({
    required String topic,
    required String title,
    required String body,
    String? scholarshipId,
  }) async => singleCommunityRow(
    await _client.rpc(
      'create_community_post',
      params: {
        'p_topic': topic,
        'p_title': title,
        'p_body': body,
        'p_scholarship_id': scholarshipId,
      },
    ),
  );

  @override
  Future<Map<String, dynamic>> moderatePost({
    required String postId,
    required String status,
    String? note,
  }) async => singleCommunityRow(
    await _client.rpc(
      'moderate_community_post',
      params: {'p_post_id': postId, 'p_status': status, 'p_note': note},
    ),
  );
}

class CommunityRepository {
  CommunityRepository({
    CommunityDataSource? dataSource,
    String? Function()? currentUserId,
  }) : _dataSource = dataSource ?? SupabaseCommunityDataSource(),
       _currentUserId =
           currentUserId ??
           (() => Supabase.instance.client.auth.currentUser?.id);

  final CommunityDataSource _dataSource;
  final String? Function() _currentUserId;

  String _requireUser() {
    final id = _currentUserId();
    if (id == null) {
      throw const ReviewsCommunityException('Sign in to continue.');
    }
    return id;
  }

  /// Approved posts, newest first, optionally for one [topic] or
  /// [scholarshipId]. Empty when signed out.
  Future<List<CommunityPost>> fetchFeed({
    CommunityTopic? topic,
    String? scholarshipId,
  }) async {
    if (_currentUserId() == null) return const [];
    final rows = await guardCommunityCall(
      () => _dataSource.fetchFeed(
        topic: topic?.code,
        scholarshipId: scholarshipId,
      ),
    );
    return [
      for (final row in rows)
        if ((topic == null || row['topic'] == topic.code) &&
            (scholarshipId == null || row['scholarship_id'] == scholarshipId))
          CommunityPost.fromJson(row),
    ];
  }

  /// The signed-in student's own posts in every moderation state.
  Future<List<CommunityPost>> fetchMyPosts() async {
    final userId = _currentUserId();
    if (userId == null) return const [];
    final rows = await guardCommunityCall(
      () => _dataSource.fetchPostRows(authorId: userId),
    );
    return [
      for (final row in rows)
        if (row['author_id'] == userId)
          CommunityPost.fromJson(row).copyWith(isMine: true),
    ];
  }

  /// Posts awaiting moderation, oldest first (admin queue; RLS returns
  /// nothing to non-admins).
  Future<List<CommunityPost>> fetchPendingPosts() => fetchPostsForModeration(
    status: ModerationStatus.pending,
    oldestFirst: true,
  );

  /// Posts for the admin moderation screen, optionally by [status].
  Future<List<CommunityPost>> fetchPostsForModeration({
    ModerationStatus? status,
    bool oldestFirst = false,
  }) async {
    _requireUser();
    final rows = await guardCommunityCall(
      () => _dataSource.fetchPostRows(moderationStatus: status?.code),
    );
    final posts = [
      for (final row in rows)
        if (status == null || row['moderation_status'] == status.code)
          CommunityPost.fromJson(row),
    ];
    if (oldestFirst) {
      posts.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    }
    return posts;
  }

  /// Submits a post for moderation. It stays [ModerationStatus.pending]
  /// until an admin approves it.
  Future<CommunityPost> createPost({
    required CommunityTopic topic,
    required String title,
    required String body,
    String? scholarshipId,
  }) async {
    final userId = _requireUser();
    final error = ReviewsCommunityValidator.validatePost(
      topic: topic,
      title: title,
      body: body,
    );
    if (error != null) throw ReviewsCommunityException(error);
    final row = await guardCommunityCall(
      () => _dataSource.createPost(
        topic: topic.code,
        title: ReviewsCommunityValidator.normalize(title),
        body: ReviewsCommunityValidator.normalize(body),
        scholarshipId: scholarshipId,
      ),
    );
    final post = CommunityPost.fromJson(row);
    if (post.authorId != userId || !post.isPending) {
      throw StateError('The server did not confirm this post.');
    }
    return post.copyWith(isMine: true);
  }

  /// Approves or rejects a post (active platform admins only).
  Future<CommunityPost> moderate({
    required String postId,
    required ModerationStatus status,
    String? note,
  }) async {
    _requireUser();
    if (status == ModerationStatus.pending) {
      throw const ReviewsCommunityException('Choose approve or reject.');
    }
    final error = ReviewsCommunityValidator.validateModerationNote(note);
    if (error != null) throw ReviewsCommunityException(error);
    final row = await guardCommunityCall(
      () => _dataSource.moderatePost(
        postId: postId,
        status: status.code,
        note: ReviewsCommunityValidator.normalizeOptional(note),
      ),
    );
    final post = CommunityPost.fromJson(row);
    if (post.id != postId || post.moderationStatus != status) {
      throw StateError('The server did not confirm this decision.');
    }
    return post;
  }
}
