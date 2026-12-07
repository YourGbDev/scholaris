import 'dart:async';

import 'package:scholaris/features/home/presentation/widgets/student_tab_entrance.dart';
// Widget tests for the Day 10 tracking surface.
//
// Covers the new first-class Applications tab, the status filter bar with live
// per-status counts, the compact summary (total / pending / approved), filtered
// empty states, responsive narrow-screen rendering, and the user-scoping of
// both the filtered list and the filter choice itself. Existing Day 6 tracking
// behavior is preserved and verified by applications_screen_test.dart.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:scholaris/features/applications/presentation/application_status_chip.dart';
import 'package:scholaris/features/applications/presentation/applications_screen.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/applications/repositories/application_repository.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/bookmarks/providers/bookmarks_provider.dart';
import 'package:scholaris/features/bookmarks/repositories/bookmark_repository.dart';
import 'package:scholaris/features/home/presentation/home_screen.dart';
import 'package:scholaris/features/profile/models/student_profile.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/profile/repositories/profile_repository.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/features/scholarships/repositories/scholarship_repository.dart';
import 'package:scholaris/shared/theme/app_motion.dart';
import 'package:scholaris/shared/utils/constants.dart';

import 'helpers/fake_application_data_source.dart';
import 'helpers/fake_bookmark_data_source.dart';
import 'helpers/fake_profile_data_source.dart';
import 'helpers/fake_scholarship_data_source.dart';

StudentProfile _student() => StudentProfile(
  id: 'user-a',
  fullName: 'Maria Santos',
  nationality: 'Filipino',
  region: 'NCR',
  gpa: 3.2,
  yearLevel: 2,
  course: 'BS Computer Science',
  monthlyFamilyIncome: 15000,
  setupComplete: true,
);

Future<void> _seedApplication(
  FakeApplicationDataSource applications,
  String userId, {
  required String scholarshipId,
  required String status,
  String? updatedAt,
}) {
  return applications.insertApplication(userId, {
    'user_id': userId,
    'scholarship_id': scholarshipId,
    'status': status,
    'applied_at': '2026-08-27T00:00:00Z',
    'updated_at': ?updatedAt,
  });
}

/// Pumps the Applications screen (embedded as a tab body) with the user-scoped
/// providers backed by in-memory fakes.
Widget _wrap({
  required FakeApplicationDataSource applications,
  FakeScholarshipDataSource? scholarships,
  String? userId = 'user-a',
}) {
  return ProviderScope(
    overrides: [
      currentUserIdProvider.overrideWithValue(userId),
      applicationRepositoryProvider.overrideWith(
        (ref) => ApplicationRepository(
          dataSource: applications,
          currentUserId: () => userId,
        ),
      ),
      scholarshipRepositoryProvider.overrideWith(
        (ref) => ScholarshipRepository(
          dataSource: scholarships ?? FakeScholarshipDataSource(),
        ),
      ),
    ],
    child: const MaterialApp(home: ApplicationsScreen(embedded: true)),
  );
}

/// Wires the real HomeScreen shell (four tabs) with all feature providers,
/// mirroring the production dependency graph.
Widget _wrapHomeScreen({
  FakeApplicationDataSource? applications,
  FakeScholarshipDataSource? scholarships,
}) {
  final profileSource = FakeProfileDataSource();
  profileSource.upsertProfile('user-a', _student().toDbRow());

  return ProviderScope(
    overrides: [
      currentUserIdProvider.overrideWithValue('user-a'),
      profileRepositoryProvider.overrideWith(
        (ref) => ProfileRepository(
          dataSource: profileSource,
          currentUserId: () => 'user-a',
        ),
      ),
      bookmarkRepositoryProvider.overrideWith(
        (ref) => BookmarkRepository(
          dataSource: FakeBookmarkDataSource(),
          currentUserId: () => 'user-a',
        ),
      ),
      scholarshipRepositoryProvider.overrideWith(
        (ref) => ScholarshipRepository(
          dataSource: scholarships ?? FakeScholarshipDataSource(),
        ),
      ),
      applicationRepositoryProvider.overrideWith(
        (ref) => ApplicationRepository(
          dataSource: applications ?? FakeApplicationDataSource(),
          currentUserId: () => 'user-a',
        ),
      ),
    ],
    child: const MaterialApp(home: HomeScreen()),
  );
}

