import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/community/models/community_models.dart';
import 'package:scholaris/features/community/providers/community_providers.dart';
import 'package:scholaris/features/community/repositories/community_exception.dart';
import 'package:scholaris/features/community/repositories/community_repository.dart';
import 'package:scholaris/features/community/repositories/reviews_repository.dart';
import 'package:scholaris/features/community/services/reviews_community_validator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _me = 'student-1';
const _sch = 'sch-1';
const _ts = '2026-12-07T08:00:00.000Z';

Map<String, dynamic> _reviewRow({
  String id = 'r1',
  String scholarshipId = _sch,
  String? studentId = _me,
  int c = 4,
  int m = 3,
  int p = 5,
  String? tip,
  String status = 'published',
  String? reply,
  bool? isMine,
}) => {
  'id': id,
  'scholarship_id': scholarshipId,
  'student_id': ?studentId,
  'clarity_rating': c,
  'communication_rating': m,
  'process_rating': p,
  'tip_text': tip,
  'is_verified_scholar': false,
  'status': status,
  'provider_reply': reply,
  'provider_replied_at': reply == null ? null : _ts,
  'created_at': _ts,
  'updated_at': _ts,
  'is_mine': ?isMine,
};

Map<String, dynamic> _postRow({
  String id = 'p1',
  String? authorId = _me,
  String topic = 'dost',
  String status = 'pending',
  String createdAt = _ts,
  String? scholarshipId,
}) => {
  'id': id,
  'author_id': authorId,
  'scholarship_id': scholarshipId,
  'topic': topic,
  'title': 'DOST tips',
  'body': 'Bring two photocopies of your grades.',
  'is_verified_scholar': false,
  'moderation_status': status,
  'created_at': createdAt,
};

class FakeReviewsDataSource implements ReviewsDataSource {
  final calls = <String>[];
  Map<String, dynamic>? summary;
  List<Map<String, dynamic>> published = [];
  List<Map<String, dynamic>> tableRows = [];
  Map<String, dynamic> Function(Map<String, Object?> args)? onWrite;
  PostgrestException? error;
  Map<String, Object?> lastArgs = {};

  Future<T> _run<T>(
    String name,
    Map<String, Object?> args,
    T Function() f,
  ) async {
    calls.add(name);
    lastArgs = args;
    if (error != null) throw error!;
    return f();
  }

  @override
  Future<Map<String, dynamic>?> fetchSummary(String scholarshipId) =>
      _run('summary', {'id': scholarshipId}, () => summary);

  @override
  Future<List<Map<String, dynamic>>> fetchPublishedReviews(String id) =>
      _run('list', {'id': id}, () => published);

  @override
  Future<List<Map<String, dynamic>>> fetchReviewRows({String? status}) =>
      _run('rows', {'status': status}, () => tableRows);

  @override
  Future<Map<String, dynamic>> submitReview({
    required String scholarshipId,
    required int clarity,
    required int communication,
    required int process,
    String? tipText,
  }) {
    final args = {
      'scholarshipId': scholarshipId,
      'c': clarity,
      'm': communication,
      'p': process,
      'tip': tipText,
    };
    return _run(
      'submit',
      args,
      () =>
          onWrite?.call(args) ??
          _reviewRow(
            scholarshipId: scholarshipId,
            c: clarity,
            m: communication,
            p: process,
            tip: tipText,
          ),
    );
  }

  @override
  Future<Map<String, dynamic>> replyToReview({
    required String reviewId,
    required String reply,
  }) {
    final args = {'reviewId': reviewId, 'reply': reply};
    return _run(
      'reply',
      args,
      () => onWrite?.call(args) ?? _reviewRow(id: reviewId, reply: reply),
    );
  }

  @override
  Future<Map<String, dynamic>> moderateReview({
    required String reviewId,
    required String status,
  }) {
    final args = {'reviewId': reviewId, 'status': status};
    return _run(
      'moderate',
      args,
      () => onWrite?.call(args) ?? _reviewRow(id: reviewId, status: status),
    );
  }
}

