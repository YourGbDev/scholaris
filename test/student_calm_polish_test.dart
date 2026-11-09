import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/features/home/presentation/home_screen.dart';
import 'package:scholaris/features/home/presentation/widgets/liquid_glass_pill.dart';

void main() {
  for (final safeBottom in [0.0, 34.0]) {
    testWidgets('lower dock respects bottom safe area $safeBottom', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: MediaQuery(
        data: MediaQueryData(size: const Size(390, 844), padding: EdgeInsets.only(bottom: safeBottom)),
        child: Scaffold(body: Align(alignment: Alignment.bottomCenter,
          child: StudentBottomNav(tabIndex: 0, onSelectTab: (_) {}, onQuickAction: () {}))),
      )));
      await tester.pumpAndSettle();
      final dock = tester.getRect(find.byType(LiquidGlassPill));
      // Nov 9: the dock sits partly inside the safe area (inset = safe - 14, min 10).
      expect(dock.bottom, closeTo(844 - studentDockBottomInset(safeBottom), .1));
      expect(dock.bottom, closeTo(844 - (safeBottom > 0 ? safeBottom - 14 : 10), .1));
      final add = tester.getRect(find.byKey(const ValueKey('student-nav-quick-action')));
      expect(add.bottom, lessThanOrEqualTo(dock.bottom + .1));
    });
  }
}
