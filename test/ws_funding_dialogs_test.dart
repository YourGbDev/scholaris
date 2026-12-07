// Funding dialogs must stay honest (Audit 1 I12c): providers cannot award a
// grant or record a disbursement (platform-admin only, migrations 0025/0051),
// so the award dialog reports status instead of writing, names no fictional
// signatory, and the ledger only says "Released" for awarded records.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:scholaris/features/applications/models/application.dart';
import 'package:scholaris/features/profile/models/applicant_profile.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_funding_dialogs.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_funding_table.dart';

FundingRecord _record(ApplicationStatus status) => FundingRecord(
  app: Application(
    id: 'app-12345678',
    userId: 'user-87654321',
    scholarshipId: 'sch-1',
    status: status,
  ),
  profile: const ApplicantProfile(
    id: 'user-87654321',
    fullName: 'Lea Bautista',
    school: '',
    course: '',
    gpa: 0,
    yearLevel: 1,
    region: 'NCR',
    setupComplete: true,
  ),
  scholarship: null,
);

Future<void> _open(
  WidgetTester tester,
  void Function(BuildContext context) show,
) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => show(context),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('award dialog reports status and offers no release write', (
    tester,
  ) async {
    await _open(
      tester,
      (context) => showFundingAuthorizeDialog(
        context,
        record: _record(ApplicationStatus.approved),
        trancheAmount: 25000,
      ),
    );

    expect(find.text('Award and release status'), findsOneWidget);
    expect(find.text('Approved • awaiting platform award'), findsOneWidget);
    expect(find.textContaining('platform administrator'), findsWidgets);
    // Real profile gaps are stated, not filled with invented institutions.
    expect(
      find.text('School not provided (Course not provided)'),
      findsOneWidget,
    );
    expect(find.text('Program unavailable'), findsOneWidget);
    // No fictional signatory, agency, or write action.
    expect(find.textContaining('Maria Santos'), findsNothing);
    expect(find.textContaining('DOST'), findsNothing);
    expect(find.textContaining('Confirm authorization'), findsNothing);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Award and release status'), findsNothing);
  });

  testWidgets('ledger marks a tranche released only for awarded records', (
    tester,
  ) async {
    await _open(
      tester,
      (context) => showFundingLedgerDialog(
        context,
        record: _record(ApplicationStatus.approved),
        trancheAmount: 25000,
        onPrint: () {},
      ),
    );
    expect(find.textContaining('Awaiting platform award'), findsOneWidget);
    expect(find.text('Not yet recorded'), findsOneWidget);
    expect(find.textContaining('• Released'), findsNothing);
    await tester.tap(find.text('Close ledger'));
    await tester.pumpAndSettle();

    await _open(
      tester,
      (context) => showFundingLedgerDialog(
        context,
        record: _record(ApplicationStatus.awarded),
        trancheAmount: 25000,
        onPrint: () {},
      ),
    );
    expect(find.textContaining('• Released'), findsOneWidget);
    expect(find.text('Not yet recorded'), findsNothing);
  });
}
