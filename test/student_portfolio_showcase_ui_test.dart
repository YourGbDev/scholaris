// Widget tests for the student portfolio showcase, sponsor opt-in, and
// scholarship invitation UI (Wave 1B-1). No live Supabase: repositories run
// on in-memory fakes.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/dashboard/presentation/widgets/student_notifications_sheet.dart';
import 'package:scholaris/features/profile/models/portfolio.dart';
import 'package:scholaris/features/profile/models/student_profile.dart';
import 'package:scholaris/features/profile/presentation/widgets/scholarship_invitations_section.dart';
import 'package:scholaris/features/profile/presentation/widgets/showcase_card.dart';
import 'package:scholaris/features/profile/presentation/widgets/sponsor_opt_in_card.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/profile/repositories/profile_repository.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/features/suggested_scholars/providers/suggested_scholars_providers.dart';
import 'package:scholaris/features/suggested_scholars/repositories/suggested_scholars_repository.dart';
import 'package:scholaris/shared/theme/app_theme.dart';

import 'helpers/fake_profile_data_source.dart';

class _FakeInvitations implements SuggestedScholarsDataSource {
  _FakeInvitations(this.rows);
  final List<Map<String, dynamic>> rows;
  final List<String> responses = [];

  @override
  Future<List<Map<String, dynamic>>> fetchInvitationsForStudent(String studentId) async =>
      [for (final r in rows) Map<String, dynamic>.of(r)];

