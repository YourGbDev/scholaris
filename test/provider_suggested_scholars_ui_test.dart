// Provider-side showcase display and Suggested Scholars ("Invite to apply")
// UI: drawer showcase section, matched scholar rows, invitation dialog,
// inline errors, and layout safety in light/dark, narrow/desktop, 2x text.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:scholaris/features/applications/models/application.dart';
import 'package:scholaris/features/applications/models/application_document.dart';
import 'package:scholaris/features/applications/providers/application_document_provider.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/applications/repositories/application_repository.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/profile/models/applicant_profile.dart';
import 'package:scholaris/features/profile/models/portfolio.dart';
import 'package:scholaris/features/provider/presentation/widgets/applicant_review_drawer.dart';
import 'package:scholaris/features/provider/providers/provider_sub_role_provider.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/features/suggested_scholars/presentation/showcase_section.dart';
import 'package:scholaris/features/suggested_scholars/presentation/suggested_scholars_sheet.dart';
import 'package:scholaris/features/suggested_scholars/providers/suggested_scholars_providers.dart';
import 'package:scholaris/features/suggested_scholars/repositories/suggested_scholars_repository.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'helpers/fake_application_data_source.dart';

class _FakeScholarsSource implements SuggestedScholarsDataSource {
  _FakeScholarsSource({this.scholars = const [], this.inviteError});

  List<Map<String, dynamic>> scholars;
  String? inviteError;
  final invites = <Map<String, String?>>[];
  final invitationRows = <Map<String, dynamic>>[];

  @override
  Future<List<Map<String, dynamic>>> fetchSuggestedScholars(
    String scholarshipId,
  ) async => [
    for (final s in scholars)
      if (!invitationRows.any((i) => i['student_id'] == s['id'])) s,
  ];

  @override
  Future<Map<String, dynamic>> inviteScholar({
    required String scholarshipId,
    required String studentId,
    String? message,
  }) async {
    if (inviteError != null) throw PostgrestException(message: inviteError!);
    invites.add({'student': studentId, 'message': message});
    final row = {
      'id': 'inv-${invites.length}',
      'scholarship_id': scholarshipId,
      'student_id': studentId,
      'invited_by': 'sponsor',
      'message': message,
      'status': 'pending',
      'created_at': '2026-12-07T00:00:00Z',
    };
    invitationRows.add(row);
    return row;
  }

  @override
  Future<Map<String, dynamic>> respondToInvitation({
    required String invitationId,
    required String status,
  }) => throw UnimplementedError();

  @override
  Future<List<Map<String, dynamic>>> fetchInvitationsForStudent(
    String studentId,
  ) async => const [];

  @override
  Future<List<Map<String, dynamic>>> fetchInvitationsForScholarship(
    String scholarshipId,
  ) async => List.of(invitationRows);
}

Map<String, dynamic> _scholarRow({
  String id = 'stu-1',
  String name = 'Lea Bautista',
  bool showcase = true,
}) => {
  'id': id,
  'full_name': name,
  'school': 'University of the Philippines Diliman',
  'course': 'BS Computer Science',
  'year_level': 3,
  'gpa': 1.5,
  'gpa_scale': 'five_point',
  'region': 'NCR',
  if (showcase) ...{
    'bio': 'Builds open-source tools for barangay health workers.',
    'portfolio_links': [
      {'label': 'GitHub', 'url': 'https://github.com/lea'},
    ],
    'showcase_items': [
      {
        'type': 'project',
        'title': 'Barangay Clinic Queue',
        'subtitle': 'Flutter, Supabase',
        'period': '2025',
      },
    ],
  },
};

final _scholarship = Scholarship(
  id: 'sch-1',
  title: 'Bayanihan STEM Grant',
  minGpa: 0,
  maxMonthlyIncome: 30000,
  requiredYearLevels: const [3, 4],
  deadline: DateTime.now().add(const Duration(days: 30)),
);

Future<_FakeScholarsSource> _openSheet(
  WidgetTester tester, {
  required Size size,
  double textScale = 1,
  bool dark = false,
  _FakeScholarsSource? source,
}) async {
  final data = source ?? _FakeScholarsSource(scholars: [_scholarRow()]);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('sponsor'),
        suggestedScholarsRepositoryProvider.overrideWith(
          (ref) => SuggestedScholarsRepository(
            dataSource: data,
            currentUserId: () => 'sponsor',
          ),
        ),
      ],
      child: MaterialApp(
        theme: scholarisTheme(),
        darkTheme: scholarisDarkTheme(),
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () =>
                    showSuggestedScholarsSheet(context, _scholarship),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
  return data;
}

