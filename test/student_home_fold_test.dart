// User-requested November 9: on a 430x932 iPhone (34pt home-indicator inset)
// with an approved-application banner, the first "Closing soon" scholarship
// card must sit fully above the floating dock, including its View details
// action. Prints the measured geometry so spacing changes can be compared.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:scholaris/features/applications/repositories/application_repository.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/bookmarks/repositories/bookmark_repository.dart';
import 'package:scholaris/features/home/presentation/home_screen.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/bookmarks/providers/bookmarks_provider.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/features/profile/models/student_profile.dart';
import 'package:scholaris/features/profile/repositories/profile_repository.dart';
import 'package:scholaris/features/scholarships/repositories/scholarship_repository.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:scholaris/shared/widgets/scholarship_card.dart';

import 'helpers/fake_application_data_source.dart';
import 'helpers/fake_bookmark_data_source.dart';
import 'helpers/fake_profile_data_source.dart';
import 'helpers/fake_scholarship_data_source.dart';
import 'helpers/load_app_fonts.dart';

List<Map<String, dynamic>> _rows() {
  String inDays(int d) =>
      DateTime.now().add(Duration(days: d)).toIso8601String().split('T').first;
  Map<String, dynamic> row(String id, String title, int days) => {
    'id': id,
    'title': title,
    'provider': 'Philippine Nurses Association',
    'description': 'Supports students in priority programs.',
    'min_gpa': 3.0,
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
    row('s1', 'Nursing Leadership Scholarship', 1),
    row('s2', 'CHED Tulong Dunong', 11),
    row('s3', 'DOST-SEI Merit Scholarship', 40),
  ];
}

Widget _app(ThemeMode mode, {int tab = 0}) {
  final profiles = FakeProfileDataSource();
  profiles.rows['u'] = const StudentProfile(
    id: 'u',
    fullName: 'Juan Dela Cruz',
    nationality: 'Filipino',
    region: 'NCR',
    gpa: 3.5,
    yearLevel: 3,
    course: 'BS Nursing',
    gender: 'male',
    setupComplete: true,
  ).toJson();
  final apps = FakeApplicationDataSource();
  apps.insertApplication('u', {'scholarship_id': 's3', 'status': 'approved'});
  return ProviderScope(
    overrides: [
      currentUserIdProvider.overrideWith((ref) => 'u'),
      profileRepositoryProvider.overrideWith(
        (ref) =>
            ProfileRepository(dataSource: profiles, currentUserId: () => 'u'),
      ),
      scholarshipRepositoryProvider.overrideWith(
        (ref) => ScholarshipRepository(
          dataSource: FakeScholarshipDataSource(_rows()),
        ),
      ),
      bookmarkRepositoryProvider.overrideWith(
        (ref) => BookmarkRepository(
          dataSource: FakeBookmarkDataSource(),
          currentUserId: () => 'u',
        ),
      ),
      applicationRepositoryProvider.overrideWith(
        (ref) =>
            ApplicationRepository(dataSource: apps, currentUserId: () => 'u'),
      ),
    ],
    child: Consumer(
      builder: (context, ref, _) {
        if (tab != 0) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => ref.read(homeTabIndexProvider.notifier).selectTab(tab),
          );
        }
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: scholarisTheme(),
          darkTheme: scholarisDarkTheme(),
          themeMode: mode,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              padding: const EdgeInsets.only(top: 59, bottom: 34),
              viewPadding: const EdgeInsets.only(top: 59, bottom: 34),
            ),
            // Captures only: a mock iPhone status bar so the 59pt top inset
            // reads as it does on a device instead of as empty space.
            child: _dir.isEmpty
                ? child!
                : Stack(
                    children: [
                      child!,
                      const Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        height: 54,
                        child: _MockStatusBar(),
                      ),
                    ],
                  ),
          ),
          home: const HomeScreen(),
        );
      },
    ),
  );
}

/// Pumps the app at iPhone size and, when FOLD_CAPTURE_DIR is set, writes a
/// 3x PNG named [name] for visual review.
Future<void> _render(
  WidgetTester tester,
  ThemeMode mode, {
  int tab = 0,
  String? name,
}) async {
  // Tests disable shadow blur by default; screenshots need real shadows.
  if (_dir.isNotEmpty && name != null) {
    debugDisableShadows = false;
  }
  tester.view.physicalSize = const Size(430, 932);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: key,
      child: _app(mode, tab: tab),
    ),
  );
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  await tester.pump(const Duration(milliseconds: 500));
  if (_dir.isNotEmpty && name != null) {
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('$_dir/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }
  debugDisableShadows = true;
}

const _dir = String.fromEnvironment('FOLD_CAPTURE_DIR');

void main() {
  setUpAll(() async {
    await loadAppFonts();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  setUp(
    () => SharedPreferences.setMockInitialValues({'student_tour_v1_u': true}),
  );

  testWidgets('first closing-soon card is fully visible above the dock', (
    tester,
  ) async {
    await _render(tester, ThemeMode.dark, name: 'home-dark');
    expect(find.text('Application approved'), findsOneWidget);
    final card = tester.getRect(find.byType(ScholarshipCard).first);
    final dock = tester.getRect(
      find.byKey(const ValueKey('student-nav-quick-action')),
    );
    // ignore: avoid_print
    print(
      'first card ${card.top}..${card.bottom}; dock ${dock.top}..${dock.bottom}',
    );
    expect(dock.bottom, closeTo(932 - 20, .5));
    // Test renders use Inter; native SF Pro is wider and wraps the greeting
    // to two lines (~40pt taller on device), so keep that much headroom here.
    expect(card.bottom, lessThanOrEqualTo(dock.top - 40));
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('captures home and discover in ${mode.name}', (tester) async {
      await _render(tester, mode, name: 'home-${mode.name}');
      await tester.pumpWidget(const SizedBox.shrink());
      await _render(tester, mode, tab: 1, name: 'discover-${mode.name}');
      expect(tester.takeException(), isNull);
    });
  }
}

/// Capture-only stand-in for the iPhone status bar and Dynamic Island.
class _MockStatusBar extends StatelessWidget {
  const _MockStatusBar();

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).brightness == Brightness.dark
        ? Colors.white
        : Colors.black;
    return IgnorePointer(
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(44, 14, 32, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '9:41',
                  style: AppTypography.style(
                    AppTextRole.tabBar,
                    fontSize: 17,
                    color: ink,
                  ),
                ),
              ),
              const Spacer(),
              Container(
                width: 124,
                height: 36,
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    Icon(Icons.signal_cellular_alt, size: 18, color: ink),
                    const SizedBox(width: 5),
                    Icon(Icons.wifi, size: 18, color: ink),
                    const SizedBox(width: 5),
                    Icon(Icons.battery_full, size: 20, color: ink),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
