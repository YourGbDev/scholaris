import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:scholaris/dev/provider_preview/main.dart' as preview;
import 'package:scholaris/features/admin/presentation/admin_theme.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_tokens.dart';
import 'package:scholaris/features/provider/presentation/org/org_provider_theme.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  for (final individual in [true, false]) {
    testWidgets(
      'provider filters use neutral selected surfaces: individual=$individual',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          preview.buildApp(individualPreview: individual),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Applications').first);
        await tester.pumpAndSettle();

        // Filters are WsSegmented controls, not seeded Material chips.
        expect(find.byType(ChoiceChip), findsNothing);
        expect(find.byType(FilterChip), findsNothing);
        final segmented = find.byWidgetPredicate((w) => w is WsSegmented).first;
        expect(segmented, findsOneWidget);

        // Neutral track.
        final track = tester.widget<Container>(
          find
              .descendant(of: segmented, matching: find.byType(Container))
              .first,
        );
        expect((track.decoration! as BoxDecoration).color, WsColors.n100);

        // Exactly one segment carries the visible selection: a white raised
        // surface (shadow) that is neither pastel nor brand coloured.
        final surfaces = tester
            .widgetList<AnimatedContainer>(
              find.descendant(
                of: segmented,
                matching: find.byType(AnimatedContainer),
              ),
            )
            .map((c) => c.decoration! as BoxDecoration)
            .toList();
        final selected = surfaces.where((d) => d.color == Colors.white);
        expect(selected, hasLength(1));
        expect(selected.single.boxShadow, isNotEmpty);
        // Unselected segments are fully transparent (a clear white, so the
        // selection fade has no dark mid-point).
        expect(
          surfaces.where((d) => d.color != Colors.white).every(
                (d) => d.color != null && d.color!.a == 0,
              ),
          isTrue,
        );
        final selectedSemantics = find.descendant(
          of: segmented,
          matching: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.selected == true,
          ),
        );
        expect(selectedSemantics, findsOneWidget);

        if (individual) {
          final tablePanels = tester
              .widgetList<Container>(
                find.ancestor(
                  of: find.textContaining('GWA 1.30'),
                  matching: find.byType(Container),
                ),
              )
              .where((w) => w.decoration is BoxDecoration);
          expect(
            (tablePanels.first.decoration! as BoxDecoration).color,
            Colors.white,
          );
        }

        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets('support guidance is a neutral content panel', (tester) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(preview.buildApp(individualPreview: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Budget & support').first);
    await tester.pumpAndSettle();
    final panels = tester
        .widgetList<Container>(
          find.ancestor(
            of: find.text('Choose traceable ways to pay'),
            matching: find.byType(Container),
          ),
        )
        .where((w) => w.decoration is BoxDecoration);
    expect((panels.first.decoration! as BoxDecoration).color, Colors.white);
    expect(tester.takeException(), isNull);
  });
  test(
    'admin canvas is white while meaningful status colors remain distinct',
    () {
      expect(kAdminSurface, Colors.white);
      expect(kOrgBadgeRejectedText, isNot(kOrgBadgeApprovedText));
      expect(kOrgBadgePendingText, isNot(kOrgBadgeApprovedText));
      expect(kSeqError, isNot(kAdminBridgeGreen));
    },
  );
}
