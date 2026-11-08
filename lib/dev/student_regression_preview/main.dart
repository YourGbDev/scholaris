// Local-only visual fixture. Run this target explicitly; no Supabase connection.
// ?width=360&height=800&scale=1&tab=0&state=populated
// States: populated, empty, loading, error. Tabs: 0–3.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:scholaris/features/applications/presentation/application_detail_screen.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/applications/repositories/application_repository.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/bookmarks/providers/bookmarks_provider.dart';
import 'package:scholaris/features/bookmarks/repositories/bookmark_repository.dart';
import 'package:scholaris/features/dashboard/presentation/widgets/student_notifications_sheet.dart';
import 'package:scholaris/features/home/presentation/home_screen.dart';
import 'package:scholaris/features/home/presentation/student_chat_screen.dart';
import 'package:scholaris/features/profile/presentation/profile_setup_screen.dart';
import 'package:scholaris/features/profile/models/student_profile.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/profile/repositories/profile_repository.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/features/scholarships/presentation/scholarship_detail_screen.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/features/scholarships/repositories/scholarship_repository.dart';
import 'package:scholaris/features/scholarships/screens/saved_screen.dart';
import 'package:scholaris/main.dart' show ScholarisSmoothScrollBehavior;
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/theme/appearance_provider.dart';

