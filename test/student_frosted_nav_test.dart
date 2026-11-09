import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/features/home/presentation/home_screen.dart';
import 'package:scholaris/features/home/presentation/widgets/student_nav_icon.dart';
import 'package:scholaris/features/home/presentation/widgets/student_selection_indicator.dart';
import 'package:scholaris/features/home/presentation/widgets/liquid_glass_pill.dart';

void main() {
  testWidgets('collapsed icon centers in a 56px circle and retains selected green', (tester) async {
    Widget host(bool collapsed) => MaterialApp(home: MediaQuery(
      data: const MediaQueryData(size: Size(440, 900)),
      child: Scaffold(body: StudentBottomNav(tabIndex: 0, isCollapsed: collapsed,
        onSelectTab: (_) {}, onQuickAction: () {})),
    ));
    await tester.pumpWidget(host(false));
    final home = find.byKey(const ValueKey('student-nav-home'));
    final initialIcon = find.descendant(of: home, matching: find.byType(StudentNavIcon)).first;
    expect(tester.widget<StudentNavIcon>(initialIcon).size, 22);
    expect(tester.widget<StudentNavIcon>(initialIcon).color, const Color(0xFF1F6338));
    await tester.pumpWidget(host(true));
    await tester.pump(const Duration(milliseconds: 220));
    final movingHome = find.byKey(const ValueKey('student-nav-home'));
    final movingIcon = find.descendant(of: movingHome, matching: find.byType(StudentNavIcon)).first;
    expect(tester.getCenter(movingIcon).dy, closeTo(tester.getCenter(movingHome).dy, .1));
    await tester.pumpAndSettle();
    final compact = find.byKey(const ValueKey('student-nav-compact-control'));
    expect(tester.getSize(compact), const Size(56, 56));
    final icon = find.descendant(of: compact, matching: find.byType(StudentNavIcon)).first;
    expect(tester.getCenter(icon), tester.getCenter(compact));
    expect(tester.widget<StudentNavIcon>(icon).color, kStudentNavSelectedGreen);
  });

  testWidgets(
    'dock and Add cell share one milky Gaussian glass capsule with a single rim',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StudentBottomNav(
              tabIndex: 0,
              onSelectTab: (_) {},
              onQuickAction: () {},
            ),
          ),
        ),
      );
      final surfaces = tester
          .widgetList<LiquidGlassPill>(find.byType(LiquidGlassPill))
          .toList();
      // Nov 9: one connected capsule holds the four tabs and the Add cell.
      expect(surfaces, hasLength(1));
      for (final glass in surfaces) {
        expect(glass.coreBlur, kStudentNavDockGlassBlur);
        expect(glass.coreBlur, 16);
        expect(glass.tintOpacity, kStudentNavDockGlassTintOpacity);
        expect(glass.tintOpacity, .92);
      }
      final filters = find.descendant(
        of: find.byType(LiquidGlassPill),
        matching: find.byType(BackdropFilter),
      );
      expect(filters, findsOneWidget);
      for (final filter in filters.evaluate()) {
        expect(
          find.ancestor(
            of: find.byWidget(filter.widget),
            matching: find.byType(BackdropFilter),
          ),
          findsNothing,
          reason: 'Rim and core must not compound Gaussian blur.',
        );
      }
      // The single rim (neutral edge + specular inner rim) is one painter.
      final rims = tester
          .widgetList<CustomPaint>(
            find.descendant(
              of: find.byType(LiquidGlassPill),
              matching: find.byType(CustomPaint),
            ),
          )
          .where((p) => p.foregroundPainter != null);
      expect(rims, hasLength(1));
      // Add is a cell inside the capsule's bounds, not a second glass surface.
      final capsule = tester.getRect(find.byType(LiquidGlassPill));
      final addRect = tester.getRect(
        find.byKey(const ValueKey('student-nav-quick-action')),
      );
      expect(addRect.right, closeTo(capsule.right, .1));
      expect(capsule.contains(addRect.center), isTrue);
      final label = tester.widget<Text>(find.text('Home'));
      expect(label.style!.fontSize, 10.5);
      expect(label.style!.fontWeight, FontWeight.w600);
      expect(label.style!.letterSpacing, -.1);
      final plus = tester.widget<StudentNavIcon>(
        find.descendant(
          of: find.byKey(const ValueKey('student-nav-quick-action')),
          matching: find.byType(StudentNavIcon),
        ),
      );
      expect(plus.glyph, StudentNavGlyph.add);
      expect(plus.size, 22);
      // Unselected ink is textPrimary (light value).
      expect(plus.color, const Color(0xFF111827));
      final selection = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('student-nav-moving-indicator')),
      );
      final lens = selection.decoration as BoxDecoration;
      expect(lens.gradient, isNull);
      expect(lens.color, const Color(0xFFE8EBEA));
      expect(lens.border, isNull);
      expect(lens.borderRadius, BorderRadius.circular(999));
    },
  );

  testWidgets(
    'selection leads in each direction, bulges 12px and redirects without jumping',
    (tester) async {
      Widget host(int index) => MaterialApp(
        home: Center(
          child: SizedBox(
            width: 320,
            height: 58,
            child: StudentSelectionIndicator(
              index: index,
              duration: const Duration(milliseconds: 400),
            ),
          ),
        ),
      );
      final marker = find.byKey(const ValueKey('student-nav-moving-indicator'));
      await tester.pumpWidget(host(0));
      final first = tester.getRect(marker);
      await tester.pumpWidget(host(3));
      await tester.pump(const Duration(milliseconds: 100));
      final stretched = tester.getRect(marker);
      expect(
        stretched.right - first.right,
        greaterThan(stretched.left - first.left),
      );
      await tester.pump(const Duration(milliseconds: 100));
      final rightward = tester.getRect(marker);
      expect(rightward.height, closeTo(first.height + 12, .1));
      final dock = tester.getRect(find.byType(StudentSelectionIndicator));
      expect(rightward.top, closeTo(dock.top - 1, .1));
      await tester.pumpWidget(host(0));
      expect(tester.getRect(marker).left, closeTo(rightward.left, .1));
      expect(tester.getRect(marker).right, closeTo(rightward.right, .1));
      expect(tester.getRect(marker).height, closeTo(rightward.height, .1));
      await tester.pumpAndSettle();
      await tester.pumpWidget(host(3));
      await tester.pumpAndSettle();
      final last = tester.getRect(marker);
      await tester.pumpWidget(host(0));
      await tester.pump(const Duration(milliseconds: 100));
      final leftward = tester.getRect(marker);
      expect(
        last.left - leftward.left,
        greaterThan(last.right - leftward.right),
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(marker), first);
    },
  );

  testWidgets(
    'active tab content magnifies briefly and returns to its anchored size',
    (tester) async {
      Widget host(int index, {bool reduced = false}) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(440, 900),
            disableAnimations: reduced,
          ),
          child: Scaffold(
            body: StudentBottomNav(
              tabIndex: index,
              onSelectTab: (_) {},
              onQuickAction: () {},
            ),
          ),
        ),
      );
      await tester.pumpWidget(host(0));
      await tester.pumpWidget(host(1));
      await tester.pump(const Duration(milliseconds: 100));
      double magnification() => tester
          .widgetList<Transform>(
            find.ancestor(
              of: find.text('Discover'),
              matching: find.byType(Transform),
            ),
          )
          .map((w) => w.transform.entry(0, 0))
          .reduce((a, b) => a > b ? a : b);
      expect(magnification(), closeTo(1.03, .001));
      await tester.pumpAndSettle();
      expect(magnification(), 1);
      await tester.pumpWidget(host(0, reduced: true));
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
    },
  );
}
