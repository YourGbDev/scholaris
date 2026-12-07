import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/community/presentation/community_feed_screen.dart';
import 'package:scholaris/features/community/presentation/scholarship_reviews_section.dart';
import 'package:scholaris/features/community/providers/community_providers.dart';
import 'package:scholaris/features/community/repositories/community_repository.dart';
import 'package:scholaris/features/community/repositories/reviews_repository.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'helpers/load_app_fonts.dart';

const _me = 'u';
const _sch = 'sch-1';
const _ts = '2026-12-01T08:00:00.000Z';

Map<String, dynamic> _review({
  String id = 'r1',
  String? tip,
  bool verified = false,
  String? reply,
  bool mine = false,
}) => {
  'id': id,
  'scholarship_id': _sch,
  'clarity_rating': 4,
  'communication_rating': 3,
  'process_rating': 5,
  'tip_text': tip,
  'is_verified_scholar': verified,
  'status': 'published',
  'provider_reply': reply,
  'created_at': _ts,
  'updated_at': _ts,
  'is_mine': mine,
};

Map<String, dynamic> _post({
  String id = 'p1',
  String topic = 'dost',
  String title = 'DOST tips',
  String status = 'approved',
  String? note,
  bool table = false,
}) => {
  'id': id,
  if (table) 'author_id': _me else 'author_label': 'Ana',
  'topic': topic,
  'title': title,
  'body': 'Bring two photocopies of your grades.',
  'is_verified_scholar': false,
  'moderation_status': status,
  'moderation_note': note,
  'created_at': _ts,
};

class _FakeReviews implements ReviewsDataSource {
  Map<String, dynamic>? summary;
  List<Map<String, dynamic>> reviews = [];
  Object? submitError;
  final submitted = <Map<String, Object?>>[];

  @override
  Future<Map<String, dynamic>?> fetchSummary(String id) async => summary;

  @override
  Future<List<Map<String, dynamic>>> fetchPublishedReviews(String id) async =>
      reviews;

  @override
  Future<Map<String, dynamic>> submitReview({
    required String scholarshipId,
    required int clarity,
    required int communication,
    required int process,
    String? tipText,
  }) async {
    if (submitError != null) throw submitError!;
    submitted.add({
      'c': clarity,
      'm': communication,
      'p': process,
      'tip': tipText,
    });
    return {
      ..._review(tip: tipText, mine: true),
      'student_id': _me,
      'clarity_rating': clarity,
      'communication_rating': communication,
      'process_rating': process,
    };
  }

  @override
  Future<Map<String, dynamic>> replyToReview({
    required String reviewId,
    required String reply,
  }) => throw UnimplementedError();

  @override
  Future<Map<String, dynamic>> moderateReview({
    required String reviewId,
    required String status,
  }) => throw UnimplementedError();

  @override
  Future<List<Map<String, dynamic>>> fetchReviewRows({String? status}) async =>
      const [];
}

class _FakeCommunity implements CommunityDataSource {
  List<Map<String, dynamic>> feed = [];
  List<Map<String, dynamic>> mine = [];
  final created = <Map<String, Object?>>[];

  @override
  Future<List<Map<String, dynamic>>> fetchFeed({
    String? topic,
    String? scholarshipId,
  }) async => feed;

  @override
  Future<List<Map<String, dynamic>>> fetchPostRows({
    String? authorId,
    String? moderationStatus,
  }) async => mine;

  @override
  Future<Map<String, dynamic>> createPost({
    required String topic,
    required String title,
    required String body,
    String? scholarshipId,
  }) async {
    created.add({'topic': topic, 'title': title, 'body': body});
    return {
      ..._post(topic: topic, title: title, status: 'pending', table: true),
      'body': body,
    };
  }

  @override
  Future<Map<String, dynamic>> moderatePost({
    required String postId,
    required String status,
    String? note,
  }) => throw UnimplementedError();
}