import '../provider_preview/fake_application_data_source.dart';
import '../provider_preview/fake_profile_data_source.dart';
import '../provider_preview/fake_scholarship_data_source.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final params = Uri.base.queryParameters;
  final state = params['state'] ?? 'populated';
  const user = 'local-preview-student';
  final profiles = FakeProfileDataSource();
  await profiles.upsertProfile(
    user,
    StudentProfile(
      id: user,
      fullName: params['gender']?.toLowerCase() == 'female'
          ? 'Maria Santos'
          : 'Gb',
      gender: params['gender'],
      nationality: 'Filipino',
      region: 'NCR',
      school: 'University of the Philippines Diliman',
      course: 'Bachelor of Science in Computer Science',
      yearLevel: 3,
      gpa: 3.5,
      monthlyFamilyIncome: 15000,
      setupComplete: true,
    ).toDbRow(),
  );
  final applications = FakeApplicationDataSource();
  if (state != 'empty') {
    for (final entry in [
      ('sch-dost', 'submitted'),
      ('sch-ched', 'withdrawn'),
    ]) {
      await applications.insertApplication(user, {
        'user_id': user,
        'scholarship_id': entry.$1,
        'status': entry.$2,
        'applied_at': DateTime.now()
            .subtract(const Duration(days: 2))
            .toIso8601String(),
      });
    }
  }
  final rows = state == 'empty'
      ? <Map<String, dynamic>>[]
      : FakeScholarshipDataSource.defaultRows
            .map(
              (row) => {
                ...row,
                'deadline': DateTime.now()
                    .add(const Duration(days: 12))
                    .toIso8601String(),
              },
            )
            .toList();
  // Local screenshot fixture only; production repositories are never touched.
  if (params['sample'] == 'rehearsal' && rows.isNotEmpty) {
    rows[0] = {
      ...rows[0],
      'title': 'Scholaris Final Cycle Rehearsal — 19 Oct 2026',
      'provider': 'Scholaris Demo Organization',
      'deadline': '2026-12-18',
    };
  }
  // Local screenshot fixture only: two scholarships the sample student does not
  // match that close soon, so Home's "Closing soon" section can be reviewed.
  if (params['sample'] == 'closing' && rows.isNotEmpty) {
    for (final (id, title, provider, days) in [
      ('sch-closing-a', 'Bayanihan Nursing Grant', 'Bayanihan Foundation', 5),
      ('sch-closing-b', 'Kalinga Engineering Award', 'Kalinga Association', 9),
    ]) {
      rows.add({
        ...rows[0],
        'id': id,
        'title': title,
        'provider': provider,
        'min_gpa': 3.9,
        'deadline': DateTime.now().add(Duration(days: days)).toIso8601String(),
      });
    }
  }
  final scope = ProviderContainer(
    overrides: [
      currentUserIdProvider.overrideWithValue(user),
      profileRepositoryProvider.overrideWith(
        (ref) =>
            ProfileRepository(dataSource: profiles, currentUserId: () => user),
      ),
      applicationRepositoryProvider.overrideWith(
        (ref) => ApplicationRepository(
          dataSource: applications,
          currentUserId: () => user,
        ),
      ),
      bookmarkRepositoryProvider.overrideWith(
        (ref) => BookmarkRepository(
          dataSource: _PreviewBookmarks(),
          currentUserId: () => user,
        ),
      ),
      scholarshipRepositoryProvider.overrideWith(
        (ref) =>
            ScholarshipRepository(dataSource: FakeScholarshipDataSource(rows)),
      ),
      studentNotificationsProvider.overrideWith((ref) async => []),
      if (params['appearance'] != null)
        darkModeAvailableProvider.overrideWithValue(true),
      if (state == 'loading') ...[
        scholarshipsProvider.overrideWith(
          (ref) => Completer<List<Scholarship>>().future,
        ),
        currentProfileProvider.overrideWith(
          (ref) => Completer<StudentProfile?>().future,
        ),
        applicationsProvider.overrideWith(_LoadingApplications.new),
      ],
      if (state == 'error') ...[
        scholarshipsProvider.overrideWith(
          (ref) => Future.error(StateError('Preview unavailable')),
        ),
        currentProfileProvider.overrideWith(
          (ref) => Future.error(StateError('Preview unavailable')),
        ),
        applicationsProvider.overrideWith(_ErrorApplications.new),
      ],
    ],
  );
  scope
      .read(homeTabIndexProvider.notifier)
      .selectTab(int.tryParse(params['tab'] ?? '') ?? 0);
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
      GoRoute(path: '/chat', builder: (_, _) => const StudentChatScreen()),
      GoRoute(
        path: '/profile-setup/:step',
        builder: (_, state) =>
            ProfileSetupScreen(step: state.pathParameters['step']!),
      ),
      GoRoute(path: '/saved', builder: (_, _) => const SavedScreen()),
      GoRoute(
        path: '/scholarship/:id',
        builder: (_, state) => ScholarshipDetailScreen(
          scholarshipId: state.pathParameters['id']!,
          startApplication: state.uri.queryParameters['apply'] == '1',
        ),
      ),
      GoRoute(
        path: '/application/:id',
        builder: (_, state) =>
            ApplicationDetailScreen(applicationId: state.pathParameters['id']!),
      ),
    ],
  );
  // `?appearance=light|dark|system` previews the dark-mode rollout (and shows
  // the Settings control) without the production build flag.
  final appearance = params['appearance'];
  if (appearance != null) {
    scope
        .read(appearanceModeProvider.notifier)
        .select(
          ThemeMode.values.firstWhere(
            (m) => m.name == appearance,
            orElse: () => ThemeMode.system,
          ),
        );
  }
  runApp(
    UncontrolledProviderScope(
      container: scope,
      child: Consumer(
        builder: (context, ref, _) => MaterialApp.router(
        title: 'Scholaris • local fictional student preview',
        debugShowCheckedModeBanner: false,
        theme: scholarisTheme(),
        darkTheme: scholarisDarkTheme(),
        themeMode: ref.watch(effectiveThemeModeProvider),
        scrollBehavior: const ScholarisSmoothScrollBehavior(),
        routerConfig: router,
        builder: (context, child) {
          final width = double.tryParse(params['width'] ?? '') ?? 360;
          final height = double.tryParse(params['height'] ?? '') ?? 800;
          return ColoredBox(
            color: const Color(0xFFDEE3E0),
            child: Center(
              child: SizedBox(
                width: width,
                height: height,
                child: MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    size: Size(width, height),
                    textScaler: TextScaler.linear(
                      double.tryParse(params['scale'] ?? '') ?? 1,
                    ),
                    disableAnimations: params['motion'] == 'off',
                  ),
                  child: child!,
                ),
              ),
            ),
          );
        },
        ),
      ),
    ),
  );
}

class _LoadingApplications extends ApplicationsNotifier {
  @override
  Future<List<Never>> build() => Completer<List<Never>>().future;
}

class _ErrorApplications extends ApplicationsNotifier {
  @override
  Future<List<Never>> build() =>
      Future.error(StateError('Preview unavailable'));
}

class _PreviewBookmarks implements BookmarkDataSource {
  final _ids = <String>{};
  @override
  Future<List<String>> fetchScholarshipIds(String userId) async =>
      _ids.toList();
  @override
  Future<void> addBookmark(String userId, String scholarshipId) async {
    _ids.add(scholarshipId);
  }

  @override
  Future<void> removeBookmark(String userId, String scholarshipId) async {
    _ids.remove(scholarshipId);
  }
}
