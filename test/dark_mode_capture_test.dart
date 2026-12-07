@Tags(['capture'])
library;

// Light/dark captures of key screens for visual review (desktop rendering,
// Inter; not native SF Pro proof). Writes PNGs only when run with
// --dart-define=DARK_CAPTURE_DIR=<folder>; otherwise it just checks that each
// screen renders in both modes without exceptions.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:scholaris/dev/admin_preview/main.dart' as admin;
import 'package:scholaris/dev/provider_preview/main.dart' as provider;
import 'package:scholaris/features/applications/repositories/application_repository.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/bookmarks/repositories/bookmark_repository.dart';
import 'package:scholaris/features/home/presentation/home_screen.dart';
import 'package:scholaris/features/home/presentation/widgets/student_guide_greeting.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/bookmarks/providers/bookmarks_provider.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/features/profile/models/student_profile.dart';
import 'package:scholaris/features/profile/repositories/profile_repository.dart';
import 'package:scholaris/features/scholarships/repositories/scholarship_repository.dart';
import 'package:scholaris/shared/theme/app_theme.dart';

import 'helpers/fake_application_data_source.dart';
import 'helpers/fake_bookmark_data_source.dart';
import 'helpers/fake_profile_data_source.dart';
import 'helpers/fake_scholarship_data_source.dart';
import 'helpers/load_app_fonts.dart';

const _dir = String.fromEnvironment('DARK_CAPTURE_DIR');

List<Map<String, dynamic>> _rows() {
  String inDays(int d) =>
      DateTime.now().add(Duration(days: d)).toIso8601String().split('T').first;
  Map<String, dynamic> row(String id, String title, int days, {double gpa = 2}) => {
    'id': id,
    'title': title,
    'provider': 'Department of Science and Technology',
    'description': 'Supports students in priority programs.',
    'min_gpa': gpa,
    'required_year_levels': [1, 2, 3, 4, 5],
    'required_courses': <String>[],
    'location_restriction': null,
    'max_monthly_income': null,
    'for_pwd': false,
    'for_indigenous': false,
    'slots': 120,
    'deadline': inDays(days),
    'application_url': 'https://example.org',
    'is_active': true,
  };
  return [
    row('s1', 'DOST-SEI Merit Scholarship', 10),
    row('s2', 'CHED Tulong Dunong', 40),
    row('s3', 'Bayanihan Nursing Grant', 5, gpa: 3.9),
    row('s4', 'Kalinga Engineering Award', 25, gpa: 3.9),
  ];
}

Widget _student(ThemeMode mode, int tab) {
  final profiles = FakeProfileDataSource();
  profiles.rows['u'] = const StudentProfile(
    id: 'u',
    fullName: 'Gilbert Santos',
    nationality: 'Filipino',
    region: 'NCR',
    gpa: 3.5,
    yearLevel: 3,
    course: 'BS IT',
    setupComplete: true,
  ).toJson();
  return ProviderScope(
    overrides: [
      currentUserIdProvider.overrideWith((ref) => 'u'),
      profileRepositoryProvider.overrideWith(
        (ref) => ProfileRepository(dataSource: profiles, currentUserId: () => 'u'),
      ),
      scholarshipRepositoryProvider.overrideWith(
        (ref) => ScholarshipRepository(dataSource: FakeScholarshipDataSource(_rows())),
      ),
      bookmarkRepositoryProvider.overrideWith(
        (ref) => BookmarkRepository(
          dataSource: FakeBookmarkDataSource(),
          currentUserId: () => 'u',
        ),
      ),
      applicationRepositoryProvider.overrideWith(
        (ref) => ApplicationRepository(
          dataSource: FakeApplicationDataSource(),
          currentUserId: () => 'u',
        ),
      ),
    ],
    child: Consumer(
      builder: (context, ref, _) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => ref.read(homeTabIndexProvider.notifier).selectTab(tab),
        );
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: scholarisTheme(),
          darkTheme: scholarisDarkTheme(),
          themeMode: mode,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: const HomeScreen(),
        );
      },
    ),
  );
}

Future<void> _capture(
  WidgetTester tester,
  String name,
  Widget app, {
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(RepaintBoundary(key: key, child: app));
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  if (_dir.isNotEmpty) {
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final f = File('$_dir/$name.png');
      await f.parent.create(recursive: true);
      await f.writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 2));
}

void main() {
  setUpAll(() async {
    await loadAppFonts();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
    await (FontLoader('packages/cupertino_icons/CupertinoIcons')
          ..addFont(
            rootBundle.load('packages/cupertino_icons/assets/CupertinoIcons.ttf'),
          ))
        .load();
  });
  setUp(
    () => SharedPreferences.setMockInitialValues({'student_tour_v1_u': true}),
  );

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    final m = mode.name;
    for (final (tab, label) in [(0, 'home'), (1, 'discover'), (2, 'tracker'), (3, 'profile')]) {
      testWidgets('student $label renders in $m', (tester) async {
        await _capture(tester, 'student-$label-$m', _student(mode, tab));
      });
    }

    // The tour hint sits on the black scrim in both modes, so it must stay
    // white (dark mode once turned it card-dark and unreadable).
    testWidgets('tour greeting hint stays readable in $m', (tester) async {
      final app = MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: scholarisTheme(),
        darkTheme: scholarisDarkTheme(),
        themeMode: mode,
        home: Scaffold(
          body: StudentGuideGreeting(
            title: 'Hi, I\'m Ariel',
            message: 'Let me show you around Scholaris.',
            gender: 'male',
            explicitContinue: false,
            onContinue: () {},
            onSkip: () {},
          ),
        ),
      );
      await tester.pumpWidget(app);
      await tester.pump(const Duration(seconds: 1));
      final hint = tester.widget<Text>(find.text('Tap anywhere to continue'));
      expect(hint.style?.color, Colors.white);
      await _capture(tester, 'student-tour-greeting-$m', app);
    });
  }

  for (final dark in [false, true]) {
    final m = dark ? 'dark' : 'light';
    Widget themed(Widget app) {
      provider.debugPreviewThemeMode = admin.debugPreviewThemeMode =
          dark ? ThemeMode.dark : ThemeMode.light;
      return app;
    }
    testWidgets('org workspace renders in $m', (tester) async {
      await _capture(
        tester,
        'org-home-$m',
        themed(provider.buildApp(individualPreview: false, tab: 0, showDataToggle: false)),
        size: const Size(1280, 860),
      );
    });
    testWidgets('admin workspace renders in $m', (tester) async {
      await _capture(
        tester,
        'admin-home-$m',
        themed(admin.buildAdminPreview()),
        size: const Size(1280, 860),
      );
    });
  }
}
