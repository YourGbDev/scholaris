import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:scholaris/dev/provider_preview/main.dart' as preview;
import 'package:scholaris/features/provider/presentation/widgets/provider_overview_panel.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  testWidgets('organization shortcuts open team and activity workflows', (
    tester,
  ) async {
    var destination = '';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProviderOverviewPanel(
            name: 'Bukas Foundation',
            individual: false,
            scholarships: const [],
            applicationCount: 0,
            pendingCount: 0,
            onApplications: () {},
            onScholarships: () {},
            onTeam: () => destination = 'team',
            onActivity: () => destination = 'activity',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Manage reviewers'));
    await tester.tap(find.text('Manage reviewers'));
    expect(destination, 'team');
    await tester.ensureVisible(find.text('View activity'));
    await tester.tap(find.text('View activity'));
    expect(destination, 'activity');
  });
  for (final size in [(320.0, 2.0), (390.0, 1.0), (1280.0, 1.0)]) {
    testWidgets(
      'individual welcome stays separate from review priority at $size',
      (tester) async {
        tester.view.physicalSize = Size(size.$1, 1000);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = size.$2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(preview.buildApp(individualPreview: true));
        await tester.pumpAndSettle();
        final mascot = find.byWidgetPredicate(
          (w) =>
              w is Image &&
              w.image is AssetImage &&
              (w.image as AssetImage).assetName.startsWith(
                'assets/mascots/greetings/',
              ),
        );
        expect(mascot, findsOneWidget);
        expect(
          find.image(
            const AssetImage('assets/images/provider_hero_illustration.png'),
          ),
          findsNothing,
        );
        final greeting = find.byWidgetPredicate(
          (w) =>
              w is Text &&
              RegExp(r'^Good (morning|afternoon|evening), Elena$')
                  .hasMatch(w.data ?? ''),
        );
        expect(greeting, findsOneWidget);
        // The welcome and the review priority are separate blocks.
        expect(find.text('Needs attention'), findsOneWidget);
        expect(
          tester.getRect(greeting).bottom,
          lessThanOrEqualTo(tester.getRect(find.text('Needs attention')).top),
        );
        final review = find.text('Review applications');
        await tester.ensureVisible(review);
        await tester.tap(review);
        await tester.pumpAndSettle();
        expect(find.text('Record a decision'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final width in [360.0, 1280.0]) {
    testWidgets(
      'organization overview has one review priority and responsive workspace at $width',
      (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ProviderOverviewPanel(
                name: 'Bukas Foundation',
                individual: false,
                scholarships: [
                  Scholarship(
                    id: 's',
                    title: 'Community Education Scholarship for Undergraduate Students',
                    minGpa: 2,
                    deadline: DateTime(2099, 12, 31),
                  ),
                ],
                applicationCount: 6,
                pendingCount: 3,
                decidedCount: 2,
                onApplications: () {},
                onScholarships: () {},
                onAnalytics: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('3 applications awaiting review'), findsOneWidget);
        expect(find.text('Upcoming deadlines'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets('provider overview actions and empty state at $width', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(Size(width, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var destination = '';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProviderOverviewPanel(
              name: 'Elena',
              individual: true,
              scholarships: const [],
              applicationCount: 0,
              pendingCount: 0,
              onApplications: () => destination = 'applications',
              onScholarships: () => destination = 'scholarships',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Hi, Elena'), findsOneWidget);
      expect(find.text('Start your first scholarship'), findsOneWidget);
      expect(find.text('Your first opportunity starts here.'), findsOneWidget);
      await tester.ensureVisible(find.text('Manage scholarships'));
      await tester.tap(find.text('Manage scholarships'));
      expect(destination, 'scholarships');
      expect(tester.takeException(), isNull);
    });
  }
}