  @override
  Future<Map<String, dynamic>> respondToInvitation({
    required String invitationId,
    required String status,
  }) async {
    responses.add('$invitationId:$status');
    final row = rows.firstWhere((r) => r['id'] == invitationId);
    row['status'] = status;
    return Map<String, dynamic>.of(row);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchSuggestedScholars(String scholarshipId) async => [];

  @override
  Future<Map<String, dynamic>> inviteScholar({
    required String scholarshipId,
    required String studentId,
    String? message,
  }) async => throw UnimplementedError();

  @override
  Future<List<Map<String, dynamic>>> fetchInvitationsForScholarship(String scholarshipId) async => [];
}

Map<String, dynamic> _invitation({String id = 'inv-1', String? message = 'We think you would be a great fit.'}) => {
  'id': id,
  'scholarship_id': 'sch-1',
  'student_id': 'user-a',
  'invited_by': 'sponsor-1',
  'message': message,
  'status': 'pending',
  'created_at': '2026-12-01T00:00:00Z',
  'responded_at': null,
};

StudentProfile _profile({
  DateTime? birthDate,
  String? bio,
  List<PortfolioLink> links = const [],
  List<ShowcaseItem> items = const [],
  bool discoverable = false,
}) => StudentProfile(
  id: 'user-a',
  fullName: 'Maria Santos',
  nationality: 'Filipino',
  region: 'NCR',
  gpa: 3.2,
  yearLevel: 2,
  course: 'BS Computer Science',
  monthlyFamilyIncome: 15000,
  setupComplete: true,
  birthDate: birthDate,
  bio: bio,
  portfolioLinks: links,
  showcaseItems: items,
  discoverableBySponsors: discoverable,
);

final _adult = DateTime(2000, 1, 1);
final _minor = DateTime.now().subtract(const Duration(days: 365 * 15));

void main() {
  late FakeProfileDataSource profileSource;
  late _FakeInvitations invitationSource;

  setUp(() {
    profileSource = FakeProfileDataSource();
    invitationSource = _FakeInvitations([_invitation()]);
  });

  Widget harness(
    Widget child, {
    ThemeMode mode = ThemeMode.light,
    Size size = const Size(390, 844),
    double textScale = 1,
    void Function(WidgetTester)? onSetup,
  }) {
    return ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('user-a'),
        profileRepositoryProvider.overrideWithValue(
          ProfileRepository(dataSource: profileSource, currentUserId: () => 'user-a'),
        ),
        currentProfileProvider.overrideWith((ref) async => null),
        suggestedScholarsRepositoryProvider.overrideWithValue(
          SuggestedScholarsRepository(
            dataSource: invitationSource,
            currentUserId: () => 'user-a',
          ),
        ),
        scholarshipsProvider.overrideWith((ref) async => <Scholarship>[]),
      ],
      child: MaterialApp(
        theme: scholarisTheme(),
        darkTheme: scholarisDarkTheme(),
        themeMode: mode,
        builder: (context, c) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: c!,
        ),
        home: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(20), child: child)),
      ),
    );
  }

  void setSize(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  group('Showcase card', () {
    testWidgets('empty state is clearly optional and offers an add action', (tester) async {
      setSize(tester, const Size(390, 844));
      await tester.pumpWidget(harness(ShowcaseCard(profile: _profile())));
      expect(find.text('Academic showcase'), findsOneWidget);
      expect(find.text('Optional'), findsOneWidget);
      expect(find.textContaining('does not affect your matches'), findsOneWidget);
      expect(find.text('Add showcase'), findsOneWidget);
    });

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('renders bio, links and entries in $mode', (tester) async {
        setSize(tester, const Size(390, 844));
        await tester.pumpWidget(
          harness(
            ShowcaseCard(
              profile: _profile(
                bio: 'Aspiring civil engineer.',
                links: const [PortfolioLink(label: 'GitHub', url: 'https://github.com/maria')],
                items: const [
                  ShowcaseItem(
                    type: ShowcaseItemType.project,
                    title: 'Flood sensor',
                    subtitle: 'Arduino',
                    period: '2025',
                  ),
                ],
              ),
            ),
            mode: mode,
          ),
        );
        expect(find.text('Aspiring civil engineer.'), findsOneWidget);
        expect(find.text('GitHub'), findsOneWidget);
        expect(find.text('Flood sensor'), findsOneWidget);
        expect(find.text('Project · 2025'), findsOneWidget);
        expect(find.text('Edit showcase'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('editor shows live validation and blocks an insecure link', (tester) async {
      setSize(tester, const Size(390, 844));
      await tester.pumpWidget(harness(ShowcaseCard(profile: _profile())));
      await tester.tap(find.text('Add showcase'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, 'Short aspiration or bio'), 'x' * 281);
      await tester.pump();
      expect(find.text('Keep your bio to 280 characters.'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, 'Short aspiration or bio'), 'Short bio');
      await tester.tap(find.text('Add link'));
      await tester.pump();
      await tester.enterText(find.widgetWithText(TextField, 'Label (GitHub, Portfolio…)'), 'Site');
      await tester.enterText(find.widgetWithText(TextField, 'https:// link'), 'http://example.com');
      await tester.pump();
      expect(find.text('Use a secure link that starts with https://'), findsOneWidget);

      await tester.ensureVisible(find.text('Save showcase'));
      await tester.tap(find.text('Save showcase'));
      await tester.pumpAndSettle();
      expect(profileSource.rows, isEmpty, reason: 'invalid showcase must not be saved');
    });

    testWidgets('editor saves a valid showcase through the repository', (tester) async {
      setSize(tester, const Size(390, 844));
      await tester.pumpWidget(harness(ShowcaseCard(profile: _profile())));
      await tester.tap(find.text('Add showcase'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Short aspiration or bio'), 'Future engineer');
      await tester.tap(find.text('Add link'));
      await tester.pump();
      await tester.enterText(find.widgetWithText(TextField, 'Label (GitHub, Portfolio…)'), 'GitHub');
      await tester.enterText(find.widgetWithText(TextField, 'https:// link'), 'https://github.com/maria');
      await tester.pump();
      await tester.ensureVisible(find.text('Save showcase'));
      await tester.tap(find.text('Save showcase'));
      await tester.pumpAndSettle();

      final row = profileSource.rows['user-a']!;
      expect(row['bio'], 'Future engineer');
      expect(row['portfolio_links'], [
        {'label': 'GitHub', 'url': 'https://github.com/maria'},
      ]);
      expect(find.text('Save showcase'), findsNothing, reason: 'sheet closes after save');
    });
  });

  group('Sponsor opt-in', () {
    testWidgets('under-18 student sees a disabled switch and a plain note', (tester) async {
      setSize(tester, const Size(390, 844));
      await tester.pumpWidget(harness(SponsorOptInCard(profile: _profile(birthDate: _minor))));
      expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
      expect(find.textContaining('18 and older'), findsOneWidget);
    });

    testWidgets('missing birth date fails closed', (tester) async {
      setSize(tester, const Size(390, 844));
      await tester.pumpWidget(harness(SponsorOptInCard(profile: _profile())));
      expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
      expect(find.textContaining('birth date saved'), findsOneWidget);
    });

    testWidgets('adult can opt in and the choice is saved', (tester) async {
      setSize(tester, const Size(390, 844));
      await tester.pumpWidget(harness(SponsorOptInCard(profile: _profile(birthDate: _adult))));
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(profileSource.rows['user-a']!['discoverable_by_sponsors'], isTrue);
    });
  });

  group('Scholarship invitations', () {
    testWidgets('shows sponsor message; accept marks accepted and opens scholarship', (tester) async {
      setSize(tester, const Size(390, 844));
      String? opened;
      await tester.pumpWidget(
        harness(ScholarshipInvitationsSection(onOpenScholarship: (id) => opened = id)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Scholarship invitations'), findsOneWidget);
      expect(find.textContaining('great fit'), findsOneWidget);

      await tester.tap(find.text('View & apply'));
      await tester.pumpAndSettle();
      expect(invitationSource.responses, ['inv-1:accepted']);
      expect(opened, 'sch-1');
      expect(find.text('Scholarship invitations'), findsNothing);
    });

    testWidgets('decline records declined and removes the invitation', (tester) async {
      setSize(tester, const Size(390, 844));
      String? opened;
      await tester.pumpWidget(
        harness(ScholarshipInvitationsSection(onOpenScholarship: (id) => opened = id)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Decline'));
      await tester.pumpAndSettle();
      expect(invitationSource.responses, ['inv-1:declined']);
      expect(opened, isNull);
      expect(find.text('Scholarship invitations'), findsNothing);
    });

    test('invitation notifications route to the scholarship', () {
      expect(
        notificationTargetRoute(type: 'scholarship_invitation', targetId: 's1'),
        '/scholarship/s1',
      );
      expect(notificationTargetRoute(type: 'decision', targetId: 'a1'), '/application/a1');
      expect(notificationTargetRoute(type: null, targetId: 'a1'), '/application/a1');
      expect(notificationTargetRoute(type: 'scholarship_invitation', targetId: null), isNull);
    });
  });

  group('Overflow safety', () {
    for (final width in [320.0, 390.0]) {
      testWidgets('all widgets fit at ${width}px with 2x text', (tester) async {
        setSize(tester, Size(width, 900));
        invitationSource.rows[0]['message'] = 'A very long sponsor message ' * 8;
        await tester.pumpWidget(
          harness(
            Column(
              children: [
                ShowcaseCard(
                  profile: _profile(
                    birthDate: _adult,
                    bio: 'Aspiring civil engineer who loves flood-resilient design.',
                    links: const [
                      PortfolioLink(
                        label: 'A really long portfolio label here',
                        url: 'https://example.com/portfolio',
                      ),
                    ],
                    items: const [
                      ShowcaseItem(
                        type: ShowcaseItemType.organization,
                        title: 'Supreme Student Government Vice President for Academic Affairs',
                        subtitle: 'Coordinated tutoring programs across five campuses',
                        period: '2024–2026',
                        url: 'https://example.com/sg',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SponsorOptInCard(profile: _profile(birthDate: _adult)),
                const SizedBox(height: 12),
                ScholarshipInvitationsSection(onOpenScholarship: (_) {}),
              ],
            ),
            textScale: 2,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