Future<void> _pump(
  WidgetTester tester, {
  required Widget child,
  required _FakeReviews reviews,
  required _FakeCommunity community,
  Size size = const Size(390, 844),
  double textScale = 1,
  bool dark = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWith((ref) => _me),
        scholarshipsProvider.overrideWith((ref) async => <Scholarship>[]),
        reviewsRepositoryProvider.overrideWithValue(
          ReviewsRepository(dataSource: reviews, currentUserId: () => _me),
        ),
        communityRepositoryProvider.overrideWithValue(
          CommunityRepository(dataSource: community, currentUserId: () => _me),
        ),
      ],
      child: MaterialApp(
        theme: scholarisTheme(),
        darkTheme: scholarisDarkTheme(),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        builder: (context, c) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: c!,
        ),
        home: child,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Widget _section() => const Scaffold(
  body: SingleChildScrollView(
    padding: EdgeInsets.all(20),
    child: ScholarshipReviewsSection(scholarshipId: _sch),
  ),
);

Future<void> _tapVisible(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadAppFonts);

  group('reviews section', () {
    testWidgets('under five reviews shows the count and no averages', (
      tester,
    ) async {
      final r = _FakeReviews()
        ..summary = {'review_count': 3, 'verified_count': 1}
        ..reviews = [_review(tip: 'Be early.')];
      await _pump(tester, child: _section(), reviews: r, community: _FakeCommunity());
      expect(find.byKey(const ValueKey('reviews-averages')), findsNothing);
      expect(find.text('3 reviews'), findsOneWidget);
      expect(find.text(kReviewsPendingNote), findsOneWidget);
      expect(find.textContaining('/ 5'), findsNothing);
    });

    testWidgets('five reviews show server averages', (tester) async {
      final r = _FakeReviews()
        ..summary = {
          'review_count': 5,
          'verified_count': 2,
          'avg_clarity': 4.2,
          'avg_communication': 3.8,
          'avg_process': 4.6,
          'avg_overall': 4.2,
        };
      await _pump(tester, child: _section(), reviews: r, community: _FakeCommunity());
      expect(find.byKey(const ValueKey('reviews-averages')), findsOneWidget);
      expect(find.text('4.2 / 5'), findsOneWidget);
      expect(find.text('3.8 / 5'), findsOneWidget);
      expect(find.text('4.6 / 5'), findsOneWidget);
      expect(find.text('5 reviews'), findsOneWidget);
      expect(find.text(kReviewsPendingNote), findsNothing);
    });

    testWidgets('shows verified badge, scores, tip and provider reply', (
      tester,
    ) async {
      final r = _FakeReviews()
        ..summary = {'review_count': 1}
        ..reviews = [
          _review(tip: 'Submit early.', verified: true, reply: 'Thank you!'),
          _review(id: 'r2'),
        ];
      await _pump(tester, child: _section(), reviews: r, community: _FakeCommunity());
      expect(find.text('Verified scholar'), findsOneWidget);
      expect(find.text('Submit early.'), findsOneWidget);
      expect(find.byKey(const ValueKey('provider-reply')), findsOneWidget);
      expect(find.text('Thank you!'), findsOneWidget);
      expect(
        find.textContaining('Clarity 4/5', findRichText: true),
        findsNWidgets(2),
      );
    });

    testWidgets('submitting a review calls the repository and closes', (
      tester,
    ) async {
      final r = _FakeReviews()..summary = {'review_count': 0};
      await _pump(tester, child: _section(), reviews: r, community: _FakeCommunity());
      await _tapVisible(tester, find.byKey(const ValueKey('write-review-button')));
      await _tapVisible(tester, find.byKey(const ValueKey('rating-Clarity-4')));
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('rating-Communication-3')),
      );
      await _tapVisible(tester, find.byKey(const ValueKey('rating-Process-5')));
      await tester.enterText(
        find.byKey(const ValueKey('review-tip-field')),
        '  Ask early.  ',
      );
      await _tapVisible(tester, find.byKey(const ValueKey('submit-review-button')));
      expect(r.submitted, [
        {'c': 4, 'm': 3, 'p': 5, 'tip': 'Ask early.'},
      ]);
      expect(find.byType(WriteReviewSheet), findsNothing);
    });

    testWidgets('incomplete ratings show an inline validation error', (
      tester,
    ) async {
      final r = _FakeReviews()..summary = {'review_count': 0};
      await _pump(tester, child: _section(), reviews: r, community: _FakeCommunity());
      await _tapVisible(tester, find.byKey(const ValueKey('write-review-button')));
      await _tapVisible(tester, find.byKey(const ValueKey('submit-review-button')));
      expect(find.text('Choose a rating.'), findsOneWidget);
      expect(r.submitted, isEmpty);
    });

    testWidgets('a server refusal is shown inline and the sheet stays', (
      tester,
    ) async {
      final r = _FakeReviews()
        ..summary = {'review_count': 0}
        ..submitError = const PostgrestException(
          message: 'Only applicants can review this scholarship.',
          code: '42501',
        );
      await _pump(tester, child: _section(), reviews: r, community: _FakeCommunity());
      await _tapVisible(tester, find.byKey(const ValueKey('write-review-button')));
      for (final k in ['Clarity', 'Communication', 'Process']) {
        await _tapVisible(tester, find.byKey(ValueKey('rating-$k-3')));
      }
      await _tapVisible(tester, find.byKey(const ValueKey('submit-review-button')));
      expect(
        find.text('Only applicants can review this scholarship.'),
        findsOneWidget,
      );
      expect(find.byType(WriteReviewSheet), findsOneWidget);
    });

    testWidgets('hides Write a review once the student has reviewed', (
      tester,
    ) async {
      final r = _FakeReviews()
        ..summary = {'review_count': 1}
        ..reviews = [_review(mine: true)];
      await _pump(tester, child: _section(), reviews: r, community: _FakeCommunity());
      expect(find.byKey(const ValueKey('write-review-button')), findsNothing);
      expect(find.text('Your review'), findsOneWidget);
    });
  });

  group('community screen', () {
    testWidgets('filters the feed by topic', (tester) async {
      final c = _FakeCommunity()
        ..feed = [
          _post(id: 'a', topic: 'dost', title: 'DOST essay'),
          _post(id: 'b', topic: 'ched', title: 'CHED docs'),
        ];
      await _pump(
        tester,
        child: const CommunityFeedScreen(),
        reviews: _FakeReviews(),
        community: c,
      );
      expect(find.text('DOST essay'), findsOneWidget);
      expect(find.text('CHED docs'), findsOneWidget);
      await _tapVisible(tester, find.byKey(const ValueKey('topic-ched')));
      expect(find.text('DOST essay'), findsNothing);
      expect(find.text('CHED docs'), findsOneWidget);
      expect(find.text('Ana'), findsOneWidget);
    });

    testWidgets('My posts shows pending, approved and rejected states', (
      tester,
    ) async {
      final c = _FakeCommunity()
        ..mine = [
          _post(id: 'a', title: 'Pending one', status: 'pending', table: true),
          _post(id: 'b', title: 'Live one', status: 'approved', table: true),
          _post(
            id: 'c',
            title: 'Rejected one',
            status: 'rejected',
            note: 'Please remove the phone number.',
            table: true,
          ),
        ];
      await _pump(
        tester,
        child: const CommunityFeedScreen(),
        reviews: _FakeReviews(),
        community: c,
      );
      await _tapVisible(tester, find.byKey(const ValueKey('view-mine')));
      expect(find.text('Pending review'), findsOneWidget);
      expect(find.text('Approved'), findsOneWidget);
      expect(find.text('Rejected'), findsOneWidget);
      expect(
        find.text('Moderator note: Please remove the phone number.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('topic-all')), findsNothing);
    });

    testWidgets('creating a post validates then confirms moderation', (
      tester,
    ) async {
      final c = _FakeCommunity();
      await _pump(
        tester,
        child: const CommunityFeedScreen(),
        reviews: _FakeReviews(),
        community: c,
      );
      await _tapVisible(tester, find.byKey(const ValueKey('write-post-button')));
      await _tapVisible(tester, find.byKey(const ValueKey('submit-post-button')));
      expect(find.text('Choose a topic.'), findsOneWidget);
      await _tapVisible(
        tester,
        find.byKey(const ValueKey('compose-topic-interview_tips')),
      );
      await tester.enterText(find.byKey(const ValueKey('post-title-field')), 'Hi');
      await _tapVisible(tester, find.byKey(const ValueKey('submit-post-button')));
      expect(find.textContaining('Titles need'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('post-title-field')),
        'Interview prep',
      );
      await tester.enterText(
        find.byKey(const ValueKey('post-body-field')),
        'Practice answering why you deserve it.',
      );
      await _tapVisible(tester, find.byKey(const ValueKey('submit-post-button')));
      expect(c.created.single['topic'], 'interview_tips');
      expect(c.created.single['title'], 'Interview prep');
      expect(find.text(kPostSubmittedMessage), findsOneWidget);
      expect(find.byType(WritePostSheet), findsNothing);
    });
  });

  group('overflow safety', () {
    for (final dark in [false, true]) {
      for (final width in [320.0, 390.0]) {
        testWidgets(
          'no overflow dark=$dark width=$width at 2x text',
          (tester) async {
            final r = _FakeReviews()
              ..summary = {
                'review_count': 7,
                'avg_clarity': 4.0,
                'avg_communication': 3.5,
                'avg_process': 4.5,
                'avg_overall': 4.0,
              }
              ..reviews = [
                _review(
                  tip: 'Averyveryveryverylongunbrokenword ' * 6,
                  verified: true,
                  reply: 'Salamat sa inyong feedback, ' * 5,
                  mine: true,
                ),
              ];
            final c = _FakeCommunity()
              ..feed = [
                _post(
                  title: 'A very long community post title that keeps going',
                ),
              ];
            final size = Size(width, 700);
            await _pump(
              tester,
              child: _section(),
              reviews: r,
              community: c,
              size: size,
              textScale: 2,
              dark: dark,
            );
            expect(tester.takeException(), isNull);
            await _pump(
              tester,
              child: const CommunityFeedScreen(),
              reviews: r,
              community: c,
              size: size,
              textScale: 2,
              dark: dark,
            );
            expect(tester.takeException(), isNull);
            await _tapVisible(
              tester,
              find.byKey(const ValueKey('write-post-button')),
            );
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });
}
