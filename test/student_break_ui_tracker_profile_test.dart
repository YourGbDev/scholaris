// Break-UI stress test for the STUDENT Tracker (applications), Profile tab,
// Scholarship detail and Application detail screens.
//
// Feeds worst-case data (very long titles, unbreakable words, huge amounts,
// every status, missing optional fields, non-Latin text, emoji, 0/1/55
// applications) at 320 and 390 px wide, text scale 1.0 and 2.0, and fails on
// any FlutterError / RenderFlex overflow raised while building, laying out or
// scrolling through the screen.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:scholaris/features/account/providers/account_provider.dart';
import 'package:scholaris/features/account/repositories/account_repository.dart';
import 'package:scholaris/features/applications/models/application_document.dart';
import 'package:scholaris/features/applications/presentation/application_detail_screen.dart';
import 'package:scholaris/features/applications/presentation/applications_screen.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/applications/repositories/application_document_repository.dart';
import 'package:scholaris/features/applications/repositories/application_repository.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/bookmarks/providers/bookmarks_provider.dart';
import 'package:scholaris/features/bookmarks/repositories/bookmark_repository.dart';
import 'package:scholaris/features/profile/models/student_profile.dart';
import 'package:scholaris/features/profile/presentation/profile_tab_screen.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/features/scholarships/presentation/scholarship_detail_screen.dart';
import 'package:scholaris/features/scholarships/providers/scholarship_capacity_provider.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/features/scholarships/repositories/scholarship_repository.dart';
import 'package:scholaris/features/schools/providers/school_provider.dart';
import 'package:scholaris/shared/theme/app_theme.dart';

import 'helpers/fake_account_data_source.dart';
import 'helpers/fake_application_data_source.dart';
import 'helpers/fake_bookmark_data_source.dart';
import 'helpers/fake_scholarship_data_source.dart';
import 'helpers/load_app_fonts.dart';
import 'support/student_worst_case_tracker_profile.dart';

class _TestAuthNotifier extends AuthSessionNotifier {
  @override
  AuthSession? build() =>
      AuthSession(userId: 'user-a', email: kLongEmail, emailConfirmed: true);
}

class _FakeDocRepo implements ApplicationDocumentRepository {
  _FakeDocRepo(this.docs);
  final List<ApplicationDocument> docs;