class FakeCommunityDataSource implements CommunityDataSource {
  final calls = <String>[];
  List<Map<String, dynamic>> feed = [];
  List<Map<String, dynamic>> rows = [];
  Map<String, dynamic> Function(Map<String, Object?> args)? onWrite;
  PostgrestException? error;
  Map<String, Object?> lastArgs = {};

  Future<T> _run<T>(
    String name,
    Map<String, Object?> args,
    T Function() f,
  ) async {
    calls.add(name);
    lastArgs = args;
    if (error != null) throw error!;
    return f();
  }

  @override
  Future<List<Map<String, dynamic>>> fetchFeed({
    String? topic,
    String? scholarshipId,
  }) => _run('feed', {
    'topic': topic,
    'scholarshipId': scholarshipId,
  }, () => feed);

  @override
  Future<List<Map<String, dynamic>>> fetchPostRows({
    String? authorId,
    String? moderationStatus,
  }) => _run('rows', {
    'authorId': authorId,
    'status': moderationStatus,
  }, () => rows);

  @override
  Future<Map<String, dynamic>> createPost({
    required String topic,
    required String title,
    required String body,
    String? scholarshipId,
  }) {
    final args = {
      'topic': topic,
      'title': title,
      'body': body,
      'scholarshipId': scholarshipId,
    };
    return _run(
      'create',
      args,
      () =>
          onWrite?.call(args) ??
          {
            ..._postRow(topic: topic, scholarshipId: scholarshipId),
            'title': title,
            'body': body,
          },
    );
  }

  @override
  Future<Map<String, dynamic>> moderatePost({
    required String postId,
    required String status,
    String? note,
  }) {
    final args = {'postId': postId, 'status': status, 'note': note};
    return _run(
      'moderate',
      args,
      () =>
          onWrite?.call(args) ??
          {
            ..._postRow(id: postId, status: status),
            'moderated_by': 'admin-1',
            'moderated_at': _ts,
            'moderation_note': note,
          },
    );
  }
}

/// Reference predicate for multi-line text, written independently of the
/// validator's regular expressions.
bool _hasBadControl(String s, {required bool multiline}) => s.codeUnits.any(
  (u) =>
      (u < 0x20 && !(multiline && (u == 0x09 || u == 0x0A || u == 0x0D))) ||
      u == 0x7F,
);

