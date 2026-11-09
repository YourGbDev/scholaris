import 'package:scholaris/features/home/presentation/widgets/liquid_glass_pill.dart';
// ignore_for_file: avoid_print
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/shared/theme/app_theme.dart' show kTextPrimary;
import 'package:scholaris/features/home/presentation/widgets/student_nav_icon.dart';
import 'package:scholaris/features/home/presentation/home_screen.dart';

void main() {
  testWidgets('Student Nav Rebuild: Full-height viewport, extendBody, and LiquidGlass capsule with Add cell',
      (WidgetTester tester) async {
    const screenWidth = 440.0;
    const screenHeight = 956.0;
    tester.view.physicalSize = const Size(screenWidth, screenHeight);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: HomeScreen(),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    print('\n======================================================');
    print('  STUDENT NAV REBUILD VERIFICATION SUITE');
    print('======================================================\n');

    // 1. Assert Scaffold.extendBody == true
    final scaffoldFinder = find.byType(Scaffold).first;
    final scaffold = tester.widget<Scaffold>(scaffoldFinder);
    print('[ASSERTION 1] Checking Scaffold.extendBody');
    print('  - Scaffold.extendBody: ${scaffold.extendBody}');
    expect(scaffold.extendBody, isTrue,
        reason: 'Scaffold.extendBody must be true to allow body to fill full height.');

    // Assert Scaffold has no bottomNavigationBar widget set
    print('  - Scaffold.bottomNavigationBar: ${scaffold.bottomNavigationBar}');
    expect(scaffold.bottomNavigationBar, isNull,
        reason: 'bottomNavigationBar must be null (nav is moved to Stack foreground layer).');

    // 2. Assert scroll view's viewport bottom edge equals screen height (956.0)
    print('\n[ASSERTION 2] Checking ScrollView Viewport Bounds');
    final viewportFinder = find.byType(Viewport).first;
    final renderViewport = tester.renderObject(viewportFinder) as RenderViewport;
    final viewportGlobalOffset = renderViewport.localToGlobal(Offset.zero);
    final viewportBottomEdge = viewportGlobalOffset.dy + renderViewport.size.height;

    print('  - Viewport global position: $viewportGlobalOffset');
    print('  - Viewport size: ${renderViewport.size}');
    print('  - Viewport bottom edge: $viewportBottomEdge');
    print('  - Target screen height: $screenHeight');

    expect(viewportBottomEdge, equals(screenHeight),
        reason: 'The scroll view viewport must extend to the very bottom of the screen (956.0).');

    // Also verify nav overlay bounds and height equality
    final sizedBox58Finder = find.byWidgetPredicate(
      (w) => w is SizedBox && w.height == 62.0 && w.width == null,
    );
    final outerSizedBoxBox = tester.renderObject(sizedBox58Finder.first) as RenderBox;

    final navFinder = find.descendant(
      of: find.byType(StudentBottomNav),
      matching: find.byType(LiquidGlassPill),
    );
    expect(navFinder, findsOneWidget,
        reason: 'Nov 9: one connected LiquidGlass capsule holds the four tabs and the Add cell.');

    final pillRenderBox = tester.renderObject(navFinder.first) as RenderBox;
    final pillOffset = pillRenderBox.localToGlobal(Offset.zero);

    final addRect = tester.getRect(find.byKey(const ValueKey('student-nav-quick-action')));
    final pillRect = pillOffset & pillRenderBox.size;

    print('[NAV OVERLAY BOUNDS]');
    print('  - Outer SizedBox(height: 62) size: ${outerSizedBoxBox.size}');
    print('  - Capsule bounds: $pillRect');
    print('  - Add cell bounds: $addRect');

    expect(outerSizedBoxBox.size.height, equals(62.0),
        reason: 'Outer SizedBox must render at height 62.0.');
    expect(pillRenderBox.size.height, equals(62.0),
        reason: 'Capsule must render at full 62.0 height.');
    expect(pillRect.contains(addRect.center), isTrue,
        reason: 'Add cell sits inside the capsule.');
    expect(addRect.right, closeTo(pillRect.right, .1),
        reason: 'Add cell is anchored at the right end of the capsule.');

    // 3. Assert the Add cell uses the shared nav icon with high-contrast ink
    print('[ASSERTION 3] Checking Add cell icon and glass surface');
    final addIconFinder = find.descendant(
      of: find.byKey(const ValueKey('student-nav-quick-action')),
      matching: find.byType(StudentNavIcon),
    );
    expect(addIconFinder, findsOneWidget);

    final addIconWidget = tester.widget<StudentNavIcon>(addIconFinder);
    print('  - Add icon color: ${addIconWidget.color}');
    expect(addIconWidget.glyph, StudentNavGlyph.add);
    expect(addIconWidget.color, equals(kTextPrimary),
        reason: 'Add icon uses the same unselected ink as the tabs.');

    final glass = tester.widget<LiquidGlassPill>(navFinder);
    print('  - Capsule core blur: ${glass.coreBlur}');
    print('  - Capsule tintOpacity: ${glass.tintOpacity}');

    expect(glass.coreBlur, 16);
    expect(glass.tintOpacity, .92);

    // Verify no solid opaque Container inside the capsule tree
    final capsuleContainers = tester.widgetList<Container>(
      find.descendant(
        of: navFinder,
        matching: find.byType(Container),
      ),
    );

    for (final container in capsuleContainers) {
      if (container.color != null) {
        expect(container.color!.a, lessThan(1.0),
            reason: 'No container in the glass capsule may have a solid opaque color.');
      }
      final decoration = container.decoration;
      if (decoration is BoxDecoration && decoration.color != null) {
        expect(decoration.color!.a, lessThan(1.0),
            reason: 'No BoxDecoration in the glass capsule may have a solid opaque color.');
      }
    }

    print('\n======================================================');
    print('  All student navigation rebuild assertions passed.');
    print('======================================================\n');
  });
}