  @override
  Future<List<ApplicationDocument>> fetchForApplication(
    String applicationId,
  ) async => docs;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Env {
  _Env({
    required this.applications,
    required this.profile,
    this.docs = const [],
    this.signedIn = true,
  });
  final FakeApplicationDataSource applications;
  final StudentProfile? profile;
  final List<ApplicationDocument> docs;
  final bool signedIn;

  List<Override> overrides() {
    final uid = signedIn ? 'user-a' : null;
    final rows = worstCaseScholarshipRows();
    return [
      authSessionProvider.overrideWith(_TestAuthNotifier.new),
      currentUserIdProvider.overrideWithValue(uid),
      currentProfileProvider.overrideWith((ref) async => profile),
      schoolsProvider.overrideWith((ref) async => []),
      for (final r in rows) ...[
        scholarshipCapacityProvider(
          r['id'] as String,
        ).overrideWith((ref) async => null),
        scholarshipEligibleSchoolsProvider(
          r['id'] as String,
        ).overrideWith((ref) async => []),
      ],
      applicationRepositoryProvider.overrideWith(
        (ref) => ApplicationRepository(
          dataSource: applications,
          currentUserId: () => uid,
        ),
      ),
      scholarshipRepositoryProvider.overrideWith(
        (ref) => ScholarshipRepository(
          dataSource: FakeScholarshipDataSource(rows),
        ),
      ),
      bookmarkRepositoryProvider.overrideWith(
        (ref) => BookmarkRepository(
          dataSource: FakeBookmarkDataSource(),
          currentUserId: () => uid,
        ),
      ),
      applicationDocumentRepositoryProvider.overrideWithValue(
        _FakeDocRepo(docs),
      ),
      accountRepositoryProvider.overrideWithValue(
        AccountRepository(
          dataSource: FakeAccountDataSource(),
          currentUserId: () => 'user-a',
          currentUserEmail: () => kLongEmail,
        ),
      ),
    ];
  }
}

StudentProfile _okProfile() => const StudentProfile(
  id: 'user-a',
  fullName: 'Maria Santos',
  region: 'NCR',
  gpa: 3.2,
  yearLevel: 2,
  course: 'BS Computer Science',
  monthlyFamilyIncome: 15000,
  setupComplete: true,
);

Future<void> _pump(
  WidgetTester tester, {
  required double width,
  required double scale,
  required bool dark,
  required _Env env,
  required Widget screen,
}) async {
  final prevOnError = FlutterError.onError;
  FlutterError.onError = (d) {
    _lastDetails = d;
    prevOnError?.call(d);
  };
  addTearDown(() => FlutterError.onError = prevOnError);
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    ProviderScope(
      overrides: env.overrides(),
      child: MaterialApp(
        theme: scholarisTheme(),
        darkTheme: scholarisDarkTheme(),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        home: screen,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Fails with the full FlutterError diagnostics (widget creation chain) rather
/// than just its summary line.
FlutterErrorDetails? _lastDetails;

void _check(WidgetTester tester, String reason) {
  final dynamic err = tester.takeException();
  if (err == null) return;
  final detail = _lastDetails?.toString() ?? err.toString();
  fail('$reason\n$detail');
}

/// Scrolls the main vertical scrollable to its end, failing on any exception.
Future<void> _scrollThrough(WidgetTester tester, String reason) async {
  _check(tester, '$reason (initial build)');
  final scrollables = find.byType(Scrollable);
  if (scrollables.evaluate().isEmpty) return;
  // Pick the largest vertical scrollable (the page body).
  Finder? target;
  var best = 0.0;
  for (var i = 0; i < scrollables.evaluate().length; i++) {
    final f = scrollables.at(i);
    final w = tester.widget<Scrollable>(f);
    if (w.axis != Axis.vertical) continue;
    final size = tester.getSize(f);
    if (size.height * size.width > best) {
      best = size.height * size.width;
      target = f;
    }
  }
  if (target == null) return;
  double? last;
  for (var i = 0; i < 60; i++) {
    final state = tester.state<ScrollableState>(target);
    final pixels = state.position.pixels;
    if (last != null && pixels == last) break;
    last = pixels;
    await tester.drag(target, const Offset(0, -500));
    await tester.pumpAndSettle();
    _check(tester, '$reason (scroll step $i)');
  }
}

Scholarship _sch(String id) => Scholarship.fromJson(
  worstCaseScholarshipRows().firstWhere((r) => r['id'] == id),
);

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadAppFonts();
  });

  const widths = [320.0, 390.0];
  const scales = [1.0, 2.0];

  void matrix(
    String name,
    Future<void> Function(
      WidgetTester tester,
      double width,
      double scale,
      bool dark,
    )
    body, {
    bool alsoDark = false,
  }) {
    for (final w in widths) {
      for (final s in scales) {
        for (final dark in alsoDark ? [false, true] : [false]) {
          testWidgets('$name @ $w px x$s${dark ? ' dark' : ''}', (t) async {
            await body(t, w, s, dark);
          });
        }
      }
    }
  }

  group('Tracker (applications list)', () {
    for (final count in [0, 1, 55]) {
      matrix('$count applications', (t, w, s, dark) async {
        final ds = FakeApplicationDataSource();
        await seedApplications(ds, 'user-a', count);
        await _pump(
          t,
          width: w,
          scale: s,
          dark: dark,
          env: _Env(applications: ds, profile: _okProfile()),
          screen: const ApplicationsScreen(),
        );
        await _scrollThrough(t, 'tracker $count apps');
      }, alsoDark: count == 55);
    }
  });

  group('Application detail', () {
    for (var i = 0; i < kAllStatuses.length; i++) {
      final status = kAllStatuses[i];
      for (final schId in ['sch-long', 'sch-unbreakable', 'sch-intl', 'sch-min', 'sch-past']) {
        matrix('status $status / $schId', (t, w, s, dark) async {
          final ds = FakeApplicationDataSource();
          await seedApplications(
            ds,
            'user-a',
            1,
            scholarshipIds: [schId],
            statuses: [status],
            notes: '${'Very long note without end ' * 20}${'N' * 80}',
          );
          await _pump(
            t,
            width: w,
            scale: s,
            dark: dark,
            env: _Env(
              applications: ds,
              profile: _okProfile(),
              docs: worstCaseDocuments('app-1', 22),
            ),
            screen: const ApplicationDetailScreen(applicationId: 'app-1'),
          );
          await _scrollThrough(t, 'application detail $status/$schId');
        }, alsoDark: status == 'approved' && schId == 'sch-long');
      }
    }
  });

  group('Scholarship detail', () {
    for (final schId in ['sch-long', 'sch-unbreakable', 'sch-intl', 'sch-min', 'sch-past']) {
      for (final signedIn in [true, false]) {
        matrix('$schId signedIn=$signedIn', (t, w, s, dark) async {
          final ds = FakeApplicationDataSource();
          await _pump(
            t,
            width: w,
            scale: s,
            dark: dark,
            env: _Env(
              applications: ds,
              profile: signedIn ? worstProfiles().first.profile : null,
              signedIn: signedIn,
            ),
            screen: ScholarshipDetailScreen(
              scholarshipId: schId,
              initial: _sch(schId),
            ),
          );
          await _scrollThrough(t, 'scholarship detail $schId');
        }, alsoDark: schId == 'sch-long' && signedIn);
      }
    }
    // Applied states on the scholarship detail.
    for (final status in kAllStatuses) {
      matrix('applied status $status', (t, w, s, dark) async {
        final ds = FakeApplicationDataSource();
        await seedApplications(
          ds,
          'user-a',
          1,
          scholarshipIds: ['sch-long'],
          statuses: [status],
        );
        await _pump(
          t,
          width: w,
          scale: s,
          dark: dark,
          env: _Env(
            applications: ds,
            profile: worstProfiles().first.profile,
            docs: worstCaseDocuments('app-1', 22),
          ),
          screen: ScholarshipDetailScreen(
            scholarshipId: 'sch-long',
            initial: _sch('sch-long'),
          ),
        );
        await _scrollThrough(t, 'scholarship detail applied $status');
      });
    }
  });

  group('Sanity: worst-case content is actually on screen', () {
    testWidgets('profile shows the 60-char name', (t) async {
      await _pump(
        t,
        width: 320,
        scale: 2,
        dark: false,
        env: _Env(
          applications: FakeApplicationDataSource(),
          profile: worstProfiles().first.profile,
        ),
        screen: const ProfileTabScreen(),
      );
      expect(find.textContaining('Maria Cristina Esperanza'), findsWidgets);
    });

    testWidgets('tracker shows the long title and huge amount', (t) async {
      final ds = FakeApplicationDataSource();
      await seedApplications(
        ds,
        'user-a',
        1,
        scholarshipIds: ['sch-long'],
        statuses: ['submitted'],
      );
      await _pump(
        t,
        width: 320,
        scale: 2,
        dark: false,
        env: _Env(applications: ds, profile: _okProfile()),
        screen: const ApplicationsScreen(),
      );
      expect(find.text(kLongTitle), findsOneWidget);
      expect(find.textContaining('9,999,999,999'), findsWidgets);
    });

    testWidgets('application and scholarship detail show the long title', (
      t,
    ) async {
      final ds = FakeApplicationDataSource();
      await seedApplications(
        ds,
        'user-a',
        1,
        scholarshipIds: ['sch-long'],
        statuses: ['approved'],
      );
      await _pump(
        t,
        width: 320,
        scale: 2,
        dark: false,
        env: _Env(applications: ds, profile: _okProfile()),
        screen: const ApplicationDetailScreen(applicationId: 'app-1'),
      );
      expect(find.textContaining('Presidential Excellence'), findsWidgets);
      await _pump(
        t,
        width: 320,
        scale: 2,
        dark: false,
        env: _Env(applications: ds, profile: _okProfile()),
        screen: ScholarshipDetailScreen(
          scholarshipId: 'sch-long',
          initial: _sch('sch-long'),
        ),
      );
      expect(find.textContaining('Presidential Excellence'), findsWidgets);
    });
  });

  group('Profile tab', () {
    for (final wp in worstProfiles()) {
      matrix('profile ${wp.name}', (t, w, s, dark) async {
        await _pump(
          t,
          width: w,
          scale: s,
          dark: dark,
          env: _Env(applications: FakeApplicationDataSource(), profile: wp.profile),
          screen: const ProfileTabScreen(),
        );
        await _scrollThrough(t, 'profile ${wp.name}');
      }, alsoDark: wp.name == 'long-name-60');
    }
  });
}
