import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/admin/screens/reports_safety_screen.dart';
import 'package:scholaris/features/admin/presentation/admin_analytics_provider.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/community/presentation/admin_moderation_queue_screen.dart';
import 'package:scholaris/features/community/presentation/provider_reviews_sheet.dart';
import 'package:scholaris/features/community/providers/community_providers.dart';
import 'package:scholaris/features/community/repositories/community_repository.dart';
import 'package:scholaris/features/community/repositories/reviews_repository.dart';
import 'package:scholaris/features/provider/repositories/support_concern_repository.dart';
import 'package:scholaris/features/safety/data/safety_report_repository.dart';
import 'package:scholaris/features/safety/models/safety_report.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _sch = 'sch-1';
const _ts = '2026-12-07T08:00:00.000Z';

Map<String, dynamic> _review({
  String id = 'r1',
  String status = 'published',
  String? tip = 'Clear instructions and a quick response.',
  String? reply,
}) => {
  'id': id,
  'scholarship_id': _sch,
  'clarity_rating': 4,
  'communication_rating': 3,
  'process_rating': 5,
  'tip_text': tip,
  'is_verified_scholar': true,
  'status': status,
  'provider_reply': reply,
  'provider_replied_at': reply == null ? null : _ts,
  'created_at': _ts,
  'updated_at': _ts,
};

Map<String, dynamic> _post({String id = 'p1', String status = 'pending'}) => {
  'id': id,
  'author_id': 'student-9',
  'author_label': 'Maria',
  'topic': 'interview_tips',
  'title': 'How my DOST interview went',
  'body': 'Bring two photocopies of your grades and arrive early.',
  'is_verified_scholar': true,
  'moderation_status': status,
  'created_at': _ts,
};

class _FakeReviews implements ReviewsDataSource {
  List<Map<String, dynamic>> published = [];
  List<Map<String, dynamic>> rows = [];
  PostgrestException? writeError;
  final calls = <Map<String, Object?>>[];

  @override
  Future<Map<String, dynamic>?> fetchSummary(String id) async => {
    'review_count': published.length,
    'verified_count': published.length,
  };

  @override
  Future<List<Map<String, dynamic>>> fetchPublishedReviews(String id) async =>
      published;

  @override
  Future<List<Map<String, dynamic>>> fetchReviewRows({String? status}) async =>
      rows;

  @override
  Future<Map<String, dynamic>> replyToReview({
    required String reviewId,
    required String reply,
  }) async {
    calls.add({'op': 'reply', 'id': reviewId, 'reply': reply});
    if (writeError != null) throw writeError!;
    final i = published.indexWhere((r) => r['id'] == reviewId);
    published[i] = {
      ...published[i],
      'provider_reply': reply,
      'provider_replied_at': _ts,
    };
    return published[i];
  }

  @override
  Future<Map<String, dynamic>> moderateReview({
    required String reviewId,
    required String status,
  }) async {
    calls.add({'op': 'moderate', 'id': reviewId, 'status': status});
    if (writeError != null) throw writeError!;
    final i = rows.indexWhere((r) => r['id'] == reviewId);
    rows[i] = {...rows[i], 'status': status};
    return rows[i];
  }

  @override
  Future<Map<String, dynamic>> submitReview({
    required String scholarshipId,
    required int clarity,
    required int communication,
    required int process,
    String? tipText,
  }) => throw UnimplementedError();
}

class _NoSafetyReports extends SafetyReportRepository {
  @override
  Future<List<SafetyReport>> fetchAllReportsForAdmin() async => const [];
}

class _FakeCommunity implements CommunityDataSource {
  List<Map<String, dynamic>> rows = [];
  PostgrestException? writeError;
  final calls = <Map<String, Object?>>[];

  @override
  Future<List<Map<String, dynamic>>> fetchPostRows({
    String? authorId,
    String? moderationStatus,
  }) async => rows;

  @override
  Future<List<Map<String, dynamic>>> fetchFeed({
    String? topic,
    String? scholarshipId,
  }) async => const [];

  @override
  Future<Map<String, dynamic>> moderatePost({
    required String postId,
    required String status,
    String? note,
  }) async {
    calls.add({'id': postId, 'status': status, 'note': note});
    if (writeError != null) throw writeError!;
    final i = rows.indexWhere((r) => r['id'] == postId);
    rows[i] = {
      ...rows[i],
      'moderation_status': status,
      'moderation_note': note,
    };
    return rows[i];
  }

