import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:scholaris/features/applications/models/application.dart';
import 'package:scholaris/features/provider/presentation/org/org_review_analytics_tab.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('Reports trend follows the Program and Submitted filters', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final now = DateTime.now();
    // 8 days ago is always inside the last 4 complete weeks; 50 days ago is
    // inside the last 12 but never inside the last 4.
    final recent = now.subtract(const Duration(days: 8));
    final older = now.subtract(const Duration(days: 50));
    final programs = [
      Scholarship(
        id: 'a',
        title: 'Alpha Grant',
        minGpa: 2,
        deadline: now.add(const Duration(days: 30)),
        amount: 10000,
      ),
      Scholarship(
        id: 'b',
        title: 'Beta Grant',
        minGpa: 2,
        deadline: now.add(const Duration(days: 30)),
        amount: 10000,
      ),
    ];
    final apps = [
      Application(id: '1', userId: 's1', scholarshipId: 'a', status: ApplicationStatus.submitted, appliedAt: recent),
      Application(id: '2', userId: 's2', scholarshipId: 'a', status: ApplicationStatus.submitted, appliedAt: recent),
      Application(id: '3', userId: 's3', scholarshipId: 'b', status: ApplicationStatus.submitted, appliedAt: older),
      // Drafts were never submitted, so they never count.
      Application(id: '4', userId: 's4', scholarshipId: 'b', status: ApplicationStatus.draft, appliedAt: recent),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReviewAnalyticsPanel(applications: apps, scholarships: programs),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Weekly · last 12 complete weeks'), findsOneWidget);
    expect(find.text('3 in the last 12 weeks · 0 so far this week'), findsOneWidget);

    // Submitted: Last 30 days → a 4-week trend.
    await tester.tap(find.text('All time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Last 30 days').last);
    await tester.pumpAndSettle();
    expect(find.text('Weekly · last 4 complete weeks'), findsOneWidget);
    expect(find.text('2 in the last 4 weeks · 0 so far this week'), findsOneWidget);

    // Program: Beta Grant → only its application (older than 4 weeks).
    await tester.tap(find.text('All programs'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Beta Grant').last);
    await tester.pumpAndSettle();
    expect(find.text('None in the last 4 weeks'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
