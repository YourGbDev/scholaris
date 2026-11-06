import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:scholaris/dev/admin_preview/main.dart' as preview;
import 'package:scholaris/admin/screens/platform_overview_screen.dart';
import 'package:scholaris/admin/screens/reports_safety_screen.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_shell.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  for (final width in [320.0, 360.0, 1280.0]) {
    for (final destination in [
      'Users',
      'Programs',
      'Applications',
      'Payments',
      'Audit log',
    ]) {
      testWidgets('records reflow at $width with enlarged text: $destination', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(preview.buildAdminPreview());
        await tester.pumpAndSettle();
        if (width < 768) {
          await tester.tap(find.byTooltip('Open menu'));
          await tester.pumpAndSettle();
        }
        final inSidebar = find.descendant(
          of: find.byType(WsSidebar),
          matching: find.text(destination),
        );
        final target = inSidebar.first;
        if (inSidebar.hitTestable().evaluate().isEmpty) {
          // The sidebar list is lazy and the footer covers its tail; at 200%
          // text lower entries must be scrolled into the hit-testable area.
          await tester.scrollUntilVisible(
            find.descendant(
              of: find.byType(WsSidebar),
              matching: find.text(destination),
            ),
            100,
            scrollable: find
                .descendant(
                  of: find.byType(WsSidebar),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
        }
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
  for (final size in [
    const Size(360, 800),
    const Size(440, 956),
    const Size(1280, 800),
    const Size(1280, 420),
  ]) {
    testWidgets(
      'owner workspace navigation at ${size.width}x${size.height} with large text',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(preview.buildAdminPreview());
        await tester.pumpAndSettle();
        final scroll = find
            .descendant(
              of: find.byType(PlatformOverviewScreen),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('Review providers'),
          200,
          scrollable: scroll,
        );
        await tester.pumpAndSettle();
        expect(find.text('2 pending provider applications'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.text('Review safety reports'),
          200,
          scrollable: scroll,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Review safety reports'));
        await tester.pumpAndSettle();
        expect(find.text('Reports & safety'), findsWidgets);
        await tester.scrollUntilVisible(
          find.textContaining('Bright Futures Scholarship').first,
          200,
          scrollable: find
              .descendant(
                of: find.byType(ReportsSafetyScreen),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Bright Futures Scholarship'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'platform totals support 200 percent text on mobile',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(preview.buildAdminPreview());
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'student reporting demonstration records a fictional friend report only',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(preview.buildAdminPreview());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Preview student report'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Nothing is submitted to Scholaris'),
        findsOneWidget,
      );
      await tester.tap(find.text('It happened to me'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Someone told me').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'What happened?'),
        'Fictional example: a friend described an unsafe private meeting request.',
      );
      await tester.tap(find.text('Add fictional report'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('2 urgent reports need review'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
