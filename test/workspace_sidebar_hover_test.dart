// Sidebar hover (November 10, 2026): moving the mouse across rows must leave
// only the row under the pointer highlighted, and a row the pointer left must
// end fully clear. The old version tracked hover through the focus highlight
// mode, which left rows stuck gray, and faded from transparent black, which
// flashed a darker gray mid-fade.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_shell.dart';
import 'package:scholaris/shared/theme/app_theme.dart';

void main() {
  testWidgets('only the hovered sidebar row is highlighted, and it clears', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: scholarisTheme(),
        home: Scaffold(
          body: SizedBox(
            width: 280,
            child: WsSidebar(
              workspaceName: 'Bagwis Science Foundation',
              workspaceCaption: 'Organization Admin',
              sections: const [
                WsNavSection(
                  items: [
                    WsNavItem(id: 0, label: 'Applications', icon: Icons.inbox_outlined),
                    WsNavItem(id: 9, label: 'Intelligence', icon: Icons.auto_awesome_outlined),
                    WsNavItem(id: 6, label: 'Team & access', icon: Icons.people_outline_rounded),
                    WsNavItem(id: 7, label: 'Activity log', icon: Icons.history_rounded),
                  ],
                ),
              ],
              selectedId: 8,
              onSelect: (_) {},
              userName: 'Admin',
              userCaption: 'Organization Admin',
              onSignOut: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The color actually drawn this frame (the DecoratedBox the
    // AnimatedContainer builds), not the animation's target.
    Color? fill(String label) {
      final container = find.ancestor(
        of: find.text(label),
        matching: find.byType(AnimatedContainer),
      ).first;
      final box = tester.widget<DecoratedBox>(
        find.descendant(of: container, matching: find.byType(DecoratedBox)).first,
      );
      return (box.decoration as BoxDecoration).color;
    }

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);

    // Sweep down the rows, like the screenshot.
    for (final label in ['Applications', 'Intelligence', 'Team & access']) {
      await mouse.moveTo(tester.getCenter(find.text(label)));
      await tester.pumpAndSettle();
    }
    expect(fill('Team & access')!.a, greaterThan(0)); // the hovered row
    for (final label in ['Applications', 'Intelligence', 'Activity log']) {
      expect(fill(label)!.a, 0, reason: '$label should not stay highlighted');
    }

    // Leave the sidebar: nothing stays gray.
    await mouse.moveTo(const Offset(900, 400));
    await tester.pumpAndSettle();
    expect(fill('Team & access')!.a, 0);

    // Hover in is instant: fully highlighted on the very next frame.
    await mouse.moveTo(tester.getCenter(find.text('Intelligence')));
    await tester.pump();
    final full = fill('Intelligence')!;
    expect(full.a, greaterThan(0));

    // Hover out fades, and mid-fade the color never darkens: every channel
    // stays at the light gray's value, only the opacity drops.
    await mouse.moveTo(const Offset(900, 400));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final mid = fill('Intelligence')!;
    expect(mid.a, inExclusiveRange(0, full.a));
    expect(mid.r, full.r);
    expect(mid.g, full.g);
    expect(mid.b, full.b);
    await tester.pumpAndSettle();
    expect(fill('Intelligence')!.a, 0);
  });
}
