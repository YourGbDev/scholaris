// Provider Intelligence tab: organize commands read on the device, the AI's
// organize command, privacy of what is sent, and the page on a narrow screen
// with large text.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/features/applications/models/application.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/provider/intelligence/applicant_view.dart';
import 'package:scholaris/features/provider/intelligence/intelligence_service.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_intelligence.dart';
import 'package:scholaris/features/profile/models/student_profile.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/provider/providers/provider_scholarships_provider.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/shared/theme/app_theme.dart';

import 'helpers/load_app_fonts.dart';

const _programs = <IntelligenceProgram>[
  (id: 'sch-1', title: 'Bagwis Science Scholarship'),
  (id: 'sch-2', title: 'Tanglaw Senior High Scholarship'),
];

class _FakeService implements IntelligenceService {
  _FakeService(this.reply);
  final IntelligenceReply reply;
  final asked = <({String message, IntelligenceStats stats})>[];

  @override
  Future<IntelligenceReply> ask({
    required String message,
    required bool organization,
    required IntelligenceStats stats,
    required List<IntelligenceProgram> programs,
  }) async {
    asked.add((message: message, stats: stats));
    return reply;
  }
}

class _Apps extends IncomingApplicationsNotifier {
  @override
  Future<List<Application>> build() async => [
    for (final (i, s) in [
      ApplicationStatus.submitted,
      ApplicationStatus.underReview,
      ApplicationStatus.approved,
      ApplicationStatus.draft,
    ].indexed)
      Application(
        id: 'app-$i',
        userId: 'student-$i',
        scholarshipId: 'sch-1',
        status: s,
      ),
  ];
}

class _Programs extends ProviderScholarshipsNotifier {
  @override
  Future<List<Scholarship>> build() async => [
    Scholarship(
      id: 'sch-1',
      title: 'Bagwis Science Scholarship',
      minGpa: 1,
      deadline: DateTime(2026, 12),
    ),
  ];
}

