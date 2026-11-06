import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:scholaris/dev/provider_preview/main.dart' as preview;
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  /// Opens a destination from the sidebar (desktop) or the drawer (compact).
  Future<void> go(WidgetTester tester, double width, String label) async {
    if (width < 900) {
      await tester.tap(find.byTooltip('Open menu'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  Finder greeting() => find.byWidgetPredicate(
    (w) =>
        w is Text && RegExp(r'^Good (morning|afternoon|evening), Elena$').hasMatch(w.data ?? ''),
  );

  Future<void> open(WidgetTester tester, double width, [double height = 900]) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(preview.buildApp(individualPreview: true));
    await tester.pumpAndSettle();
  }

  testWidgets('Home leads with real review context and a decision shortcut', (
    tester,
  ) async {
    await open(tester, 1280);
    expect(find.textContaining('Sofia Cruz'), findsWidgets);
    expect(greeting(), findsOneWidget);
    expect(find.text('Review applications'), findsOneWidget);
    expect(find.text('A little support. A new beginning.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop review action stays compact in a comparable queue', (
    tester,
  ) async {
    await open(tester, 1280);
    await go(tester, 1280, 'Applications');
    final action = find.widgetWithText(WsButton, 'Review');
    expect(action, findsOneWidget);
    expect(tester.getSize(action).width, lessThan(180));
    expect(find.text('Program'), findsOneWidget);
    expect(find.text('Student'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Review applications shortcut opens the first waiting applicant', (
    tester,
  ) async {
    await open(tester, 1280);
    await tester.tap(find.text('Review applications'));
    await tester.pumpAndSettle();
    expect(find.text('Record a decision'), findsOneWidget);
    expect(find.text('Sofia Cruz'), findsWidgets);
    expect(find.text('Awaiting your decision'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'individual account actions sit at the bottom of the desktop sidebar',
    (tester) async {
      await open(tester, 1280);
      final signOut = tester.getRect(find.byTooltip('Sign out'));
      expect(signOut.bottom, greaterThan(800));
      expect(signOut.bottom, lessThanOrEqualTo(900));
      expect(tester.takeException(), isNull);
    },
  );

  for (final width in [360.0, 1280.0]) {
    testWidgets(
      'individual applications, programs and profile remain usable at $width',
      (tester) async {
        await open(tester, width);
        expect(greeting(), findsOneWidget);
        await go(tester, width, 'Applications');
        expect(find.text('Students you have approved'), findsOneWidget);
        expect(find.text('Approved award value'), findsNothing);
        expect(find.text('Waiting for you'), findsWidgets);
        expect(find.text('Sofia Cruz'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await go(tester, width, 'Programs');
        expect(find.text('Your programs'), findsWidgets);
        expect(tester.takeException(), isNull);
        await go(tester, width, 'Profile & settings');
        expect(
          find.text('Personal statement (not available yet)'),
          findsOneWidget,
        );
        // The evaluation-only provider-type switch stays collapsed by default.
        expect(find.text('Console view mode'), findsNothing);
        expect(find.text('Workspace options'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'individual preview can decide without organization endorsement',
    (tester) async {
      await open(tester, 1280, 1000);
      await go(tester, 1280, 'Applications');
      await tester.tap(find.text('Sofia Cruz'));
      await tester.pumpAndSettle();
      expect(
        find.text('Awaiting a separate reviewer endorsement.'),
        findsNothing,
      );
      expect(find.text('Record a decision'), findsOneWidget);
      expect(find.text('Approve'), findsOneWidget);
      expect(find.text('Decline'), findsOneWidget);
      expect(find.text('Decision note'), findsOneWidget);
      expect(find.text('Approve application'), findsOneWidget);
      expect(find.text('Candidate Evaluation'), findsNothing);
      expect(find.textContaining('COHORT'), findsNothing);
      await tester.tap(find.text('Decline'));
      await tester.pumpAndSettle();
      expect(find.text('Decline application'), findsOneWidget);
    },
  );
}
