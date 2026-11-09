import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:scholaris/dev/provider_preview/main.dart' as preview;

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

  for (final width in [320.0, 360.0, 390.0, 1280.0]) {
    testWidgets('individual destinations preserve controls at 200% and $width', (tester) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(preview.buildApp(individualPreview: true));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Home');
      await go(tester, width, 'Applications');
      expect(tester.takeException(), isNull, reason: 'Applications');
      await tester.scrollUntilVisible(find.text('Sofia Cruz'), 180, scrollable: find.byType(Scrollable).first);
      expect(find.text('Next Chapter Scholarship'), findsWidgets);
      expect(tester.takeException(), isNull, reason: 'Application record');
      await go(tester, width, 'Programs');
      expect(tester.takeException(), isNull, reason: 'Programs');
      await go(tester, width, 'Budget & support');
      expect(tester.takeException(), isNull, reason: 'Budget & support');
      await go(tester, width, 'Profile & settings');
      expect(tester.takeException(), isNull, reason: 'Profile & settings');
      // No text is shrunk to fit (SVG marks scale with an image FittedBox).
      expect(
        find.ancestor(of: find.byType(Text), matching: find.byType(FittedBox)),
        findsNothing,
      );
    });
  }

  testWidgets('desktop navigation: selected item medium, others regular', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(preview.buildApp(individualPreview: true));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.text('Home')).style?.fontWeight, FontWeight.w500);
    expect(tester.widget<Text>(find.text('Applications').first).style?.fontWeight, FontWeight.w400);
  });

  testWidgets('individual Home greets with a gender-matched mascot', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(preview.buildApp(individualPreview: true));
    await tester.pumpAndSettle();
    final mascot = find.byWidgetPredicate(
      (w) =>
          w is Image &&
          w.image is AssetImage &&
          (w.image as AssetImage).assetName.startsWith('assets/mascots/greetings/'),
    );
    expect(mascot, findsOneWidget);
  });
}