void main() {
  group('parseApplicantCommand', () {
    test('reads common organize requests', () {
      final newest = parseApplicantCommand(
        'can u organize my applicants to the newest applicants',
        _programs,
      )!;
      expect(newest.status, ApplicantStatusView.all);
      expect(newest.order, ApplicantOrder.newest);

      final approved = parseApplicantCommand(
        'show only approved applicants for Bagwis',
        _programs,
      )!;
      expect(approved.status, ApplicantStatusView.approved);
      expect(approved.scholarshipId, 'sch-1');

      expect(
        parseApplicantCommand('sort applicants A to Z', _programs)!.order,
        ApplicantOrder.nameAZ,
      );
      expect(
        parseApplicantCommand('list applications oldest first', _programs)!
            .order,
        ApplicantOrder.oldest,
      );
      expect(
        parseApplicantCommand('show applicants waiting for review', _programs)!
            .status,
        ApplicantStatusView.waiting,
      );
    });

    test('leaves other requests for the AI', () {
      expect(
        parseApplicantCommand('Write a description for a STEM scholarship',
            _programs),
        isNull,
      );
      expect(
        parseApplicantCommand('How many applicants did I get this week?',
            _programs),
        isNull,
      );
      expect(parseApplicantCommand('hello', _programs), isNull);
    });
  });

  test('the AI organize command only keeps a program it names exactly', () {
    final view = ApplicantView.fromJson({
      'type': 'organize',
      'status': 'not_selected',
      'order': 'name_za',
      'program': 'tanglaw senior high scholarship',
    }, _programs);
    expect(view.status, ApplicantStatusView.notSelected);
    expect(view.order, ApplicantOrder.nameZA);
    expect(view.scholarshipId, 'sch-2');

    final unknown = ApplicantView.fromJson({
      'status': 'top_ranked',
      'order': 'best_first',
      'program': 'Some Other Program',
    }, _programs);
    expect(unknown.status, ApplicantStatusView.all);
    expect(unknown.order, ApplicantOrder.newest);
    expect(unknown.scholarshipId, isNull);
  });

  test('what is sent to the AI holds only totals and program titles', () {
    const stats = IntelligenceStats(
      total: 3,
      waiting: 1,
      decision: 1,
      approved: 1,
      notSelected: 0,
      programs: [(title: 'Bagwis Science Scholarship', open: true, applications: 3)],
    );
    final json = stats.toJson();
    expect(json.keys, unorderedEquals(['applications', 'programs']));
    expect((json['programs'] as List).single, {
      'title': 'Bagwis Science Scholarship',
      'open': true,
      'applications': 3,
    });
  });

  group('Intelligence page', () {
    setUpAll(loadAppFonts);

    Widget host(_FakeService service, void Function(ApplicantView) onOrganize,
            {double textScale = 1, String? gender, bool dark = false}) =>
        ProviderScope(
          overrides: [
            intelligenceServiceProvider.overrideWithValue(service),
            incomingApplicationsProvider.overrideWith(_Apps.new),
            providerScholarshipsProvider.overrideWith(_Programs.new),
            currentProfileProvider.overrideWith(
              (ref) async => StudentProfile(
                id: 'provider-1',
                fullName: 'Provider',
                region: 'NCR',
                gpa: 0,
                yearLevel: 1,
                course: '',
                setupComplete: true,
                gender: gender,
              ),
            ),
          ],
          child: MaterialApp(
            theme: dark ? scholarisDarkTheme() : scholarisTheme(),
            builder: (context, w) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: w!,
            ),
            home: Scaffold(
              body: WsIntelligencePage(
                organization: true,
                onOrganize: onOrganize,
              ),
            ),
          ),
        );

    for (final (gender, name) in [(null, 'Ariel'), ('female', 'Ari')]) {
      testWidgets('greets as $name for a ${gender ?? 'unset'} profile', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(host(
          _FakeService(const IntelligenceAnswer('unused')),
          (_) {},
          gender: gender,
        ));
        await tester.pumpAndSettle();
        expect(find.text('Hi, I\'m $name.'), findsOneWidget);
        final portrait = tester.widget<Image>(
          find.descendant(
            of: find.byKey(const ValueKey('intelligence-welcome')),
            matching: find.byType(Image),
          ),
        );
        expect(
          (portrait.image as AssetImage).assetName,
          gender == 'female'
              ? 'assets/mascots/greetings/ari.png'
              : 'assets/mascots/greetings/ariel.png',
        );
        expect(tester.takeException(), isNull);
      });
    }

    for (final (name, size, scale, dark) in [
      ('desktop', const Size(1280, 800), 1.0, false),
      ('narrow phone, large text', const Size(320, 640), 2.0, false),
      ('dark desktop', const Size(1280, 800), 1.0, true),
    ]) {
      testWidgets('organizes applicants on the device on a $name', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final service = _FakeService(const IntelligenceAnswer('unused'));
        ApplicantView? organized;
        await tester.pumpWidget(
          host(service, (v) => organized = v, textScale: scale, dark: dark),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('intelligence-input')),
          'organize my applicants newest first',
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey('intelligence-send')),
        );
        await tester.tap(find.byKey(const ValueKey('intelligence-send')));
        await tester.pumpAndSettle();

        expect(organized?.order, ApplicantOrder.newest);
        expect(service.asked, isEmpty); // no AI call, no quota used
        expect(find.textContaining('newest first'), findsWidgets);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('other questions go to the AI with totals only', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final service = _FakeService(
        const IntelligenceAnswer('You have 3 applications so far.'),
      );
      await tester.pumpWidget(host(service, (_) {}));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey(
          'intelligence-suggestion-Explain my application numbers',
        )),
      );
      await tester.pumpAndSettle();

      final sent = service.asked.single;
      expect(sent.stats.total, 3); // the draft is not counted
      expect(sent.stats.waiting, 1);
      expect(sent.stats.decision, 1);
      expect(sent.stats.approved, 1);
      expect(sent.stats.toJson().toString(), isNot(contains('student-')));
      expect(find.text('You have 3 applications so far.'), findsOneWidget);
    });

    testWidgets('explains when the AI is not connected yet', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final service = _FakeService(
        const IntelligenceUnavailable(
          SupabaseIntelligenceService.notConnected,
        ),
      );
      await tester.pumpWidget(host(service, (_) {}));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('intelligence-input')),
        'Write a description for a STEM scholarship',
      );
      await tester.tap(find.byKey(const ValueKey('intelligence-send')));
      await tester.pumpAndSettle();
      expect(find.textContaining('isn\'t connected yet'), findsOneWidget);
    });
  });
}
