// QR scanning is visible but not live yet (owner, Nov 10) and shows a
// coming-soon notice instead of the scanner. Document upload is live, but with
// the SCHOLARIS_DOCUMENT_UPLOAD=false kill switch it shows the same notice.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/features/applications/presentation/widgets/document_upload_sheet.dart';
import 'package:scholaris/dev/provider_preview/fake_application_data_source.dart';
import 'package:scholaris/dev/provider_preview/fake_scholarship_data_source.dart';
import 'package:scholaris/features/applications/repositories/application_repository.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/scholarships/repositories/scholarship_repository.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/features/scholarships/presentation/scholarship_qr_scanner_screen.dart';
import 'package:scholaris/shared/theme/app_theme.dart';

import 'helpers/load_app_fonts.dart';

Widget _host(void Function(BuildContext) onTap) => ProviderScope(
  overrides: [
    // Uploads are on by default since Nov 10; this covers the
    // SCHOLARIS_DOCUMENT_UPLOAD=false kill switch.
    documentUploadLiveProvider.overrideWithValue(false),
    currentUserIdProvider.overrideWith((ref) => 'u'),
    scholarshipRepositoryProvider.overrideWith(
      (ref) => ScholarshipRepository(dataSource: FakeScholarshipDataSource(const [])),
    ),
    applicationRepositoryProvider.overrideWith(
      (ref) => ApplicationRepository(
        dataSource: FakeApplicationDataSource(),
        currentUserId: () => 'u',
      ),
    ),
  ],
  child: MaterialApp(
    theme: scholarisTheme(),
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => onTap(context),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  // Real Inter metrics (what Android shows), not the wide test font.
  setUpAll(loadAppFonts);

  testWidgets('QR scan shows coming soon instead of the camera', (tester) async {
    await tester.pumpWidget(_host(ScholarshipQrScannerScreen.show));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Coming soon'), findsOneWidget);
    expect(find.text('QR scanning is on the way'), findsOneWidget);
    expect(find.byType(ScholarshipQrScannerScreen), findsNothing);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    expect(find.text('Coming soon'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('upload sheet lists documents; choosing a file is coming soon', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host((c) => showDocumentUploadSheet(c)));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    // The document types stay visible.
    expect(find.text('Academic Transcript'), findsOneWidget);
    expect(find.textContaining('Uploading opens soon'), findsOneWidget);

    final pick = find.text('Tap to select document file');
    await tester.ensureVisible(pick);
    await tester.tap(pick);
    await tester.pumpAndSettle();
    expect(find.text('Document upload is on the way'), findsOneWidget);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();

    final upload = find.text('Upload Document');
    await tester.ensureVisible(upload);
    await tester.tap(upload);
    await tester.pumpAndSettle();
    expect(find.text('Document upload is on the way'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