class _Documents extends ApplicationDocumentsNotifier {
  @override
  Future<List<ApplicationDocument>> build(String arg) async => [];
}

Future<void> _openDrawer(
  WidgetTester tester, {
  required ApplicantProfile profile,
  Size size = const Size(1280, 900),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        providerSubRoleProvider.overrideWithValue(
          const ProviderIdentityInfo(
            role: ProviderSubRole.individualBenefactor,
            name: 'Benefactor',
            initials: 'B',
            roleSubtitle: 'Individual provider',
            topEyebrow: 'PROVIDER',
          ),
        ),
        applicationRepositoryProvider.overrideWith(
          (ref) => ApplicationRepository(
            dataSource: FakeApplicationDataSource(),
            currentUserId: () => 'benefactor',
          ),
        ),
        applicationDocumentsProvider.overrideWith(_Documents.new),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => ApplicantReviewDrawer.show(
                  context,
                  application: const Application(
                    id: 'a',
                    userId: 'student',
                    scholarshipId: 's',
                    status: ApplicationStatus.submitted,
                  ),
                  applicantProfile: profile,
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('review drawer showcase', () {
    testWidgets('shows showcase and fairness note when present', (
      tester,
    ) async {
      await _openDrawer(
        tester,
        profile: const ApplicantProfile(
          id: 'student',
          fullName: 'Lea Bautista',
          bio: 'Builds open-source tools.',
          portfolioLinks: [
            PortfolioLink(label: 'GitHub', url: 'https://github.com/lea'),
          ],
          showcaseItems: [
            ShowcaseItem(
              type: ShowcaseItemType.achievement,
              title: 'Dean’s Lister',
              period: '2025',
            ),
          ],
        ),
      );
      expect(find.text('Academic showcase (optional)'), findsOneWidget);
      expect(find.text('Builds open-source tools.'), findsOneWidget);
      expect(find.text('GitHub'), findsOneWidget);
      expect(find.text('Dean’s Lister'), findsOneWidget);
      expect(find.text('Achievement · 2025'), findsOneWidget);
      expect(find.text(kShowcaseFairnessNote), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows nothing extra when there is no showcase', (
      tester,
    ) async {
      await _openDrawer(
        tester,
        profile: const ApplicantProfile(
          id: 'student',
          fullName: 'Lea Bautista',
        ),
      );
      expect(find.text('Academic showcase (optional)'), findsNothing);
      expect(find.text(kShowcaseFairnessNote), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('safe links', () {
    test('only https links are launchable', () async {
      expect(await openShowcaseLink('http://example.com'), isFalse);
      expect(await openShowcaseLink('javascript:alert(1)'), isFalse);
      expect(await openShowcaseLink('not a url'), isFalse);
    });
  });

  group('suggested scholars sheet', () {
    testWidgets('renders matched scholar, criteria and confirm note', (
      tester,
    ) async {
      await _openSheet(tester, size: const Size(1280, 900));
      expect(find.text('Suggested scholars'), findsOneWidget);
      expect(find.text('Lea Bautista'), findsOneWidget);
      expect(find.textContaining('BS Computer Science'), findsOneWidget);
      expect(find.text('Meets Year level'), findsOneWidget);
      expect(find.textContaining('household income'), findsOneWidget);
      expect(
        find.text('Builds open-source tools for barangay health workers.'),
        findsOneWidget,
      );
      expect(find.text('GitHub'), findsOneWidget);
      expect(find.text('Barangay Clinic Queue'), findsOneWidget);
      expect(find.text('Invite to apply'), findsOneWidget);
      expect(find.text(kShowcaseFairnessNote), findsOneWidget);
    });

    testWidgets('shows the empty state', (tester) async {
      await _openSheet(
        tester,
        size: const Size(1280, 900),
        source: _FakeScholarsSource(),
      );
      expect(
        find.text('No opted-in scholars match this program yet'),
        findsOneWidget,
      );
      expect(find.text('Invite to apply'), findsNothing);
    });

    testWidgets('sends an invitation with a message and refreshes', (
      tester,
    ) async {
      final data = await _openSheet(tester, size: const Size(1280, 900));
      await tester.tap(find.text('Invite to apply'));
      await tester.pumpAndSettle();
      expect(find.text('Send invitation'), findsOneWidget);
      await tester.enterText(
        find.byType(TextField),
        '  Please consider applying.  ',
      );
      await tester.tap(find.text('Send invitation'));
      await tester.pumpAndSettle();

      expect(data.invites, [
        {'student': 'stu-1', 'message': 'Please consider applying.'},
      ]);
      expect(find.text('Send invitation'), findsNothing);
      // Invited scholars leave the suggestions after the refresh.
      expect(find.text('Lea Bautista'), findsNothing);
      expect(
        find.text('No opted-in scholars match this program yet'),
        findsOneWidget,
      );
    });

    testWidgets('keeps the dialog open and shows a refusal inline', (
      tester,
    ) async {
      final data = await _openSheet(
        tester,
        size: const Size(1280, 900),
        source: _FakeScholarsSource(
          scholars: [_scholarRow()],
          inviteError: 'This student has already been invited.',
        ),
      );
      await tester.tap(find.text('Invite to apply'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send invitation'));
      await tester.pumpAndSettle();

      expect(
        find.text('This student has already been invited.'),
        findsOneWidget,
      );
      expect(find.text('Send invitation'), findsOneWidget);
      expect(data.invites, isEmpty);
    });

    testWidgets('shows invited status instead of the button', (tester) async {
      final source = _FakeScholarsSource(scholars: [_scholarRow()]);
      // Invitation exists but the server still lists the scholar.
      source.invitationRows.add({
        'id': 'inv-0',
        'scholarship_id': 'sch-1',
        'student_id': 'stu-1',
        'invited_by': 'sponsor',
        'status': 'pending',
        'created_at': '2026-12-06T00:00:00Z',
      });
      source.scholars = [_scholarRow()];
      final list = _FakeScholarsListsAnyway(source);
      await _openSheet(tester, size: const Size(1280, 900), source: list);
      expect(find.text('Invited'), findsOneWidget);
      expect(find.text('Invite to apply'), findsNothing);
    });
  });

  for (final dark in [false, true]) {
    for (final width in [360.0, 1280.0]) {
      testWidgets(
        'sheet has no overflow (${dark ? 'dark' : 'light'}, ${width.toInt()}px, 2x text)',
        (tester) async {
          await _openSheet(
            tester,
            size: Size(width, 900),
            textScale: 2,
            dark: dark,
            source: _FakeScholarsSource(
              scholars: [
                _scholarRow(
                  name: 'Maria Cristina Dela Cruz-Santos de los Reyes',
                ),
                _scholarRow(id: 'stu-2', name: 'Jo', showcase: false),
              ],
            ),
          );
          expect(tester.takeException(), isNull);
          await tester.ensureVisible(find.text('Invite to apply').first);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Invite to apply').first);
          await tester.pumpAndSettle();
          expect(find.text('Send invitation'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('drawer showcase has no overflow at 360px, 2x text', (
    tester,
  ) async {
    await _openDrawer(
      tester,
      size: const Size(360, 900),
      textScale: 2,
      profile: const ApplicantProfile(
        id: 'student',
        fullName: 'Lea Bautista',
        bio:
            'A very long biography line that must wrap instead of overflowing.',
        portfolioLinks: [
          PortfolioLink(
            label: 'A very long portfolio label for testing',
            url: 'https://example.com/portfolio',
          ),
        ],
        showcaseItems: [
          ShowcaseItem(
            type: ShowcaseItemType.organization,
            title: 'President, Computer Science Society of the University',
            subtitle: 'Leads 120 members across four committees',
            period: '2024–2026',
            url: 'https://example.com/org',
          ),
        ],
      ),
    );
    expect(tester.takeException(), isNull);
  });
}

/// Data source that lists scholars even when an invitation exists.
class _FakeScholarsListsAnyway extends _FakeScholarsSource {
  _FakeScholarsListsAnyway(_FakeScholarsSource base)
    : super(scholars: base.scholars) {
    invitationRows.addAll(base.invitationRows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchSuggestedScholars(
    String scholarshipId,
  ) async => scholars;
}
