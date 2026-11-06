import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:scholaris/dev/provider_preview/main.dart' as preview;
import 'package:scholaris/features/provider/repositories/support_repository.dart';

Finder fieldFor(String label) => find.descendant(
  of: find.ancestor(of: find.text(label), matching: find.byType(Column)).first,
  matching: find.byType(TextFormField),
);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  for (final width in [360.0, 1280.0]) {
    testWidgets('support budget edit and payout guidance at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(preview.buildApp(individualPreview: true));
      await tester.pumpAndSettle();
      if (width < 900) {
        await tester.tap(find.byTooltip('Open menu'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Budget & support').last);
      await tester.pumpAndSettle();
      expect(find.text('Set aside'), findsOneWidget);
      expect(find.text('₱100,000'), findsWidgets);
      expect(
        find.textContaining('No support has been committed'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Edit budget'));
      await tester.tap(find.text('Edit budget'));
      await tester.pumpAndSettle();
      await tester.enterText(
        fieldFor('Cycle label'),
        'Semester 1',
      );
      await tester.enterText(
        fieldFor('Amount in pesos'),
        '120000.50',
      );
      await tester.tap(find.text('Save record'));
      await tester.pumpAndSettle();
      expect(find.text('₱120,000.50'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'sent payment does not become student-confirmed in provider workspace',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(preview.buildApp(individualPreview: true));
      await tester.pumpAndSettle();
      final scope = ProviderScope.containerOf(
        tester.element(find.byType(Navigator).first),
      );
      final repo = scope.read(supportRepositoryProvider);
      // Drive the actual review flow so the approved student appears in the ledger.
      await tester.tap(find.text('Applications').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sofia Cruz'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Approve').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Approve application'));
      await tester.pumpAndSettle();
      expect(find.textContaining('This approval commits'), findsOneWidget);
      await tester.tap(find.text('Approve').last);
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      await repo.recordPayment('app-1', 1000000, 'gcash', 'TEST-001');
      await repo.schedule('app-1', DateTime(2026, 11, 1));
      scope.invalidate(supportLedgerProvider);
      if (find.text('Budget & support').evaluate().isEmpty) {
        // The review page is full-width; return to the workspace via the breadcrumb.
        await tester.tap(find.text('Applications').first);
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text('Budget & support').first);
      await tester.pumpAndSettle();
      expect(find.text('Awaiting student confirmation'), findsOneWidget);
      expect(find.text('Student confirmed receipt'), findsNothing);
      expect(find.textContaining('Recorded sent:'), findsOneWidget);
      await tester.ensureVisible(find.text('Clear planned date'));
      await tester.tap(find.text('Clear planned date'));
      await tester.pumpAndSettle();
      expect((await repo.load()).commitment('app-1')!['next_due_on'], isNull);
      await tester.ensureVisible(find.text('Record payment sent'));
      await tester.tap(find.text('Record payment sent'));
      await tester.pumpAndSettle();
      await tester.enterText(
        fieldFor('Amount in pesos'),
        '999999',
      );
      await tester.tap(find.text('Confirm record'));
      await tester.pumpAndSettle();
      expect(find.text('Amount exceeds remaining support'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await repo.recordPayment('app-1', 4000000, 'bank', 'TEST-002');
      await repo.schedule('app-1', DateTime(2026, 11, 1));
      scope.invalidate(supportLedgerProvider);
      await tester.pumpAndSettle();
      expect(find.textContaining('Support fully marked sent'), findsOneWidget);
      expect(find.textContaining('Planned payment date:'), findsNothing);
    },
  );
}
