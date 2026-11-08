import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:scholaris/dev/provider_preview/main.dart' as preview;
import 'package:scholaris/dev/provider_preview/worst_case_fixtures.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_shell.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> navigateTo(WidgetTester tester, double width, String label) async {
    if (width < 900) {
      final menuFinder = find.byTooltip('Open menu');
      if (menuFinder.evaluate().isNotEmpty) {
        await tester.tap(menuFinder);
        await tester.pumpAndSettle();
      }
    }
    final inSidebar = find.descendant(
      of: find.byType(WsSidebar),
      matching: find.text(label),
    );
    // At 200% text the lazily built sidebar can scroll an earlier entry out of
    // the tree; scroll back up to find it.
    if (inSidebar.evaluate().isEmpty) {
      final scrollable = find.descendant(
        of: find.byType(WsSidebar),
        matching: find.byType(Scrollable),
      );
      if (scrollable.evaluate().isNotEmpty) {
        await tester.scrollUntilVisible(
          inSidebar,
          -200,
          scrollable: scrollable.first,
          maxScrolls: 20,
        );
        await tester.pumpAndSettle();
      }
    }
    // Fail loudly: a silently skipped tab would leave that screen untested.
    expect(inSidebar, findsWidgets, reason: 'Sidebar entry "$label" not found at ${width}px');
    final target = inSidebar.last;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  void checkNoException(WidgetTester tester, String reason) {
    final dynamic err = tester.takeException();
    expect(err, isNull, reason: reason);
  }

  group('Break-UI Adversarial Suite: Organization Provider Workspace', () {
    for (final data in [PreviewData.worst, PreviewData.empty, PreviewData.one, PreviewData.huge]) {
      for (final width in [320.0, 390.0, 1280.0]) {
        for (final textScale in [1.0, 2.0]) {
          testWidgets('Org workspace with ${data.name} data at $width px (textScale: $textScale)', (tester) async {
            tester.view.physicalSize = Size(width, 1000);
            tester.view.devicePixelRatio = 1;
            tester.platformDispatcher.textScaleFactorTestValue = textScale;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

            await tester.pumpWidget(preview.buildApp(
              individualPreview: false,
              data: data,
              showDataToggle: false,
            ));
            await tester.pumpAndSettle();
            checkNoException(tester, 'Home overview rendered cleanly with ${data.name}');

            // Check Applications
            await navigateTo(tester, width, 'Applications');
            checkNoException(tester, 'Applications list rendered cleanly with ${data.name}');

            // Check Programs
            await navigateTo(tester, width, 'Programs');
            checkNoException(tester, 'Programs list rendered cleanly with ${data.name}');

            // Check Team
            await navigateTo(tester, width, 'Team & access');
            checkNoException(tester, 'Team & access rendered cleanly with ${data.name}');

            // Check Activity log
            await navigateTo(tester, width, 'Activity log');
            checkNoException(tester, 'Activity log rendered cleanly with ${data.name}');
          });
        }
      }
    }
  });

  group('Break-UI Adversarial Suite: Individual Provider Workspace', () {
    for (final data in [PreviewData.worst, PreviewData.empty, PreviewData.one, PreviewData.huge]) {
      for (final width in [320.0, 390.0, 1280.0]) {
        for (final textScale in [1.0, 2.0]) {
          testWidgets('Individual workspace with ${data.name} data at $width px (textScale: $textScale)', (tester) async {
            tester.view.physicalSize = Size(width, 1000);
            tester.view.devicePixelRatio = 1;
            tester.platformDispatcher.textScaleFactorTestValue = textScale;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

            await tester.pumpWidget(preview.buildApp(
              individualPreview: true,
              data: data,
              showDataToggle: false,
            ));
            await tester.pumpAndSettle();
            checkNoException(tester, 'Individual Home rendered cleanly with ${data.name}');

            // Check Applications
            await navigateTo(tester, width, 'Applications');
            checkNoException(tester, 'Individual Applications rendered cleanly with ${data.name}');

            // Check Programs
            await navigateTo(tester, width, 'Programs');
            checkNoException(tester, 'Individual Programs rendered cleanly with ${data.name}');

            // Check Budget & support
            await navigateTo(tester, width, 'Budget & support');
            checkNoException(tester, 'Individual Budget & support rendered cleanly with ${data.name}');
          });
        }
      }
    }
  });
}