  @override
  Future<Map<String, dynamic>> createPost({
    required String topic,
    required String title,
    required String body,
    String? scholarshipId,
  }) => throw UnimplementedError();
}

Future<void> _pump(
  WidgetTester tester, {
  required Widget home,
  required _FakeReviews reviews,
  required _FakeCommunity community,
  Size size = const Size(1280, 800),
  bool dark = false,
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('user-1'),
        reviewsRepositoryProvider.overrideWithValue(
          ReviewsRepository(dataSource: reviews, currentUserId: () => 'user-1'),
        ),
        communityRepositoryProvider.overrideWithValue(
          CommunityRepository(
            dataSource: community,
            currentUserId: () => 'user-1',
          ),
        ),
      ],
      child: MaterialApp(
        theme: dark
            ? ThemeData(
                brightness: Brightness.dark,
                extensions: const [ScholarisColors.dark],
              )
            : ThemeData(extensions: const [ScholarisColors.light]),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(body: home),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _Host extends StatelessWidget {
  const _Host();
  @override
  Widget build(BuildContext context) => Center(
    child: TextButton(
      onPressed: () => showProviderReviewsSheet(
        context,
        scholarshipId: _sch,
        scholarshipTitle: 'Community scholarship',
      ),
      child: const Text('open reviews'),
    ),
  );
}

Future<void> _openSheet(WidgetTester tester) async {
  await tester.tap(find.text('open reviews'));
  await tester.pumpAndSettle();
}

void main() {
  group('provider reviews sheet', () {
    testWidgets('replies to a review and shows the saved reply', (
      tester,
    ) async {
      final reviews = _FakeReviews()..published = [_review()];
      await _pump(
        tester,
        home: const _Host(),
        reviews: reviews,
        community: _FakeCommunity(),
      );
      await _openSheet(tester);

      expect(find.text('Community scholarship'), findsOneWidget);
      expect(find.text('Verified Scholar'), findsOneWidget);
      expect(find.textContaining('Clarity 4/5'), findsOneWidget);
      expect(find.textContaining('1 more'), findsNothing);
      expect(find.textContaining('4 more needed'), findsOneWidget);

      await tester.tap(find.text('Reply'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '  Thank you for this!  ');
      await tester.tap(find.text('Publish reply'));
      await tester.pumpAndSettle();

      expect(reviews.calls.single, {
        'op': 'reply',
        'id': 'r1',
        'reply': 'Thank you for this!',
      });
      expect(find.text('Your public reply'), findsOneWidget);
      expect(find.text('Thank you for this!'), findsOneWidget);
      expect(find.text('Edit reply'), findsOneWidget);
      expect(find.text('Reply published.'), findsOneWidget);
    });

    testWidgets('edit reply starts from the existing reply', (tester) async {
      final reviews = _FakeReviews()..published = [_review(reply: 'Thanks!')];
      await _pump(
        tester,
        home: const _Host(),
        reviews: reviews,
        community: _FakeCommunity(),
      );
      await _openSheet(tester);
      await tester.tap(find.text('Edit reply'));
      await tester.pumpAndSettle();
      expect(find.text('Edit your reply'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Thanks!'), findsOneWidget);
    });

    testWidgets('validates blank and over-long replies without a call', (
      tester,
    ) async {
      final reviews = _FakeReviews()..published = [_review()];
      await _pump(
        tester,
        home: const _Host(),
        reviews: reviews,
        community: _FakeCommunity(),
      );
      await _openSheet(tester);
      await tester.tap(find.text('Reply'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Publish reply'));
      await tester.pumpAndSettle();
      expect(find.text('Write a reply first.'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'x' * 401);
      await tester.tap(find.text('Publish reply'));
      await tester.pumpAndSettle();
      expect(
        find.text('Replies are limited to 400 characters.'),
        findsOneWidget,
      );
      expect(reviews.calls, isEmpty);
    });

    testWidgets('shows a server refusal inline and stays open', (tester) async {
      final reviews = _FakeReviews()
        ..published = [_review()]
        ..writeError = const PostgrestException(
          message: 'Only the scholarship owner can reply.',
          code: '42501',
        );
      await _pump(
        tester,
        home: const _Host(),
        reviews: reviews,
        community: _FakeCommunity(),
      );
      await _openSheet(tester);
      await tester.tap(find.text('Reply'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Thank you');
      await tester.tap(find.text('Publish reply'));
      await tester.pumpAndSettle();

      expect(
        find.text('Only the scholarship owner can reply.'),
        findsOneWidget,
      );
      expect(find.text('Publish reply'), findsOneWidget);
      expect(find.text('Your public reply'), findsNothing);
    });

    testWidgets('empty state when there are no published reviews', (
      tester,
    ) async {
      await _pump(
        tester,
        home: const _Host(),
        reviews: _FakeReviews(),
        community: _FakeCommunity(),
      );
      await _openSheet(tester);
      expect(find.text('No reviews yet'), findsOneWidget);
    });
  });

  group('admin moderation queue', () {
    testWidgets('approves a pending post with a note', (tester) async {
      final community = _FakeCommunity()..rows = [_post()];
      await _pump(
        tester,
        home: const AdminModerationQueueScreen(),
        reviews: _FakeReviews(),
        community: community,
      );

      expect(find.text('Interview Tips'), findsOneWidget);
      expect(find.text('How my DOST interview went'), findsOneWidget);
      expect(find.textContaining('Maria'), findsOneWidget);
      expect(find.text('Verified Scholar'), findsOneWidget);

      await tester.tap(find.text('Approve'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Helpful, thanks.');
      await tester.tap(find.text('Approve post'));
      await tester.pumpAndSettle();

      expect(community.calls.single, {
        'id': 'p1',
        'status': 'approved',
        'note': 'Helpful, thanks.',
      });
      expect(find.text('No posts waiting'), findsOneWidget);
    });

    testWidgets('rejects a post without a note and blocks a long note', (
      tester,
    ) async {
      final community = _FakeCommunity()..rows = [_post()];
      await _pump(
        tester,
        home: const AdminModerationQueueScreen(),
        reviews: _FakeReviews(),
        community: community,
      );
      await tester.tap(find.text('Reject'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'n' * 281);
      await tester.tap(find.text('Reject post'));
      await tester.pumpAndSettle();
      expect(find.text('Notes are limited to 280 characters.'), findsOneWidget);
      expect(community.calls, isEmpty);

      await tester.enterText(find.byType(TextField), '');
      await tester.tap(find.text('Reject post'));
      await tester.pumpAndSettle();
      expect(community.calls.single, {
        'id': 'p1',
        'status': 'rejected',
        'note': null,
      });
      expect(find.text('No posts waiting'), findsOneWidget);
    });

    testWidgets('shows a moderation refusal inline in the dialog', (
      tester,
    ) async {
      final community = _FakeCommunity()
        ..rows = [_post()]
        ..writeError = const PostgrestException(
          message: 'Only platform admins can moderate.',
          code: '42501',
        );
      await _pump(
        tester,
        home: const AdminModerationQueueScreen(),
        reviews: _FakeReviews(),
        community: community,
      );
      await tester.tap(find.text('Approve'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Approve post'));
      await tester.pumpAndSettle();
      expect(find.text('Only platform admins can moderate.'), findsOneWidget);
      expect(find.text('How my DOST interview went'), findsWidgets);
    });

    testWidgets('hides and restores a scholarship review', (tester) async {
      final reviews = _FakeReviews()
        ..rows = [_review(), _review(id: 'r2', status: 'hidden', tip: null)];
      await _pump(
        tester,
        home: const AdminModerationQueueScreen(),
        reviews: reviews,
        community: _FakeCommunity(),
      );
      await tester.tap(find.text('Scholarship reviews'));
      await tester.pumpAndSettle();

      expect(find.text('Published'), findsOneWidget);
      expect(find.text('Hidden'), findsOneWidget);
      expect(find.textContaining('Clarity 4/5'), findsNWidgets(2));
      expect(
        find.text('Clear instructions and a quick response.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Hide'));
      await tester.pumpAndSettle();
      expect(find.text('Hide this review?'), findsOneWidget);
      await tester.tap(find.text('Hide review'));
      await tester.pumpAndSettle();
      expect(reviews.calls.last, {
        'op': 'moderate',
        'id': 'r1',
        'status': 'hidden',
      });
      expect(find.text('Hidden'), findsNWidgets(2));
      expect(find.text('Restore'), findsNWidgets(2));

      await tester.tap(find.text('Restore').last);
      await tester.pumpAndSettle();
      expect(reviews.calls.last['status'], 'published');
      expect(reviews.calls, hasLength(2));
    });

    testWidgets('shows an inline error when a review decision fails', (
      tester,
    ) async {
      final reviews = _FakeReviews()
        ..rows = [_review()]
        ..writeError = const PostgrestException(
          message: 'Only platform admins can moderate.',
          code: '42501',
        );
      await _pump(
        tester,
        home: const AdminModerationQueueScreen(),
        reviews: reviews,
        community: _FakeCommunity(),
      );
      await tester.tap(find.text('Scholarship reviews'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hide'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hide review'));
      await tester.pumpAndSettle();
      expect(find.text('Only platform admins can moderate.'), findsOneWidget);
      expect(find.text('Published'), findsOneWidget);
    });

    testWidgets('empty states for both queues', (tester) async {
      await _pump(
        tester,
        home: const AdminModerationQueueScreen(),
        reviews: _FakeReviews(),
        community: _FakeCommunity(),
      );
      expect(find.text('No posts waiting'), findsOneWidget);
      await tester.tap(find.text('Scholarship reviews'));
      await tester.pumpAndSettle();
      expect(find.text('No reviews yet'), findsOneWidget);
    });
  });

  testWidgets('Reports & safety links to the moderation queue and back', (
    tester,
  ) async {
    final community = _FakeCommunity()..rows = [_post()];
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserIdProvider.overrideWithValue('user-1'),
          safetyReportRepositoryProvider.overrideWithValue(_NoSafetyReports()),
          supportConcernsProvider(null).overrideWith((ref) async => []),
          adminAllApplicationsProvider.overrideWith((ref) async => []),
          scholarshipsProvider.overrideWith((ref) async => []),
          reviewsRepositoryProvider.overrideWithValue(
            ReviewsRepository(
              dataSource: _FakeReviews(),
              currentUserId: () => 'user-1',
            ),
          ),
          communityRepositoryProvider.overrideWithValue(
            CommunityRepository(
              dataSource: community,
              currentUserId: () => 'user-1',
            ),
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: ReportsSafetyScreen())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Community & review moderation'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Community & review moderation'));
    await tester.pumpAndSettle();
    expect(find.text('How my DOST interview went'), findsOneWidget);

    await tester.tap(find.text('Safety reports'));
    await tester.pumpAndSettle();
    expect(find.text('No reports have been filed'), findsOneWidget);
  });

  group('layout safety', () {
    final longTip = 'Very long unbroken review text ' * 12;
    for (final size in const [Size(360, 800), Size(1280, 800)]) {
      for (final dark in const [false, true]) {
        testWidgets(
          'moderation queue ${size.width.toInt()}px dark=$dark at 2x text',
          (tester) async {
            final reviews = _FakeReviews()
              ..rows = [_review(tip: longTip, reply: 'Reply ' * 40)];
            final community = _FakeCommunity()
              ..rows = [
                {..._post(), 'title': 'T' * 100, 'body': 'B' * 900},
              ];
            await _pump(
              tester,
              home: const AdminModerationQueueScreen(),
              reviews: reviews,
              community: community,
              size: size,
              dark: dark,
              textScale: 2,
            );
            expect(tester.takeException(), isNull);
            await tester.ensureVisible(find.text('Scholarship reviews'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Scholarship reviews'));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          },
        );

        testWidgets(
          'provider sheet ${size.width.toInt()}px dark=$dark at 2x text',
          (tester) async {
            final reviews = _FakeReviews()
              ..published = [_review(tip: longTip, reply: 'Reply ' * 40)];
            await _pump(
              tester,
              home: const _Host(),
              reviews: reviews,
              community: _FakeCommunity(),
              size: size,
              dark: dark,
              textScale: 2,
            );
            await _openSheet(tester);
            expect(tester.takeException(), isNull);
            await tester.ensureVisible(find.text('Edit reply'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Edit reply'));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });
}