/// A controllable [AuthSessionNotifier]: starts signed out and lets the test
/// drive sign-in/sign-out like the real session boundary would.
class _TestAuthNotifier extends AuthSessionNotifier {
  @override
  AuthSession? build() => null;

  void signInAs(String userId) => state = AuthSession(userId: userId);
  void signOut() => state = null;
}

class _Harness {
  _Harness() {
    container = ProviderContainer(
      overrides: [
        authSessionProvider.overrideWith(() => auth),
        applicationRepositoryProvider.overrideWith(
          (ref) => ApplicationRepository(
            dataSource: applications,
            currentUserId: () => currentUser,
          ),
        ),
        scholarshipRepositoryProvider.overrideWith(
          (ref) => ScholarshipRepository(dataSource: scholarships),
        ),
      ],
    );
    container.read(authSessionProvider);
  }

  final _TestAuthNotifier auth = _TestAuthNotifier();
  final FakeApplicationDataSource applications = FakeApplicationDataSource();
  final FakeScholarshipDataSource scholarships = FakeScholarshipDataSource();

  late final ProviderContainer container;

  /// The user id the repositories believe is signed in.
  String? currentUser;

  void signInAs(String userId) {
    currentUser = userId;
    auth.signInAs(userId);
  }

  void signOut() {
    currentUser = null;
    auth.signOut();
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('late scholarship results appear without a second loading fade', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(440, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final gate = Completer<List<Map<String, dynamic>>>();
    await tester.pumpWidget(
      _wrapHomeScreen(scholarships: _DelayedScholarships(gate)),
    );
    // Wait beyond the shared entrance before releasing deliberately late data.
    await tester.pump(const Duration(milliseconds: 1300));
    gate.complete(FakeScholarshipDataSource.defaultRows);
    for (var i = 0; i < 6; i++) {
      await tester.pump();
    }
    expect(
      find.byType(CrossFadeLoading),
      findsNothing,
      reason: 'A completed visit clock must not be followed by an independent whole-list fade.',
    );
    final rows = find.byWidgetPredicate(
      (w) => w is StudentTabReveal && w.order >= 3,
    );
    expect(rows, findsWidgets);
    for (final element in rows.evaluate()) {
      final fades = find.descendant(
        of: find.byWidget(element.widget),
        matching: find.byType(FadeTransition),
      );
      expect(tester.widget<FadeTransition>(fades.first).opacity.value, 1);
    }
    await tester.tap(find.byKey(const ValueKey('student-nav-discover')));
    await tester.pumpAndSettle();
    expect(find.byType(CrossFadeLoading), findsNothing);
  });

  testWidgets(
    'real student tabs replay section fades without replacing their scroll views',
    (tester) async {
      tester.view.physicalSize = const Size(440, 956);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final applications = FakeApplicationDataSource();
      await _seedApplication(
        applications,
        'user-a',
        scholarshipId: 'sch-dost',
        status: 'submitted',
      );
      await tester.pumpWidget(_wrapHomeScreen(applications: applications));
      await tester.pumpAndSettle();
      for (final tab in ['discover', 'tracker', 'profile', 'home']) {
        await tester.tap(find.byKey(ValueKey('student-nav-$tab')));
        await tester.pump();
        final headings = find.byWidgetPredicate(
          (w) =>
              w is StudentTabReveal &&
              (w.order == 0 || w.structural) &&
              !w.immediate,
        );
        final rows = find.byWidgetPredicate(
          (w) =>
              w is StudentTabReveal &&
              w.order > 0 &&
              !w.structural &&
              !w.immediate,
        );
        expect(
          headings,
          findsWidgets,
          reason: '$tab heading must join the shared visit clock',
        );
        expect(
          rows,
          findsWidgets,
          reason: '$tab content rows must have their own fade phase',
        );
        FadeTransition phase(Finder wrapper) => tester.widget<FadeTransition>(
          find
              .descendant(
                of: wrapper.first,
                matching: find.byType(FadeTransition),
              )
              .first,
        );
        expect(phase(headings).opacity.value, 0);
        expect(phase(rows).opacity.value, 0);
        final scrollState = tester.state<ScrollableState>(
          find.byType(Scrollable).first,
        );
        await tester.pump(const Duration(milliseconds: 30));
        expect(phase(headings).opacity.value, 0);
        await tester.pump(const Duration(milliseconds: 60));
        expect(phase(headings).opacity.value, inExclusiveRange(0, 1));
        expect(phase(rows).opacity.value, 0);
        final structuralTitles = tab == 'profile'
            ? [
                'Verified Credentials',
                'Documents & quick actions',
                'Account & settings',
              ]
            : tab == 'discover'
            ? ['Browse all scholarships']
            : <String>[];
        for (final title in structuralTitles) {
          final text = find.text(title, skipOffstage: false);
          if (text.evaluate().isEmpty) continue;
          var hasStructuralReveal = false;
          text.evaluate().first.visitAncestorElements((element) {
            final widget = element.widget;
            if (widget is StudentTabReveal && !widget.immediate) {
              hasStructuralReveal = widget.structural || widget.order == 0;
              return false;
            }
            return true;
          });
          expect(
            hasStructuralReveal,
            isTrue,
            reason: '$title must appear before cards',
          );
        }
        await tester.pump(const Duration(milliseconds: 120));
        expect(phase(headings).opacity.value, 1);
        expect(
          phase(rows).opacity.value,
          greaterThan(0),
          reason: '$tab first lower row starts at 260ms',
        );
        await tester.pumpAndSettle();
        expect(phase(rows).opacity.value, 1);
        expect(
          tester.state<ScrollableState>(find.byType(Scrollable).first),
          same(scrollState),
        );
        await tester.tap(find.byKey(ValueKey('student-nav-$tab')));
        await tester.pump();
        expect(
          phase(headings).opacity.value,
          0,
          reason: 'Tapping the selected $tab replays its entrance',
        );
        expect(phase(rows).opacity.value, 0);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('urgent tracker banner reveals before the application below it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final applications = FakeApplicationDataSource();
    await _seedApplication(
      applications,
      'user-a',
      scholarshipId: 'sch-dost',
      status: 'draft',
    );
    final scholarships = FakeScholarshipDataSource([
      {
        ...FakeScholarshipDataSource.defaultRows.first,
        'deadline': DateTime.now()
            .add(const Duration(days: 2))
            .toIso8601String(),
      },
    ]);
    await tester.pumpWidget(
      _wrapHomeScreen(applications: applications, scholarships: scholarships),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('student-nav-tracker')));
    await tester.pump();
    final banner = find.ancestor(
      of: find.text('1 action needed'),
      matching: find.byType(StudentTabReveal),
    );
    expect(banner, findsOneWidget);
    expect(tester.widget<StudentTabReveal>(banner).order, 1);
    await tester.pump(const Duration(milliseconds: 160));
    final bannerFade = find
        .descendant(of: banner, matching: find.byType(FadeTransition))
        .first;
    expect(
      tester.widget<FadeTransition>(bannerFade).opacity.value,
      greaterThan(0),
    );
    final card = find.byWidgetPredicate(
      (w) => w is StudentTabReveal && w.order == 2 && !w.structural,
    );
    expect(card, findsOneWidget);
    final cardFade = find
        .descendant(of: card, matching: find.byType(FadeTransition))
        .first;
    expect(tester.widget<FadeTransition>(cardFade).opacity.value, 0);
    await tester.pumpAndSettle();
    expect(
      find.text('Review your draft and attached documents.'),
      findsOneWidget,
    );
    expect(find.text('UP Diliman Academic Transcript'), findsNothing);
    expect(find.text('Personal Statement (750 words)'), findsNothing);
  });

  testWidgets('cached empty tracker waits for the tab reveal', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrapHomeScreen());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('student-nav-tracker')));
    await tester.pump();
    final empty = find.text('No applications yet');
    expect(empty, findsOneWidget);
    final reveal = find.ancestor(
      of: empty,
      matching: find.byType(StudentTabReveal),
    );
    expect(reveal, findsOneWidget);
    final fade = find
        .descendant(of: reveal, matching: find.byType(FadeTransition))
        .first;
    expect(tester.widget<FadeTransition>(fade).opacity.value, 0);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<FadeTransition>(fade).opacity.value, 0);
    await tester.pumpAndSettle();
    expect(tester.widget<FadeTransition>(fade).opacity.value, 1);
  });

  group('Applications tab navigation', () {
    testWidgets('Applications is a first-class Home tab', (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_wrapHomeScreen());
      await tester.pump(const Duration(milliseconds: 500));

      // All four destinations are present — scoped to the student navigation component,
      // matching the Stitch V2 navigation architecture.
      expect(
        find.descendant(
          of: find.byType(StudentBottomNav),
          matching: find.text('Home'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(StudentBottomNav),
          matching: find.text('Discover'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(StudentBottomNav),
          matching: find.text('Tracker'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(StudentBottomNav),
          matching: find.text('Profile'),
        ),
        findsOneWidget,
      );

      // Switching to the Tracker tab surfaces the tracking surface.
      await tester.tap(find.text('Tracker'));
      await tester.pumpAndSettle();

      expect(find.text('My applications'), findsOneWidget);
      expect(find.text('No applications yet'), findsOneWidget);

      // Dashboard still works after switching back — IndexedStack preserved.
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Maria'), findsOneWidget);
    });

    testWidgets('Applications tab shows the filtered tracking surface', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final applications = FakeApplicationDataSource();
      await _seedApplication(
        applications,
        'user-a',
        scholarshipId: 'sch-dost',
        status: 'submitted',
      );
      await _seedApplication(
        applications,
        'user-a',
        scholarshipId: 'sch-ched',
        status: 'approved',
      );

      await tester.pumpWidget(_wrapHomeScreen(applications: applications));
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.text('Tracker'));
      await tester.pumpAndSettle();

      expect(find.text('DOST-SEI Undergraduate Scholarship'), findsOneWidget);
      expect(find.text('CHED Merit Scholarship (MSRS)'), findsOneWidget);
      expect(find.text('All (2)'), findsOneWidget);
    });
  });

  group('Filter bar and counts', () {
    testWidgets('filter bar renders every status with live counts', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final applications = FakeApplicationDataSource();
      await _seedApplication(
        applications,
        'user-a',
        scholarshipId: 'sch-dost',
        status: 'submitted',
      );
      await _seedApplication(
        applications,
        'user-a',
        scholarshipId: 'sch-ched',
        status: 'approved',
      );
      await _seedApplication(
        applications,
        'user-a',
        scholarshipId: 'sch-dost',
        status: 'draft',
      );

      await tester.pumpWidget(_wrap(applications: applications));
      await tester.pumpAndSettle();

      expect(find.text('All (3)'), findsOneWidget);
      expect(find.text('Draft (1)'), findsOneWidget);
      expect(find.text('Submitted (1)'), findsOneWidget);
      expect(find.text('Under review (0)'), findsOneWidget);
      expect(find.text('Approved (1)'), findsOneWidget);
      expect(find.text('Rejected (0)'), findsOneWidget);
      final title = tester.widget<Text>(
        find.text('DOST-SEI Undergraduate Scholarship').first,
      );
      expect(title.style?.fontWeight, FontWeight.w700);
      expect(title.style?.fontSize, 15);
      expect(title.style?.letterSpacing, -.2);
    });

    testWidgets('tapping a status chip narrows the list reactively', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final applications = FakeApplicationDataSource();
      await _seedApplication(
        applications,
        'user-a',
        scholarshipId: 'sch-dost',
        status: 'submitted',
      );
      await _seedApplication(
        applications,
        'user-a',
        scholarshipId: 'sch-ched',
        status: 'approved',
      );

      await tester.pumpWidget(_wrap(applications: applications));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Approved (1)'));
      await tester.tap(find.text('Approved (1)'));
      await tester.pumpAndSettle();

      expect(find.text('CHED Merit Scholarship (MSRS)'), findsOneWidget);
      expect(find.text('DOST-SEI Undergraduate Scholarship'), findsNothing);

      // Back to All restores the full list.
      await tester.ensureVisible(find.text('All (2)'));
      await tester.tap(find.text('All (2)'));
      await tester.pumpAndSettle();

      expect(find.text('DOST-SEI Undergraduate Scholarship'), findsOneWidget);
      expect(find.text('CHED Merit Scholarship (MSRS)'), findsOneWidget);
    });

    testWidgets('an unmatched status shows a filtered empty state', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final applications = FakeApplicationDataSource();
      await _seedApplication(
        applications,
        'user-a',
        scholarshipId: 'sch-dost',
        status: 'approved',
      );

      await tester.pumpWidget(_wrap(applications: applications));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Submitted (0)'));
      await tester.tap(find.text('Submitted (0)'));
      await tester.pumpAndSettle();

      expect(find.text('No submitted applications'), findsOneWidget);
      expect(find.byType(ApplicationStatusChip), findsNothing);

      // "Show all applications" recovers the populated list.
      await tester.tap(find.text('Show all applications'));
      await tester.pumpAndSettle();
      expect(find.text('DOST-SEI Undergraduate Scholarship'), findsOneWidget);
    });
  });

  group('Compact summary', () {
    testWidgets('summary shows total, pending and approved counts', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final applications = FakeApplicationDataSource();
      await _seedApplication(
        applications,
        'user-a',
        scholarshipId: 'sch-dost',
        status: 'submitted',
      );
      await _seedApplication(
        applications,
        'user-a',
        scholarshipId: 'sch-ched',
        status: 'under_review',
      );
      await _seedApplication(
        applications,
        'user-a',
        scholarshipId: 'sch-dost',
        status: 'approved',
      );
      await _seedApplication(
        applications,
        'user-a',
        scholarshipId: 'sch-ched',
        status: 'draft',
      );

      await tester.pumpWidget(_wrap(applications: applications));
      await tester.pumpAndSettle();

      expect(find.text('All (4)'), findsOneWidget);
      expect(find.text('Submitted (1)'), findsOneWidget);
      expect(find.text('Under review (1)'), findsOneWidget);
      expect(find.text('Approved (1)'), findsOneWidget);
    });

    testWidgets('progress step "Submitted" stays on one line on narrow phones', (
      tester,
    ) async {
      for (final width in [390.0, 320.0]) {
        tester.view.physicalSize = Size(width, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final applications = FakeApplicationDataSource();
        await _seedApplication(
          applications,
          'user-a',
          scholarshipId: 'sch-dost',
          status: 'under_review',
        );

        await tester.pumpWidget(_wrap(applications: applications));
        await tester.pumpAndSettle();

        final stepLabel = find.text('Submitted​');
        expect(stepLabel, findsOneWidget, reason: 'width=$width');
        // Single line: one text line tall, never split mid-word.
        final box = tester.renderObject<RenderBox>(stepLabel);
        expect(box.size.height, lessThan(20), reason: 'width=$width');
        expect(tester.takeException(), isNull, reason: 'width=$width');
      }
    });

    testWidgets('no duplicate summary pill row sits above the filter chips', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final applications = FakeApplicationDataSource();
      await _seedApplication(
        applications,
        'user-a',
        scholarshipId: 'sch-dost',
        status: 'submitted',
      );
      await tester.pumpWidget(_wrap(applications: applications));
      await tester.pumpAndSettle();

      expect(find.text('1 Total'), findsNothing);
      expect(find.text('1 Submitted'), findsNothing);
      expect(find.text('All (1)'), findsOneWidget);
    });

    testWidgets('summary stays consistent while a filter is active', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final applications = FakeApplicationDataSource();
      await _seedApplication(
        applications,
        'user-a',
        scholarshipId: 'sch-dost',
        status: 'submitted',
      );
      await _seedApplication(
        applications,
        'user-a',
        scholarshipId: 'sch-ched',
        status: 'approved',
      );

      await tester.pumpWidget(_wrap(applications: applications));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Approved (1)'));
      await tester.tap(find.text('Approved (1)'));
      await tester.pumpAndSettle();

      // Summary reflects the full list, not just the filtered slice.
      expect(find.text('All (2)'), findsOneWidget);
      expect(find.text('Submitted (1)'), findsOneWidget);
      expect(find.text('Approved (1)'), findsOneWidget);
    });
  });

  group('Deadline labels', () {
    testWidgets('reuses the shared deadlineLabel formatting', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final applications = FakeApplicationDataSource();
      await _seedApplication(
        applications,
        'user-a',
        scholarshipId: 'sch-dost',
        status: 'submitted',
      );

      await tester.pumpWidget(_wrap(applications: applications));
      await tester.pumpAndSettle();

      // The card derives its deadline chip from the shared deadlineLabel
      // helper, matching the active deadline of sch-dost in FakeScholarshipDataSource.
      final dostRow = FakeScholarshipDataSource.defaultRows.firstWhere(
        (r) => r['id'] == 'sch-dost',
      );
      final deadline = DateTime.parse(dostRow['deadline'] as String);
      final expected = deadlineLabel(deadline);
      expect(find.text(expected), findsOneWidget);
    });
  });

  group('Responsive rendering', () {
    testWidgets('populated tracker fits a narrow phone with larger text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final applications = FakeApplicationDataSource();
      await _seedApplication(
        applications,
        'user-a',
        scholarshipId: 'sch-dost',
        status: 'submitted',
      );
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
          child: _wrap(applications: applications),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('All (1)'), findsOneWidget);
      await tester.ensureVisible(find.text('Draft (0)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Draft (0)'));
      await tester.pumpAndSettle();
      expect(find.text('No draft applications'), findsOneWidget);
    });

    testWidgets('empty tracker fits a narrow phone with larger text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
          child: _wrap(applications: FakeApplicationDataSource()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No applications yet'), findsOneWidget);
    });

    testWidgets('filter bar and summary render cleanly on a 360px screen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final applications = FakeApplicationDataSource();
      await _seedApplication(
        applications,
        'user-a',
        scholarshipId: 'sch-dost',
        status: 'submitted',
      );
      await _seedApplication(
        applications,
        'user-a',
        scholarshipId: 'sch-ched',
        status: 'approved',
      );

      await tester.pumpWidget(_wrap(applications: applications));
      await tester.pumpAndSettle();

      expect(find.text('All (2)'), findsOneWidget);
      expect(find.text('Submitted (1)'), findsOneWidget);
      expect(find.text('Approved (1)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'draft card renders honest presentation at 360x800 with 1.5x text scaling',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final applications = FakeApplicationDataSource();
        await _seedApplication(
          applications,
          'user-a',
          scholarshipId: 'sch-dost',
          status: 'draft',
        );

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 800),
              textScaler: TextScaler.linear(1.5),
            ),
            child: _wrap(applications: applications),
          ),
        );
        await tester.pumpAndSettle();

        await tester.drag(find.byType(CustomScrollView), const Offset(0, -250));
        await tester.pumpAndSettle();

        expect(
          find.text('Review your draft and attached documents.'),
          findsOneWidget,
        );
        expect(find.text('UP Diliman Academic Transcript'), findsNothing);
        expect(find.text('Personal Statement (750 words)'), findsNothing);
        expect(find.text('Faculty Recommendation (1 of 2)'), findsNothing);
        expect(find.text('Continue'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'draft card renders honest presentation at 440x956 iPhone 16 Pro Max viewport',
      (tester) async {
        tester.view.physicalSize = const Size(440, 956);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final applications = FakeApplicationDataSource();
        await _seedApplication(
          applications,
          'user-a',
          scholarshipId: 'sch-dost',
          status: 'draft',
        );

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(440, 956),
              textScaler: TextScaler.linear(1.0),
            ),
            child: _wrap(applications: applications),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Review your draft and attached documents.'),
          findsOneWidget,
        );
        expect(find.text('UP Diliman Academic Transcript'), findsNothing);
        expect(find.text('Personal Statement (750 words)'), findsNothing);
        expect(find.text('Faculty Recommendation (1 of 2)'), findsNothing);
        expect(find.text('Continue'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'draft card renders at 1280x800 desktop and handles missing deadline gracefully',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final applications = FakeApplicationDataSource();
        // Use an unknown scholarship id to exercise the 'Deadline unavailable' fallback branch
        await _seedApplication(
          applications,
          'user-a',
          scholarshipId: 'sch-unknown-deadline',
          status: 'draft',
        );

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(1280, 800),
              textScaler: TextScaler.linear(1.2),
            ),
            child: _wrap(applications: applications),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Review your draft and attached documents.'),
          findsOneWidget,
        );
        expect(find.text('Deadline unavailable'), findsOneWidget);
        expect(find.text('UP Diliman Academic Transcript'), findsNothing);
        expect(find.text('Personal Statement (750 words)'), findsNothing);
        expect(find.text('Continue'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('User isolation', () {
    testWidgets('a user only ever sees their own applications and counts', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final applications = FakeApplicationDataSource();
      await _seedApplication(
        applications,
        'user-a',
        scholarshipId: 'sch-dost',
        status: 'submitted',
      );
      await _seedApplication(
        applications,
        'user-b',
        scholarshipId: 'sch-ched',
        status: 'approved',
      );

      await tester.pumpWidget(
        _wrap(applications: applications, userId: 'user-a'),
      );
      await tester.pumpAndSettle();

      expect(find.text('DOST-SEI Undergraduate Scholarship'), findsOneWidget);
      expect(find.text('CHED Merit Scholarship (MSRS)'), findsNothing);
      expect(find.text('All (1)'), findsOneWidget);
      expect(find.text('Approved (0)'), findsOneWidget);
    });

    testWidgets('a filter choice does not leak across user sessions', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final h = _Harness();
      addTearDown(h.container.dispose);
      await _seedApplication(
        h.applications,
        'user-a',
        scholarshipId: 'sch-dost',
        status: 'submitted',
      );
      await _seedApplication(
        h.applications,
        'user-b',
        scholarshipId: 'sch-ched',
        status: 'approved',
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: const MaterialApp(home: ApplicationsScreen(embedded: true)),
        ),
      );

      // User A narrows to Submitted.
      h.signInAs('user-a');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Submitted (1)'));
      await tester.pumpAndSettle();
      expect(find.text('DOST-SEI Undergraduate Scholarship'), findsOneWidget);

      // Logout clears the surface and resets the filter.
      h.signOut();
      await tester.pumpAndSettle();
      expect(find.text('No applications yet'), findsOneWidget);

      // User B starts from All — sees only B's approved application and never
      // inherits A's Submitted filter.
      h.signInAs('user-b');
      await tester.pumpAndSettle();
      expect(find.text('CHED Merit Scholarship (MSRS)'), findsOneWidget);
      expect(find.text('DOST-SEI Undergraduate Scholarship'), findsNothing);
      expect(find.text('All (1)'), findsOneWidget);
    });
  });
}

class _DelayedScholarships extends FakeScholarshipDataSource {
  _DelayedScholarships(this.gate);
  final Completer<List<Map<String, dynamic>>> gate;
  @override
  Future<List<Map<String, dynamic>>> fetchScholarships() => gate.future;
}
