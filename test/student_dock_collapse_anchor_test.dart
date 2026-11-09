import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/features/home/presentation/home_screen.dart';

/// Nov 9: the expanded capsule is narrower and centred, but the collapsed
/// pill must land in its original spot at the dock row's left margin (16pt).
void main() {
  Future<void> pumpDock(
    WidgetTester tester, {
    required bool collapsed,
    double width = 430,
  }) async {
    tester.view.physicalSize = Size(width, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: StudentBottomNav(
              tabIndex: 0,
              onSelectTab: (_) {},
              onQuickAction: () {},
              isCollapsed: collapsed,
              onExpand: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('expanded capsule is centred and narrower than the row', (
    tester,
  ) async {
    await pumpDock(tester, collapsed: false);
    final row = tester.getRect(
      find.byKey(const ValueKey('student-nav-expanded-row')),
    );
    expect(row.width, closeTo(400 - 48, .5));
    expect(row.left, closeTo((430 - row.width) / 2, .5));
  });

  testWidgets('collapsed pill returns to the original left margin', (
    tester,
  ) async {
    await pumpDock(tester, collapsed: true);
    final pill = tester.getRect(
      find.byKey(const ValueKey('student-nav-compact-control')),
    );
    expect(pill.left, closeTo(16, .5));
  });
}
