// QR scanning and document upload are both live since Nov 10. QR: the
// scanner opens and reads only Scholaris scholarship codes. Upload: with the
// SCHOLARIS_DOCUMENT_UPLOAD=false kill switch it shows a coming-soon notice.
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

  testWidgets('QR scan opens the scanner now that it is live', (tester) async {
    expect(kQrScanLive, isTrue);
    await tester.pumpWidget(_host(ScholarshipQrScannerScreen.show));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('QR scanning is on the way'), findsNothing);
    expect(find.byType(ScholarshipQrScannerScreen), findsOneWidget);
    // Manual entry is always offered. (The denied-camera screen needs a real
    // camera and is checked on a phone.)
    expect(find.text('Enter code or link'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('scholarshipIdFromCode', () {
    const id = '3f2b8c1e-9a4d-4e6f-8b2a-1c3d5e7f9a0b';
    test('reads provider QR codes and links', () {
      expect(scholarshipIdFromCode('scholaris://scholarships/$id'), id);
      expect(scholarshipIdFromCode('scholaris://scholarship/$id'), id);
      expect(scholarshipIdFromCode('  scholaris://scholarships/$id/ '), id);
      expect(
        scholarshipIdFromCode('https://example.org/scholarship/$id?apply=1'),
        id,
      );
      expect(scholarshipIdFromCode(id.toUpperCase()), id);
    });
    test('rejects codes that are not Scholaris scholarships', () {
      expect(scholarshipIdFromCode(''), isNull);
      expect(scholarshipIdFromCode('hello'), isNull);
      expect(scholarshipIdFromCode('WIFI:S:Cafe;T:WPA;P:secret;;'), isNull);
      expect(scholarshipIdFromCode('https://example.org/menu'), isNull);
      expect(scholarshipIdFromCode('scholaris://scholarships/'), isNull);
      expect(scholarshipIdFromCode('scholaris://applications/$id'), isNull);
      expect(scholarshipIdFromCode('scholaris://scholarships/../x'), isNull);
    });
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