void main() {
  group('enums', () {
    test('codes round-trip and unknown codes are rejected', () {
      for (final t in CommunityTopic.values) {
        expect(CommunityTopic.fromCode(t.code), t);
      }
      expect(CommunityTopic.ormocLgu.code, 'ormoc_lgu');
      expect(CommunityTopic.tryFromCode('gossip'), isNull);
      expect(() => CommunityTopic.fromCode('gossip'), throwsFormatException);
      expect(ModerationStatus.fromCode('rejected'), ModerationStatus.rejected);
      expect(() => ModerationStatus.fromCode(null), throwsFormatException);
      expect(ReviewStatus.fromCode('hidden'), ReviewStatus.hidden);
      expect(() => ReviewStatus.fromCode('deleted'), throwsFormatException);
    });

    test('topic codes match the 0055 CHECK list', () {
      expect(CommunityTopic.values.map((t) => t.code), [
        'dost',
        'ched',
        'ormoc_lgu',
        'document_guides',
        'interview_tips',
        'general',
      ]);
    });
  });

  group('ScholarshipReview', () {
    test('parses the anonymous RPC shape', () {
      final json = _reviewRow(studentId: null, isMine: true)..remove('status');
      final r = ScholarshipReview.fromJson(json);
      expect(r.studentId, isNull);
      expect(r.status, ReviewStatus.published);
      expect(r.isMine, isTrue);
      expect(r.overallRating, 4.0);
      expect(r.hasProviderReply, isFalse);
    });

    test('round-trips through toJson and supports value equality', () {
      final r = ScholarshipReview.fromJson(
        _reviewRow(reply: 'Thanks', status: 'hidden', tip: 'Apply early'),
      );
      final copy = ScholarshipReview.fromJson(r.toJson());
      expect(copy, r);
      expect(copy.hashCode, r.hashCode);
      expect(r.isHidden, isTrue);
      expect(r.providerRepliedAt, DateTime.parse(_ts));
    });

    test('copyWith can clear nullable fields', () {
      final r = ScholarshipReview.fromJson(_reviewRow(tip: 'x', reply: 'y'));
      final cleared = r.copyWith(tipText: null, providerReply: null);
      expect(cleared.tipText, isNull);
      expect(cleared.providerReply, isNull);
      expect(r.copyWith(), r);
      expect(r.copyWith(clarityRating: 1), isNot(r));
    });

    test('accepts numeric strings for ratings', () {
      final r = ScholarshipReview.fromJson(
        _reviewRow()..['clarity_rating'] = '2',
      );
      expect(r.clarityRating, 2);
    });
  });

  group('ScholarshipReviewSummary', () {
    test('keeps averages null below the threshold', () {
      final s = ScholarshipReviewSummary.fromJson({
        'review_count': 3,
        'verified_count': 1,
        'avg_clarity': null,
        'avg_communication': null,
        'avg_process': null,
        'avg_overall': null,
      });
      expect(s.hasAverages, isFalse);
      expect(s.reviewsUntilAverages, 2);
      expect(ScholarshipReviewSummary.empty.reviewsUntilAverages, 5);
    });

    test('parses numeric strings and round-trips', () {
      final s = ScholarshipReviewSummary.fromJson({
        'review_count': 5,
        'verified_count': 2,
        'avg_clarity': '3.40',
        'avg_communication': 3.4,
        'avg_process': 3.8,
        'avg_overall': '3.53',
      });
      expect(s.hasAverages, isTrue);
      expect(s.avgClarity, 3.4);
      expect(s.avgOverall, 3.53);
      expect(s.reviewsUntilAverages, 0);
      expect(ScholarshipReviewSummary.fromJson(s.toJson()), s);
      expect(s.copyWith(avgOverall: null).hasAverages, isFalse);
    });
  });

  group('CommunityPost', () {
    test('parses the feed shape with no author id', () {
      final p = CommunityPost.fromJson({
        'id': 'p1',
        'scholarship_id': null,
        'scholarship_title': null,
        'topic': 'interview_tips',
        'title': 'What they asked',
        'body': 'They asked about my goals.',
        'is_verified_scholar': true,
        'author_label': 'Maria',
        'created_at': _ts,
        'is_mine': false,
      });
      expect(p.authorId, isNull);
      expect(p.isApproved, isTrue);
      expect(p.displayAuthor, 'Maria');
      expect(p.topic, CommunityTopic.interviewTips);
    });

    test('falls back to Scholar and round-trips the table shape', () {
      final p = CommunityPost.fromJson(_postRow(status: 'rejected'));
      expect(p.displayAuthor, 'Scholar');
      expect(p.isRejected, isTrue);
      expect(CommunityPost.fromJson(p.toJson()), p);
      expect(p.copyWith(authorLabel: '  '), isNot(p));
      expect(p.copyWith(authorLabel: '  ').displayAuthor, 'Scholar');
    });
  });

  group('ReviewsCommunityValidator', () {
    test('ratings must be 1..5', () {
      expect(ReviewsCommunityValidator.validateRating(null), isNotNull);
      for (final bad in [-1, 0, 6, 100]) {
        expect(ReviewsCommunityValidator.validateRating(bad), isNotNull);
      }
      for (var ok = 1; ok <= 5; ok++) {
        expect(ReviewsCommunityValidator.validateRating(ok), isNull);
      }
    });

    test('tips are optional, trimmed and limited to 400 code points', () {
      expect(ReviewsCommunityValidator.validateTip(null), isNull);
      expect(ReviewsCommunityValidator.validateTip('   '), isNull);
      expect(ReviewsCommunityValidator.validateTip('  ${'a' * 400}  '), isNull);
      expect(ReviewsCommunityValidator.validateTip('a' * 401), isNotNull);
      // 400 emoji are 800 UTF-16 units but 400 code points (server counts 400).
      expect(ReviewsCommunityValidator.validateTip('🎓' * 400), isNull);
      expect(
        ReviewsCommunityValidator.validateTip('Line one\nLine two'),
        isNull,
      );
      expect(ReviewsCommunityValidator.validateTip('bell\u0007'), isNotNull);
    });

    test('replies are required and limited to 400', () {
      expect(ReviewsCommunityValidator.validateReply(null), isNotNull);
      expect(ReviewsCommunityValidator.validateReply('  '), isNotNull);
      expect(ReviewsCommunityValidator.validateReply('Thank you!'), isNull);
      expect(ReviewsCommunityValidator.validateReply('r' * 401), isNotNull);
    });

    test('titles are 3..120 on one line; bodies 10..1000', () {
      expect(ReviewsCommunityValidator.validateTitle('Hi'), isNotNull);
      expect(ReviewsCommunityValidator.validateTitle('  Hey  '), isNull);
      expect(ReviewsCommunityValidator.validateTitle('t' * 120), isNull);
      expect(ReviewsCommunityValidator.validateTitle('t' * 121), isNotNull);
      expect(ReviewsCommunityValidator.validateTitle('Two\nlines'), isNotNull);
      expect(ReviewsCommunityValidator.validateBody('too short'), isNotNull);
      expect(ReviewsCommunityValidator.validateBody('b' * 10), isNull);
      expect(ReviewsCommunityValidator.validateBody('b' * 1000), isNull);
      expect(ReviewsCommunityValidator.validateBody('b' * 1001), isNotNull);
      expect(
        ReviewsCommunityValidator.validateBody('Line one\nLine two\ttab'),
        isNull,
      );
      expect(
        ReviewsCommunityValidator.validateBody('escape \u001b sequence'),
        isNotNull,
      );
      expect(
        ReviewsCommunityValidator.validatePost(
          topic: null,
          title: 'Valid title',
          body: 'A valid body here',
        ),
        'Choose a topic.',
      );
      expect(
        ReviewsCommunityValidator.validateModerationNote('n' * 281),
        isNotNull,
      );
      expect(ReviewsCommunityValidator.validateModerationNote(null), isNull);
    });

    test('property: validators agree with an independent reference', () {
      final random = Random(20261207);
      const alphabet = 'abc XYZ 🎓\n\t\r\u0000\u0007\u001b\u007f.';
      final runes = alphabet.runes.toList();
      String randomText(int maxLength) => String.fromCharCodes([
        for (var i = 0; i < random.nextInt(maxLength + 1); i++)
          runes[random.nextInt(runes.length)],
      ]);
      for (var i = 0; i < 2000; i++) {
        final tip = randomText(420);
        final t = tip.trim();
        final tipOk =
            t.isEmpty ||
            (t.runes.length <= 400 && !_hasBadControl(t, multiline: true));
        expect(
          ReviewsCommunityValidator.validateTip(tip) == null,
          tipOk,
          reason: tip,
        );

        final title = randomText(130);
        final tt = title.trim();
        final titleOk =
            tt.runes.length >= 3 &&
            tt.runes.length <= 120 &&
            !_hasBadControl(tt, multiline: false);
        expect(
          ReviewsCommunityValidator.validateTitle(title) == null,
          titleOk,
          reason: title,
        );

        final body = randomText(1020);
        final bt = body.trim();
        final bodyOk =
            bt.runes.length >= 10 &&
            bt.runes.length <= 1000 &&
            !_hasBadControl(bt, multiline: true);
        expect(ReviewsCommunityValidator.validateBody(body) == null, bodyOk);

        final rating = random.nextInt(9) - 2;
        expect(
          ReviewsCommunityValidator.validateRating(rating) == null,
          rating >= 1 && rating <= 5,
        );
      }
    });
  });

  group('ReviewsRepository', () {
    late FakeReviewsDataSource source;
    late ReviewsRepository repo;
    String? user;

    setUp(() {
      user = _me;
      source = FakeReviewsDataSource();
      repo = ReviewsRepository(dataSource: source, currentUserId: () => user);
    });

    test('signed-out callers are refused before any server call', () async {
      user = null;
      await expectLater(
        repo.fetchSummary(_sch),
        throwsA(isA<ReviewsCommunityException>()),
      );
      expect(await repo.fetchMyReviews(), isEmpty);
      expect(source.calls, isEmpty);
    });

    test('summary is empty when the RPC returns no row', () async {
      expect(await repo.fetchSummary(_sch), ScholarshipReviewSummary.empty);
      source.summary = {'review_count': 2};
      expect((await repo.fetchSummary(_sch)).reviewCount, 2);
    });

    test('invalid reviews never reach the server', () async {
      await expectLater(
        repo.submitReview(
          scholarshipId: _sch,
          clarity: 0,
          communication: 3,
          process: 3,
        ),
        throwsA(isA<ReviewsCommunityException>()),
      );
      await expectLater(
        repo.submitReview(
          scholarshipId: _sch,
          clarity: 3,
          communication: 3,
          process: 3,
          tipText: 'x' * 401,
        ),
        throwsA(isA<ReviewsCommunityException>()),
      );
      expect(source.calls, isEmpty);
    });

    test('submits a trimmed tip and blank tips as null', () async {
      final r = await repo.submitReview(
        scholarshipId: _sch,
        clarity: 5,
        communication: 4,
        process: 3,
        tipText: '  Apply early  ',
      );
      expect(source.lastArgs['tip'], 'Apply early');
      expect(r.isMine, isTrue);
      await repo.submitReview(
        scholarshipId: _sch,
        clarity: 5,
        communication: 4,
        process: 3,
        tipText: '   ',
      );
      expect(source.lastArgs['tip'], isNull);
    });

    test('duplicate reviews surface with the server code', () async {
      source.error = const PostgrestException(
        message: 'You have already reviewed this scholarship.',
        code: '23505',
      );
      await expectLater(
        repo.submitReview(
          scholarshipId: _sch,
          clarity: 3,
          communication: 3,
          process: 3,
        ),
        throwsA(
          isA<ReviewsCommunityException>()
              .having((e) => e.isDuplicate, 'isDuplicate', isTrue)
              .having((e) => e.message, 'message', contains('already')),
        ),
      );
    });

    test('a mismatched server response is not reported as success', () async {
      source.onWrite = (_) => _reviewRow(studentId: 'someone-else');
      await expectLater(
        repo.submitReview(
          scholarshipId: _sch,
          clarity: 3,
          communication: 3,
          process: 3,
        ),
        throwsStateError,
      );
      source.onWrite = (_) => _reviewRow(id: 'other');
      await expectLater(
        repo.reply(reviewId: 'r1', reply: 'Thanks'),
        throwsStateError,
      );
      source.onWrite = (_) => _reviewRow(id: 'r1', status: 'published');
      await expectLater(
        repo.moderate(reviewId: 'r1', status: ReviewStatus.hidden),
        throwsStateError,
      );
    });

    test('reply trims text and rejects blanks locally', () async {
      await expectLater(
        repo.reply(reviewId: 'r1', reply: '   '),
        throwsA(isA<ReviewsCommunityException>()),
      );
      expect(source.calls, isEmpty);
      final r = await repo.reply(reviewId: 'r1', reply: '  Thanks!  ');
      expect(source.lastArgs['reply'], 'Thanks!');
      expect(r.providerReply, 'Thanks!');
    });

    test('forbidden refusals carry the server message', () async {
      source.error = const PostgrestException(
        message: 'You cannot reply to this review.',
        code: '42501',
      );
      await expectLater(
        repo.reply(reviewId: 'r1', reply: 'Hi'),
        throwsA(
          isA<ReviewsCommunityException>().having(
            (e) => e.isForbidden,
            'isForbidden',
            isTrue,
          ),
        ),
      );
    });

    test('lists filter to the requested scholarship and own rows', () async {
      source.published = [
        _reviewRow(studentId: null),
        _reviewRow(id: 'r2', scholarshipId: 'other', studentId: null),
      ];
      expect((await repo.fetchReviews(_sch)).map((r) => r.id), ['r1']);
      source.tableRows = [
        _reviewRow(),
        _reviewRow(id: 'r3', studentId: 'someone-else'),
      ];
      final mine = await repo.fetchMyReviews();
      expect(mine.map((r) => r.id), ['r1']);
      expect(mine.single.isMine, isTrue);
      final hidden = await repo.fetchReviewsForModeration(
        status: ReviewStatus.hidden,
      );
      expect(hidden, isEmpty);
      expect(source.lastArgs['status'], 'hidden');
    });
  });

  group('CommunityRepository', () {
    late FakeCommunityDataSource source;
    late CommunityRepository repo;
    String? user;

    setUp(() {
      user = _me;
      source = FakeCommunityDataSource();
      repo = CommunityRepository(dataSource: source, currentUserId: () => user);
    });

    test('creates pending posts with trimmed text', () async {
      final post = await repo.createPost(
        topic: CommunityTopic.dost,
        title: '  DOST tips  ',
        body: '  Bring two photocopies.  ',
        scholarshipId: _sch,
      );
      expect(source.lastArgs['title'], 'DOST tips');
      expect(source.lastArgs['body'], 'Bring two photocopies.');
      expect(source.lastArgs['topic'], 'dost');
      expect(post.isPending, isTrue);
      expect(post.isMine, isTrue);
    });

    test('invalid posts never reach the server', () async {
      await expectLater(
        repo.createPost(
          topic: CommunityTopic.general,
          title: 'Hi',
          body: 'Long enough body',
        ),
        throwsA(isA<ReviewsCommunityException>()),
      );
      await expectLater(
        repo.createPost(
          topic: CommunityTopic.general,
          title: 'Hello',
          body: 'short',
        ),
        throwsA(isA<ReviewsCommunityException>()),
      );
      expect(source.calls, isEmpty);
    });

    test('a post the server did not leave pending is not trusted', () async {
      source.onWrite = (_) => _postRow(status: 'approved');
      await expectLater(
        repo.createPost(
          topic: CommunityTopic.general,
          title: 'Hello there',
          body: 'Long enough body text',
        ),
        throwsStateError,
      );
      source.onWrite = (_) => _postRow(authorId: 'someone-else');
      await expectLater(
        repo.createPost(
          topic: CommunityTopic.general,
          title: 'Hello there',
          body: 'Long enough body text',
        ),
        throwsStateError,
      );
    });

    test('daily limit refusals are recognisable', () async {
      source.error = const PostgrestException(
        message: "You have reached today's post limit.",
        code: '54000',
      );
      await expectLater(
        repo.createPost(
          topic: CommunityTopic.general,
          title: 'Hello there',
          body: 'Long enough body text',
        ),
        throwsA(
          isA<ReviewsCommunityException>().having(
            (e) => e.isRateLimited,
            'isRateLimited',
            isTrue,
          ),
        ),
      );
    });

    test('moderation requires a decision and confirms the result', () async {
      await expectLater(
        repo.moderate(postId: 'p1', status: ModerationStatus.pending),
        throwsA(isA<ReviewsCommunityException>()),
      );
      await expectLater(
        repo.moderate(
          postId: 'p1',
          status: ModerationStatus.approved,
          note: 'n' * 281,
        ),
        throwsA(isA<ReviewsCommunityException>()),
      );
      expect(source.calls, isEmpty);
      final post = await repo.moderate(
        postId: 'p1',
        status: ModerationStatus.rejected,
        note: '  Off topic ',
      );
      expect(source.lastArgs['note'], 'Off topic');
      expect(post.isRejected, isTrue);
      source.onWrite = (_) => _postRow(id: 'p1', status: 'pending');
      await expectLater(
        repo.moderate(postId: 'p1', status: ModerationStatus.approved),
        throwsStateError,
      );
    });

    test('feed is empty when signed out and filters by topic', () async {
      user = null;
      expect(await repo.fetchFeed(), isEmpty);
      expect(source.calls, isEmpty);
      user = _me;
      source.feed = [
        {..._postRow(authorId: null, status: 'approved'), 'author_label': 'Ana'}
          ..remove('moderation_status'),
        {
          ..._postRow(id: 'p2', authorId: null, topic: 'ched'),
          'author_label': 'Ben',
        }..remove('moderation_status'),
      ];
      final dost = await repo.fetchFeed(topic: CommunityTopic.dost);
      expect(dost.map((p) => p.id), ['p1']);
      expect(dost.single.isApproved, isTrue);
      expect(source.lastArgs['topic'], 'dost');
    });

    test('my posts and the pending queue', () async {
      source.rows = [
        _postRow(id: 'new', createdAt: '2026-12-07T10:00:00.000Z'),
        _postRow(id: 'old', createdAt: '2026-12-06T10:00:00.000Z'),
        _postRow(id: 'theirs', authorId: 'someone-else', status: 'approved'),
      ];
      final mine = await repo.fetchMyPosts();
      expect(mine.map((p) => p.id), ['new', 'old']);
      expect(source.lastArgs['authorId'], _me);
      final queue = await repo.fetchPendingPosts();
      expect(queue.map((p) => p.id), ['old', 'new']);
      expect(source.lastArgs['status'], 'pending');
    });
  });

  group('providers', () {
    ProviderContainer container({
      required String? userId,
      required FakeReviewsDataSource reviews,
      required FakeCommunityDataSource community,
    }) {
      final c = ProviderContainer(
        overrides: [
          currentUserIdProvider.overrideWithValue(userId),
          reviewsRepositoryProvider.overrideWithValue(
            ReviewsRepository(dataSource: reviews, currentUserId: () => userId),
          ),
          communityRepositoryProvider.overrideWithValue(
            CommunityRepository(
              dataSource: community,
              currentUserId: () => userId,
            ),
          ),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('signed-out providers return empty without server calls', () async {
      final reviews = FakeReviewsDataSource();
      final community = FakeCommunityDataSource();
      final c = container(userId: null, reviews: reviews, community: community);
      expect(
        await c.read(scholarshipReviewSummaryProvider(_sch).future),
        ScholarshipReviewSummary.empty,
      );
      expect(await c.read(scholarshipReviewsProvider(_sch).future), isEmpty);
      expect(await c.read(communityFeedProvider(null).future), isEmpty);
      expect(await c.read(myCommunityPostsProvider.future), isEmpty);
      expect(await c.read(pendingModerationPostsProvider.future), isEmpty);
      expect(reviews.calls, isEmpty);
      expect(community.calls, isEmpty);
    });

    test('signed-in providers read through the repositories', () async {
      final reviews = FakeReviewsDataSource()
        ..summary = {'review_count': 1}
        ..published = [_reviewRow(studentId: null)];
      final community = FakeCommunityDataSource()
        ..feed = [
          {..._postRow(authorId: null, topic: 'ched'), 'author_label': 'Ana'}
            ..remove('moderation_status'),
        ]
        ..rows = [_postRow()];
      final c = container(userId: _me, reviews: reviews, community: community);
      expect(
        (await c.read(scholarshipReviewSummaryProvider(_sch).future))
            .reviewCount,
        1,
      );
      expect(
        await c.read(scholarshipReviewsProvider(_sch).future),
        hasLength(1),
      );
      expect(
        await c.read(communityFeedProvider(CommunityTopic.ched).future),
        hasLength(1),
      );
      expect(await c.read(myCommunityPostsProvider.future), hasLength(1));
      expect(await c.read(pendingModerationPostsProvider.future), hasLength(1));
    });
  });
}
