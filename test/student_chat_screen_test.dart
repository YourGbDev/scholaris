import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/home/chat/student_chat_service.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/features/home/presentation/home_screen.dart';
import 'package:scholaris/features/home/presentation/student_chat_screen.dart';
import 'package:scholaris/features/home/presentation/widgets/student_action_sheet.dart';
import 'package:scholaris/features/profile/models/student_profile.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';

final _listings = [
  Scholarship(
    id: '3f2b8c1e-9a4d-4e6f-8b2a-1c3d5e7f9a0b',
    title: 'Tanglaw Senior High Scholarship',
    provider: 'Tanglaw Learning Circle',
    minGpa: 85,
    deadline: DateTime.now().add(const Duration(days: 30)),
  ),
  Scholarship(
    id: '9c1d2e3f-4a5b-4c6d-8e7f-0a1b2c3d4e5f',
    title: 'Sinag STEM Undergraduate Scholarship',
    provider: 'Sinag Science Trust',
    minGpa: 2,
    deadline: DateTime.now().add(const Duration(days: 60)),
  ),
];

class _FakeChat implements StudentChatService {
  _FakeChat(this.reply);
  final ChatReply reply;
  final asked = <({
    String question,
    String companion,
    List<ChatTurn> history,
    List<Map<String, dynamic>> listings,
  })>[];

  @override
  Future<ChatReply> ask({
    required String question,
    required String companion,
    required List<ChatTurn> history,
    required List<Map<String, dynamic>> listings,
  }) async {
    asked.add((
      question: question,
      companion: companion,
      history: history,
      listings: listings,
    ));
    return reply;
  }
}

