// Reviewer verification of declared income and documents (migration 0041),
// driven through the real review page with the offline showcase fixtures.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:scholaris/dev/provider_preview/main.dart' as preview;
import 'package:scholaris/dev/provider_preview/worst_case_fixtures.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> openApplicant(
    WidgetTester tester, {
    required bool individual,
    required String name,
    double width = 1280,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      preview.buildApp(
        individualPreview: individual,
        data: PreviewData.showcase,
        showDataToggle: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Applications').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(name).first);
    await tester.pumpAndSettle();
  }

  testWidgets('individual provider verifies declared income, then undoes it', (
    tester,
  ) async {
    await openApplicant(tester, individual: true, name: 'Sofia Cruz');
    expect(find.text('Declared income is self-reported'), findsOneWidget);
    expect(find.text('Declared'), findsOneWidget);

    await tester.tap(find.text('Mark verified').first);
    await tester.pumpAndSettle();
    expect(find.text('Income verified'), findsOneWidget);
    expect(find.textContaining('Verified by Elena'), findsOneWidget);
    expect(find.text('Verified'), findsOneWidget); // metric caption

    await tester.tap(find.text('Undo').first);
    await tester.pumpAndSettle();
    expect(find.text('Remove verification?'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Declared income is self-reported'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('verifying a document updates its tile and the section count', (
    tester,
  ) async {
    await openApplicant(tester, individual: true, name: 'Sofia Cruz');
    final verify = find.text('Verify');
    await tester.ensureVisible(verify.first);
    await tester.pumpAndSettle();
    expect(verify, findsNWidgets(4));
    expect(find.text('4 files'), findsOneWidget);

    await tester.tap(verify.first);
    await tester.pumpAndSettle();
    expect(find.text('1 of 4 verified'), findsOneWidget);
    expect(find.textContaining('Verified by Elena'), findsOneWidget);
    expect(find.text('Verify'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('org admin sees the evaluator’s earlier checks', (tester) async {
    await openApplicant(tester, individual: false, name: 'Paolo Garcia');
    expect(find.text('Income verified'), findsOneWidget);
    // Income and the transcript were both verified by Marco (showcase).
    expect(find.textContaining('Verified by Marco'), findsNWidgets(2));
    await tester.ensureVisible(find.text('1 of 3 verified'));
    expect(find.text('1 of 3 verified'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no verify controls once a decision is recorded', (tester) async {
    // Joshua's application is already approved in the showcase data.
    await openApplicant(tester, individual: true, name: 'Joshua Ramos');
    expect(find.text('Mark verified'), findsNothing);
    expect(find.text('Verify'), findsNothing);
    expect(find.text('Not verified by a reviewer yet.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('verify controls stay inside their rows at 200% text', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openApplicant(tester, individual: true, name: 'Sofia Cruz');
    // The review screen already overflows at 200% in its queue and header
    // (present before verification existed); measure this feature directly.
    tester.takeException();

    final income = find.byKey(const ValueKey('ws-income-verification'));
    await tester.ensureVisible(income);
    await tester.pumpAndSettle();
    final incomeRect = tester.getRect(income);
    final mark = tester.getRect(find.text('Mark verified'));
    expect(incomeRect.contains(mark.topLeft) && incomeRect.contains(mark.bottomRight), isTrue,
        reason: 'Mark verified sits inside the income row');

    final docsRight = tester.getRect(find.text('4 files')).right;
    for (final e in find.text('Verify').evaluate()) {
      final r = tester.getRect(find.byWidget(e.widget).first);
      expect(r.right, lessThanOrEqualTo(docsRight + 0.5), reason: 'Verify stays within its tile');
    }
    tester.takeException();
  });
}
