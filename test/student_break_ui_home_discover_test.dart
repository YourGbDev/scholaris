// Break-UI stress test for the student Home and Discover tabs: worst-case
// scholarship and profile data at narrow widths and enlarged text. Fails on
// any framework exception (RenderFlex overflow included).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/widgets/scholarship_card.dart';

import 'helpers/fake_application_data_source.dart';
import 'helpers/fake_bookmark_data_source.dart';
import 'helpers/fake_profile_data_source.dart';
import 'helpers/fake_scholarship_data_source.dart';
import 'helpers/load_app_fonts.dart';
import 'support/student_worst_case_home_discover.dart';

Widget _app({
  required List<Map<String, dynamic>> rows,
  required String name,
  required ThemeMode mode,
  required int tab,
  bool approved = true,
}) {
  final profiles = FakeProfileDataSource();
  profiles.rows['u'] = StudentProfile(
    id: 'u',
    fullName: name,
    nationality: 'Filipino',
    region: 'NCR',
    gpa: 3.5,
    yearLevel: 3,
    course: 'BS Nursing',
    gender: 'female',
    setupComplete: true,
  ).toJson();
  final apps = FakeApplicationDataSource();
  if (approved && rows.isNotEmpty) {
    apps.insertApplication('u', {
      'scholarship_id': rows.first['id'],
      'status': 'approved',
    });
  }
  return ProviderScope(
    overrides: [
      currentUserIdProvider.overrideWith((ref) => 'u'),
      profileRepositoryProvider.overrideWith(
        (ref) =>
            ProfileRepository(dataSource: profiles, currentUserId: () => 'u'),
      ),
      scholarshipRepositoryProvider.overrideWith(
        (ref) => ScholarshipRepository(
          dataSource: FakeScholarshipDataSource(rows),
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
            child: child!,
          ),
          home: const HomeScreen(),
        );
      },
    ),
  );
}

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

  final datasets = <String, List<Map<String, dynamic>> Function()>{
    'worst': worstRows,
    'one': oneRow,
    'empty': emptyRows,
  };
  final names = <String, String>{
    'long-name': longStudentName,
    'one-letter': 'A',
  };

  for (final d in datasets.entries) {
    for (final n in names.entries) {
      for (final width in [320.0, 390.0]) {
        for (final scale in [1.0, 2.0]) {
          for (final tab in [0, 1]) {
            final dark = d.key == 'worst' && n.key == 'long-name' && scale == 2.0;
            final label =
                '${tab == 0 ? 'home' : 'discover'} ${d.key}/${n.key} '
                '${width.toInt()}px x$scale${dark ? ' dark' : ''}';
            testWidgets(label, (tester) async {
              tester.view.physicalSize = Size(width, 800);
              tester.view.devicePixelRatio = 1;
              tester.platformDispatcher.textScaleFactorTestValue = scale;
              addTearDown(tester.view.reset);
              addTearDown(
                tester.platformDispatcher.clearTextScaleFactorTestValue,
              );
              await tester.pumpWidget(
                _app(
                  rows: d.value(),
                  name: n.value,
                  mode: dark ? ThemeMode.dark : ThemeMode.light,
                  tab: tab,
                ),
              );
              for (var i = 0; i < 30; i++) {
                await tester.pump(const Duration(milliseconds: 100));
              }
              expect(tester.takeException(), isNull, reason: label);
              // Scroll the main list to exercise lazily built lower cards.
              var sawCard = find.byType(ScholarshipCard).evaluate().isNotEmpty;
              final scrollables = find.byType(Scrollable);
              if (scrollables.evaluate().isNotEmpty) {
                for (var i = 0; i < 14; i++) {
                  await tester.drag(scrollables.first, const Offset(0, -500));
                  await tester.pump(const Duration(milliseconds: 200));
                  expect(tester.takeException(), isNull, reason: '$label scroll $i');
                  sawCard |= find.byType(ScholarshipCard).evaluate().isNotEmpty;
                }
              }
              if (d.key != 'empty') {
                expect(sawCard, isTrue, reason: '$label rendered no cards');
              }
            });
          }
        }
      }
    }
  }
}