void main() {
  group('chatListingsFor', () {
    final today = DateTime(2026, 11, 11);
    Scholarship s(String id, String title, {int days = 10, bool active = true}) =>
        Scholarship(
          id: id,
          title: title,
          minGpa: 0,
          isActive: active,
          deadline: today.add(Duration(days: days)),
        );

    test('matches first, then words from the question, open listings only', () {
      final match = s('m', 'Agapay Need-Based Grant');
      final nursing = s('n', 'Nursing Leadership Scholarship', days: 50);
      final soon = s('x', 'Kislap Freshman Excellence Award', days: 2);
      final closed = s('c', 'Nursing Closed Grant', active: false);
      final past = s('p', 'Nursing Past Grant', days: -1);
      final picked = chatListingsFor(
        'any nursing scholarships?',
        matches: [match],
        all: [match, nursing, soon, closed, past],
        today: today,
      );
      expect(picked.map((x) => x.id), ['m', 'n', 'x']);
    });

    test('the AI gets public listing fields only', () {
      final json = chatListingJson(_listings.first, match: true);
      expect(
        json.keys,
        unorderedEquals([
          'id', 'title', 'provider', 'description', 'deadline', 'amount_php',
          'coverage', 'frequency', 'grade_requirement', 'year_levels',
          'courses', 'location', 'monthly_income_limit_php', 'for_pwd',
          'for_indigenous', 'slots', 'matches_profile',
        ]),
      );
      expect(json['grade_requirement'], '85% avg+');
      expect(json['matches_profile'], isTrue);
    });
  });

  Future<void> openChat(
    WidgetTester tester, {
    String? gender,
    String name = 'Alex Reyes',
    double scale = 1,
    bool seen = true,
    bool enterChat = true,
    String userId = 'student',
    StudentChatService? service,
    bool dark = false,
  }) async {
    SharedPreferences.setMockInitialValues(
      seen ? {'student_chat_guide_v1_$userId': true} : {},
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentProfileProvider.overrideWith(
            (ref) async =>
                StudentProfile(id: userId, fullName: name, gender: gender),
          ),
          studentChatServiceProvider.overrideWithValue(
            service ?? _FakeChat(const ChatUnavailable('unused')),
          ),
          scholarshipsProvider.overrideWith((ref) async => _listings),
          matchesProvider.overrideWith((ref) async => [_listings.first]),
        ],
        child: MaterialApp(
          theme: dark ? scholarisDarkTheme() : scholarisTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showStudentActionSheet(context),
                child: const Text('Open actions'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chat'));
    await tester.pumpAndSettle();
    if (seen && enterChat) {
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
    }
  }

  testWidgets(
    'chat intro returns on every opening even after saved completion',
    (tester) async {
      await openChat(tester, enterChat: false);
      expect(find.text('Meet Ari'), findsOneWidget);
      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chat'));
      await tester.pumpAndSettle();
      expect(find.text('Meet Ari'), findsOneWidget);
      expect(find.text('1 of 3'), findsOneWidget);
    },
  );

  for (final gender in ['Male', 'Female']) {
    testWidgets(
      'chat uses profile name and $gender mascot with a working back button',
      (tester) async {
        await openChat(tester, gender: gender);
        expect(find.text('Hi, Alex!'), findsOneWidget);
        final images = tester
            .widgetList<Image>(find.byType(Image))
            .map((image) => image.image)
            .whereType<AssetImage>();
        expect(
          images.map((image) => image.assetName),
          contains(
            gender == 'Female'
                ? 'assets/mascots/greetings/ariel.png'
                : 'assets/mascots/greetings/ari.png',
          ),
        );
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.text('Open actions'), findsOneWidget);
        expect(find.text('Quick actions'), findsNothing);
      },
    );
  }

  testWidgets('a typed draft survives replaying the chat guide', (
    tester,
  ) async {
    await openChat(tester);
    await tester.enterText(
      find.byType(TextField),
      'Which scholarships fit my course?',
    );
    await tester.tap(find.byTooltip('Chat help'));
    await tester.pumpAndSettle();
    expect(find.text('Meet Ari'), findsOneWidget);
    expect(find.text('1 of 3'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Which scholarships fit my course?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (label, size, scale, dark) in [
    ('phone', const Size(390, 844), 1.0, false),
    ('narrow phone, large text', const Size(320, 640), 2.0, false),
    ('dark phone', const Size(390, 844), 1.0, true),
  ]) {
    testWidgets('asks the companion and shows its answer on a $label', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final service = _FakeChat(
        ChatAnswer(
          'Tanglaw is open for Grade 11 and 12 students.',
          listingIds: [_listings.first.id],
        ),
      );
      await openChat(tester, service: service, scale: scale, dark: dark);

      await tester.enterText(
        find.byKey(const ValueKey('student-chat-input')),
        'Any scholarships for senior high?',
      );
      await tester.tap(find.byKey(const ValueKey('student-chat-send')));
      await tester.pumpAndSettle();

      final sent = service.asked.single;
      expect(sent.question, 'Any scholarships for senior high?');
      expect(sent.companion, 'Ari'); // male/unset student talks with Ari
      expect(sent.history, isEmpty);
      final first = sent.listings.first;
      expect(first['id'], _listings.first.id);
      expect(first['matches_profile'], isTrue);
      expect(sent.listings.toString(), isNot(contains('Alex')));

      expect(find.text('Any scholarships for senior high?'), findsOneWidget);
      expect(
        find.text('Tanglaw is open for Grade 11 and 12 students.'),
        findsOneWidget,
      );
      expect(find.text('Tanglaw Senior High Scholarship'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('student-chat-input')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      // A follow-up carries the conversation so far.
      await tester.enterText(
        find.byKey(const ValueKey('student-chat-input')),
        'What documents does it need?',
      );
      await tester.tap(find.byKey(const ValueKey('student-chat-send')));
      await tester.pumpAndSettle();
      expect(service.asked.last.history, hasLength(2));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('says plainly when chat is not connected yet', (tester) async {
    await openChat(
      tester,
      service: _FakeChat(
        const ChatUnavailable(SupabaseStudentChatService.notConnected),
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('student-chat-input')),
      'Hello',
    );
    await tester.tap(find.byKey(const ValueKey('student-chat-send')));
    await tester.pumpAndSettle();
    expect(find.textContaining('isn\'t connected yet'), findsOneWidget);
    expect(find.textContaining('don\'t share personal details'), findsOneWidget);
  });

  testWidgets(
    'chat composer remains usable with keyboard and enlarged phone text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await openChat(tester, gender: 'Female', scale: 2);
      expect(tester.takeException(), isNull, reason: 'before keyboard');
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      await tester.tap(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'My draft');
      await tester.pumpAndSettle();
      expect(find.byType(TextField).hitTestable(), findsOneWidget);
      expect(
        tester.getBottomRight(find.byType(TextField)).dy,
        lessThanOrEqualTo(328),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('each visit can finish on skip or final start and replay', (
    tester,
  ) async {
    await openChat(tester, seen: false, gender: 'Male');
    expect(find.text('Meet Ari'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('student_chat_guide_v1_student'), isNull);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Find your next opportunity'), findsOneWidget);
    expect(prefs.getBool('student_chat_guide_v1_student'), isNull);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Tools for your next step'), findsOneWidget);
    await tester.tap(find.text('Start chat'));
    await tester.pumpAndSettle();
    expect(prefs.getBool('student_chat_guide_v1_student'), isNull);
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.byTooltip('Chat help'));
    await tester.pumpAndSettle();
    expect(find.text('Meet Ari'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('skipping does not persist a completion flag', (tester) async {
    await openChat(tester, seen: false, userId: 'second');
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('student_chat_guide_v1_second'), isNull);
    expect(prefs.getBool('student_chat_guide_v1_student'), isNull);
  });

  testWidgets('each visible tool opens directly without a confirmation', (
    tester,
  ) async {
    await openChat(tester);
    for (final label in ['Scan QR', 'Upload document', 'Find scholarships']) {
      expect(find.text(label).hitTestable(), findsOneWidget);
    }
    expect(find.text('Open tool'), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('Find scholarships opens Home with Discover selected', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'student_chat_guide_v1_student': true,
    });
    final router = GoRouter(
      initialLocation: '/chat',
      routes: [
        GoRoute(path: '/chat', builder: (_, _) => const StudentChatScreen()),
        GoRoute(
          path: '/home',
          builder: (_, _) => Consumer(
            builder: (_, ref, _) => Scaffold(
              body: Text('Selected tab ${ref.watch(homeTabIndexProvider)}'),
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserIdProvider.overrideWithValue('student'),
          currentProfileProvider.overrideWith(
            (ref) async =>
                const StudentProfile(id: 'student', fullName: 'Alex Reyes'),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Find scholarships'));
    await tester.pumpAndSettle();
    expect(find.text('Open tool'), findsNothing);
    expect(find.text('Selected tab 1'), findsOneWidget);
    expect(find.byType(StudentChatScreen), findsNothing);
  });

  testWidgets(
    'guide fits narrow enlarged text and leaving does not complete it',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await openChat(tester, seen: false, scale: 2);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Start chat').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Previous guide step'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Previous guide step'));
      await tester.pumpAndSettle();
      expect(find.text('Meet Ari'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('student_chat_guide_v1_student'), isNull);
    },
  );
}
