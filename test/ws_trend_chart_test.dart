import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_format.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_trend_chart.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('wsWeeklySeries', () {
    // Wednesday, Nov 11 2026: the current week began Monday, Nov 9.
    final now = DateTime(2026, 11, 11, 10);

    test('returns 12 complete Monday weeks, oldest first', () {
      final s = wsWeeklySeries(const [], now: now);
      expect(s.weeks, hasLength(12));
      expect(s.weeks.first.weekStart, DateTime(2026, 8, 17));
      expect(s.weeks.last.weekStart, DateTime(2026, 11, 2));
      expect(s.weeks.every((w) => w.weekStart.weekday == DateTime.monday), isTrue);
      expect(s.isEmpty, isTrue);
    });

    test('bins on week boundaries and keeps the unfinished week separate', () {
      final s = wsWeeklySeries([
        DateTime(2026, 11, 9), // Monday 00:00 → this week
        DateTime(2026, 11, 10, 15), // this week
        DateTime(2026, 11, 8, 23, 59), // Sunday → last complete week
        DateTime(2026, 11, 2), // Monday → last complete week
        DateTime(2026, 11, 1, 23), // Sunday → the week before
        DateTime(2026, 8, 17), // first day of the window
        DateTime(2026, 8, 16, 23, 59), // just before the window → ignored
        DateTime(2026, 11, 16), // next week → ignored
      ], now: now);
      expect(s.thisWeekSoFar, 2);
      expect(s.weeks.last.count, 2);
      expect(s.weeks[10].count, 1);
      expect(s.weeks.first.count, 1);
      expect(s.total, 4);
    });

    test('reads UTC timestamps in local time', () {
      final local = DateTime(2026, 11, 3, 12);
      final s = wsWeeklySeries([local.toUtc()], now: now);
      expect(s.weeks.last.count, 1);
    });
  });

  group('wsFirstName', () {
    test('addresses people by their given name', () {
      expect(wsFirstName('Elena Reyes'), 'Elena');
      // "Ma." abbreviates Maria and stays with the name it belongs to.
      expect(wsFirstName('Ma. Kristine Joy dela Cruz-Villanueva'), 'Ma. Kristine');
      // Leading titles are skipped, never used as the name.
      expect(wsFirstName('Dr. Jose Rizal'), 'Jose');
      expect(wsFirstName('Engr. Ma. Teresa Santos'), 'Ma. Teresa');
      expect(wsFirstName('Atty Juan Dela Cruz'), 'Juan');
      // A name made of a title alone is shown as given, not emptied.
      expect(wsFirstName('Dr.'), 'Dr.');
      expect(wsFirstName('   '), '');
      // Single and non-Latin names pass through.
      expect(wsFirstName('J'), 'J');
      expect(wsFirstName('🦊 Fox'), '🦊');
    });
  });

  group('wsRollingWeekCounts', () {
    final now = DateTime(2026, 11, 8, 20);

    test('last window is exactly the last 7 days, like the tile caption', () {
      final counts = wsRollingWeekCounts([
        now, // just now → newest window
        now.subtract(const Duration(days: 6, hours: 23)), // newest window
        now.subtract(const Duration(days: 7)), // exactly a week → previous
        now.subtract(const Duration(days: 83)), // oldest window
        now.subtract(const Duration(days: 84)), // outside 12 weeks
        now.add(const Duration(minutes: 1)), // future → ignored
      ], now: now);
      expect(counts, hasLength(12));
      expect(counts.last, 2);
      expect(counts[10], 1);
      expect(counts.first, 1);
      expect(counts.fold<int>(0, (a, b) => a + b), 4);

      // Same rule as the caption: strictly after "a week ago".
      final weekAgo = now.subtract(const Duration(days: 7));
      final caption = [
        now,
        now.subtract(const Duration(days: 6, hours: 23)),
        now.subtract(const Duration(days: 7)),
      ].where((d) => d.isAfter(weekAgo)).length;
      expect(counts.last, caption);
    });
  });

  group('WsSparkline in a stat tile', () {
    testWidgets('renders and reads its series to screen readers', (tester) async {
      final handle = tester.ensureSemantics();
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: EdgeInsets.all(16),
              child: WsMetricStrip(
                metrics: [
                  WsMetric(
                    label: 'Applications received',
                    value: '40',
                    caption: '+5 this week',
                    trend: WsSparkline(values: [1, 3, 2, 4, 6, 5, 3, 2, 4, 5, 0, 5]),
                    trendLabel: 'Applications per week over the last 12 weeks',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(WsSparkline), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Applications received: 40, \\+5 this week\\. Applications per week')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      handle.dispose();
    });
  });

  group('WsTrendCard', () {
    final weeks = wsWeeklySeries(
      [
        for (var w = 1; w <= 12; w++)
          for (var k = 0; k < w; k++)
            DateTime(2026, 11, 2).subtract(Duration(days: 7 * (12 - w))),
        DateTime(2026, 11, 10),
      ],
      now: DateTime(2026, 11, 11, 10),
    );

    Future<void> pumpCard(
      WidgetTester tester, {
      required double width,
      double textScale = 1,
      WsWeeklySeries? series,
    }) async {
      tester.view.physicalSize = Size(width, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 1600),
              textScaler: TextScaler.linear(textScale),
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: WsTrendCard(
                  title: 'Applications submitted',
                  series: series ?? weeks,
                  unit: 'application',
                  unitPlural: 'applications',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final width in [320.0, 390.0, 1280.0]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('renders cleanly at ${width}px, text ×$scale', (tester) async {
          await pumpCard(tester, width: width, textScale: scale);
          expect(tester.takeException(), isNull);
          expect(find.text('Applications submitted'), findsOneWidget);
          expect(find.textContaining('78 in the last 12 weeks'), findsOneWidget);
        });
      }
    }

    testWidgets('table view lists every week, newest first', (tester) async {
      await pumpCard(tester, width: 390);
      await tester.tap(find.text('Table'));
      await tester.pumpAndSettle();
      expect(find.text('This week so far'), findsOneWidget);
      expect(find.text('Week of Nov 2'), findsOneWidget);
      expect(find.text('Week of Aug 17'), findsOneWidget);
      final newest = tester.getTopLeft(find.text('Week of Nov 2')).dy;
      final oldest = tester.getTopLeft(find.text('Week of Aug 17')).dy;
      expect(newest, lessThan(oldest));
      expect(tester.takeException(), isNull);
    });

    testWidgets('hover shows the nearest week and its count', (tester) async {
      await pumpCard(tester, width: 1280);
      final chart = find.byType(WsTrendChart);
      final box = tester.getRect(chart);
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(Offset(box.right - 40, box.center.dy));
      await tester.pumpAndSettle();
      expect(find.text('Week of Nov 2'), findsOneWidget);
      expect(find.text('12 applications'), findsOneWidget);
    });

    testWidgets('quiet state says so instead of drawing nothing', (tester) async {
      await pumpCard(
        tester,
        width: 390,
        series: wsWeeklySeries(const [], now: DateTime(2026, 11, 11)),
      );
      expect(find.text('None in the last 12 weeks'), findsOneWidget);
      expect(find.text('No applications in these weeks'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('screen readers get a summary of the trend', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpCard(tester, width: 1280);
      expect(
        find.bySemanticsLabel(RegExp(r'Total 78\. Highest 12 in the week of Nov 2')),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  group('WsMetricStrip', () {
    const metrics = [
      WsMetric(label: 'Registered users', value: '6', caption: 'Platform accounts'),
      WsMetric(label: 'Listed scholarships', value: '2', caption: 'Includes closed listings'),
      WsMetric(label: 'Applications', value: '4', caption: 'Across all programs'),
      WsMetric(label: 'Declared award value', value: '₱100,000', caption: 'Sum of listed amounts'),
    ];

    Future<List<double>> tileLefts(WidgetTester tester, double width, double scale) async {
      tester.view.physicalSize = Size(width, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 2000),
              textScaler: TextScaler.linear(scale),
            ),
            child: const Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: WsMetricStrip(metrics: metrics),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      return [
        for (final m in metrics) tester.getTopLeft(find.text(m.label)).dx,
      ];
    }

    testWidgets('desktop keeps all four across', (tester) async {
      final lefts = await tileLefts(tester, 1280, 1);
      expect(lefts.toSet(), hasLength(4));
    });

    // The test font draws every glyph as a full-width box, so text measures
    // wider than real Inter; 560px is narrow enough to rule out four across
    // and wide enough for a 2×2 grid under either font.
    testWidgets('narrow widths use a 2×2 grid when everything fits', (tester) async {
      final lefts = await tileLefts(tester, 560, 1);
      expect(lefts.toSet(), hasLength(2));
    });

    testWidgets('enlarged text falls back to one column instead of breaking words', (tester) async {
      final lefts = await tileLefts(tester, 390, 2);
      expect(lefts.toSet(), hasLength(1));
    });
  });
}
