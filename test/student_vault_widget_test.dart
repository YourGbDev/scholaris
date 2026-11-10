// Student Vault v1 widgets: the Vault list (rename, delete, add, consent
// notice), the Profile entry, and "Choose from Vault" in the upload sheet,
// including a narrow phone with large text.
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:scholaris/dev/provider_preview/fake_scholarship_data_source.dart';
import 'package:scholaris/features/account/providers/account_provider.dart';
import 'package:scholaris/features/account/repositories/account_repository.dart';
import 'package:scholaris/features/applications/models/application.dart';
import 'package:scholaris/features/applications/models/application_document.dart';
import 'package:scholaris/features/applications/repositories/application_document_repository.dart';
import 'package:scholaris/features/applications/presentation/widgets/document_upload_sheet.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/profile/models/student_profile.dart';
import 'package:scholaris/features/profile/presentation/profile_tab_screen.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/scholarships/repositories/scholarship_repository.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/features/vault/presentation/vault_screen.dart';
import 'package:scholaris/features/vault/repositories/vault_repository.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import 'helpers/fake_account_data_source.dart';
import 'helpers/fake_vault_data_source.dart';
import 'helpers/load_app_fonts.dart';

const _uid = 'user-1';

class _Apps extends ApplicationsNotifier {
  @override
  Future<List<Application>> build() async => const [
        Application(id: 'app-1', userId: _uid, scholarshipId: 'sch-1'),
      ];
}

class _Auth extends AuthSessionNotifier {
  @override
  AuthSession? build() =>
      const AuthSession(userId: _uid, email: 'a@b.com', emailConfirmed: true);
}

StudentProfile _profile({DateTime? birthDate, DateTime? consentAt}) =>
    StudentProfile(
      id: _uid,
      fullName: 'Maria Santos',
      region: 'NCR',
      gpa: 90,
      yearLevel: 12,
      course: 'STEM',
      setupComplete: true,
      birthDate: birthDate,
      guardianConsentAt: consentAt,
    );

Future<void> _seed(FakeVaultDataSource source, String label, String kind) =>
    source.insertDocument({
      'user_id': _uid,
      'kind': kind,
      'label': label,
      'storage_path':
          '$_uid/00000000-0000-4000-8000-00000000000${source.rows.length + 1}.pdf',
      'size_bytes': 245760,
      'mime': 'application/pdf',
    }).then((row) {
      source.vaultObjects[row['storage_path'] as String] =
          Uint8List.fromList([1, 2, 3]);
    });

Widget _host(
  FakeVaultDataSource source,
  Widget child, {
  StudentProfile? profile,
  bool live = true,
  double textScale = 1,
  List<Override> extraOverrides = const [],
}) {
  return ProviderScope(
    overrides: [
      ...extraOverrides,
      authSessionProvider.overrideWith(_Auth.new),
      currentUserIdProvider.overrideWithValue(_uid),
      currentProfileProvider
          .overrideWith((ref) async => profile ?? _profile()),
      vaultDataSourceProvider.overrideWithValue(source),
      documentUploadLiveProvider.overrideWithValue(live),
      applicationsProvider.overrideWith(_Apps.new),
      scholarshipRepositoryProvider.overrideWith(
        (ref) => ScholarshipRepository(
          dataSource: FakeScholarshipDataSource(const []),
        ),
      ),
      accountRepositoryProvider.overrideWithValue(
        AccountRepository(
          dataSource: FakeAccountDataSource(),
          currentUserId: () => _uid,
          currentUserEmail: () => 'a@b.com',
        ),
      ),
    ],
    child: MaterialApp(
      theme: scholarisTheme(),
      builder: (context, w) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: w!,
      ),
      home: child,
    ),
  );
}

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<VaultPickedFile?> _pickPdf() async =>
    (name: 'Grade 12 card.pdf', bytes: Uint8List.fromList(List.filled(900, 3)));

void main() {
  late FakeVaultDataSource source;

  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadAppFonts();
  });

  setUp(() {
    source = FakeVaultDataSource(actingUserId: _uid)
      ..applicationOwners['app-1'] = _uid;
  });

  group('Vault screen', () {
    for (final (name, size, scale) in [
      ('regular phone', const Size(390, 844), 1.0),
      ('narrow phone, large text', const Size(320, 640), 2.0),
    ]) {
      testWidgets('lists saved documents on a $name', (tester) async {
        _size(tester, size);
        await _seed(source, 'Grade 12 report card, 1st and 2nd semester', 'report_card');
        await _seed(source, 'School ID', 'id');
        await tester.pumpWidget(
          _host(source, const VaultScreen(), textScale: scale),
        );
        await tester.pumpAndSettle();

        expect(find.text('Document vault'), findsOneWidget);
        expect(find.text('Grade 12 report card, 1st and 2nd semester'),
            findsOneWidget);
        expect(find.text('School ID'), findsOneWidget);
        expect(find.textContaining('Report card · 240.0 KB · PDF'),
            findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('shows an empty state', (tester) async {
      _size(tester, const Size(390, 844));
      await tester.pumpWidget(_host(source, const VaultScreen()));
      await tester.pumpAndSettle();
      expect(find.textContaining('Your Vault is empty'), findsOneWidget);
    });

    testWidgets('rename and delete from the row menu', (tester) async {
      _size(tester, const Size(390, 844));
      await _seed(source, 'ID', 'id');
      await tester.pumpWidget(_host(source, const VaultScreen()));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Options for ID'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rename'));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('vault-rename-field')), 'School ID 2026');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('School ID 2026'), findsOneWidget);
      expect(source.rows.single['label'], 'School ID 2026');

      await tester.tap(find.byTooltip('Options for School ID 2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Copies already attached'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('vault-delete-confirm')));
      await tester.pumpAndSettle();
      expect(find.text('School ID 2026'), findsNothing);
      expect(source.rows.single['deleted_at'], isNotNull);
      expect(source.vaultObjects, isEmpty);
    });

    testWidgets('adds a document through the save sheet', (tester) async {
      _size(tester, const Size(390, 844));
      await tester.pumpWidget(
        _host(source, const VaultScreen(pickFile: _pickPdf)),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('vault-add-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('vault-kind-report_card')));
      await tester.tap(find.byKey(const ValueKey('vault-choose-file')));
      await tester.pumpAndSettle();
      expect(find.text('Grade 12 card'), findsOneWidget); // default name
      final save = find.byKey(const ValueKey('vault-save-button'));
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(source.rows.single['kind'], 'report_card');
      expect(source.vaultObjects, hasLength(1));
      expect(find.byKey(const ValueKey('vault-save-button')), findsNothing);
      expect(find.text('Grade 12 card'), findsOneWidget); // now in the list
    });

    testWidgets('a minor without consent cannot save proof of income', (
      tester,
    ) async {
      _size(tester, const Size(320, 640));
      final now = DateTime.now();
      await tester.pumpWidget(_host(
        source,
        const VaultScreen(pickFile: _pickPdf),
        profile: _profile(birthDate: DateTime(now.year - 16, 1, 1)),
        textScale: 1.6,
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('vault-add-button')));
      await tester.pumpAndSettle();
      final income = find.byKey(const ValueKey('vault-kind-income_proof'));
      await tester.ensureVisible(income);
      await tester.tap(income);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('vault-consent-notice')), findsOneWidget);

      final choose = find.byKey(const ValueKey('vault-choose-file'));
      await tester.ensureVisible(choose);
      await tester.tap(choose);
      await tester.pumpAndSettle();
      final save = tester.widget<FilledButton>(
          find.byKey(const ValueKey('vault-save-button')));
      expect(save.onPressed, isNull);
      expect(source.calls, ['fetch']); // only the list load; nothing written
      expect(tester.takeException(), isNull);
    });
  });

  group('Profile entry', () {
    testWidgets('shows the Vault card when upload is live and opens it', (
      tester,
    ) async {
      _size(tester, const Size(800, 1400));
      await tester.pumpWidget(_host(source, const ProfileTabScreen()));
      await tester.pumpAndSettle();
      final card = find.byKey(const ValueKey('profile-vault-card'));
      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.byType(VaultScreen), findsOneWidget);
    });

    testWidgets('hides the Vault card while upload is not live', (
      tester,
    ) async {
      _size(tester, const Size(800, 1400));
      await tester.pumpWidget(
        _host(source, const ProfileTabScreen(), live: false),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('profile-vault-card')), findsNothing);
    });
  });

  group('Choose from Vault in the upload sheet', () {
    Widget sheetHost({double textScale = 1}) => _host(
          source,
          Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () => showDocumentUploadSheet(
                    context,
                    preselectedApplicationId: 'app-1',
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
          textScale: textScale,
        );

    for (final (name, size, scale) in [
      ('regular phone', const Size(412, 915), 1.0),
      ('narrow phone, large text', const Size(320, 640), 2.0),
    ]) {
      testWidgets('attaches a copy on a $name', (tester) async {
        _size(tester, size);
        await _seed(source, 'Certificate of enrollment', 'coe');
        await tester.pumpWidget(sheetHost(textScale: scale));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        final choose = find.byKey(const ValueKey('choose-from-vault'));
        await tester.ensureVisible(choose);
        await tester.tap(choose);
        await tester.pumpAndSettle();
        expect(find.text('Choose from Vault'), findsWidgets);
        await tester.tap(find.byKey(const ValueKey('vault-pick-doc-1')));
        await tester.pumpAndSettle();

        expect(find.textContaining('From your Vault'), findsOneWidget);
        final attach = find.text('Attach Document');
        await tester.ensureVisible(attach);
        await tester.tap(attach);
        await tester.pumpAndSettle();

        final row = source.applicationDocuments.single;
        expect(row['application_id'], 'app-1');
        expect(row['document_type'], 'enrollment_certificate');
        expect(row['file_name'], 'Certificate of enrollment.pdf');
        expect(source.applicationObjects.keys.single, startsWith('app-1/'));
        expect(source.vaultObjects, hasLength(1)); // Vault copy untouched
        expect(find.text('Document attached from your Vault.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('empty Vault explains where to add documents', (tester) async {
      _size(tester, const Size(412, 915));
      await tester.pumpWidget(sheetHost());
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final choose = find.byKey(const ValueKey('choose-from-vault'));
      await tester.ensureVisible(choose);
      await tester.tap(choose);
      await tester.pumpAndSettle();
      expect(find.textContaining('Your Vault is empty'), findsOneWidget);
    });

    testWidgets('while upload is not live, Choose from Vault is coming soon',
        (tester) async {
      _size(tester, const Size(412, 915));
      await tester.pumpWidget(_host(
        source,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDocumentUploadSheet(context),
              child: const Text('open'),
            ),
          ),
        ),
        live: false,
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final choose = find.byKey(const ValueKey('choose-from-vault'));
      await tester.ensureVisible(choose);
      await tester.tap(choose);
      await tester.pumpAndSettle();
      expect(find.text('Document upload is on the way'), findsOneWidget);
      expect(source.calls, isEmpty);
    });
  });

  group('Also save to my Vault in the upload sheet', () {
    late _FakeAppDocs appDocs;

    setUp(() => appDocs = _FakeAppDocs());

    Widget uploadHost(
      PlatformFile file, {
      StudentProfile? profile,
      double textScale = 1,
    }) =>
        _host(
          source,
          Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () => showDocumentUploadSheet(
                    context,
                    preselectedApplicationId: 'app-1',
                    pickFile: () async => file,
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
          profile: profile,
          textScale: textScale,
          extraOverrides: [
            applicationDocumentRepositoryProvider.overrideWithValue(appDocs),
          ],
        );

    Future<void> pickAndUpload(WidgetTester tester, {bool turnOff = false})
        async {
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final pick = find.text('Tap to select document file');
      await tester.ensureVisible(pick);
      await tester.tap(pick);
      await tester.pumpAndSettle();
      if (turnOff) {
        final toggle = find.byKey(const ValueKey('save-to-vault-switch'));
        await tester.ensureVisible(toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
      }
      final upload = find.text('Upload Document');
      await tester.ensureVisible(upload);
      await tester.tap(upload);
      await tester.pumpAndSettle();
    }

    for (final (name, size, scale) in [
      ('regular phone', const Size(412, 915), 1.0),
      ('narrow phone, large text', const Size(320, 640), 2.0),
    ]) {
      testWidgets('a direct upload also saves a Vault copy on a $name',
          (tester) async {
        _size(tester, size);
        await tester.pumpWidget(uploadHost(_pdf('Grade 12 transcript.pdf'),
            textScale: scale));
        await pickAndUpload(tester);

        expect(appDocs.uploads.single.fileName, 'Grade 12 transcript.pdf');
        final saved = source.rows.single;
        expect(saved['label'], 'Grade 12 transcript');
        expect(saved['kind'], 'transcript');
        expect(source.vaultObjects, hasLength(1));
        expect(find.text('Document uploaded and saved to your Vault.'),
            findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('turning the switch off uploads to the application only',
        (tester) async {
      _size(tester, const Size(412, 915));
      await tester.pumpWidget(uploadHost(_pdf('Grade 12 transcript.pdf')));
      await pickAndUpload(tester, turnOff: true);

      expect(appDocs.uploads, hasLength(1));
      expect(source.rows, isEmpty);
      expect(find.text('Document uploaded successfully.'), findsOneWidget);
    });

    testWidgets('a Word file explains it cannot be saved to the Vault',
        (tester) async {
      _size(tester, const Size(412, 915));
      await tester.pumpWidget(uploadHost(_pdf('Essay.docx')));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final pick = find.text('Tap to select document file');
      await tester.ensureVisible(pick);
      await tester.tap(pick);
      await tester.pumpAndSettle();

      expect(find.textContaining('Word files can\'t be saved to the Vault'),
          findsOneWidget);
      final toggle = tester.widget<Switch>(
          find.byKey(const ValueKey('save-to-vault-switch')));
      expect(toggle.value, isFalse);
      expect(toggle.onChanged, isNull);

      final upload = find.text('Upload Document');
      await tester.ensureVisible(upload);
      await tester.tap(upload);
      await tester.pumpAndSettle();
      expect(appDocs.uploads, hasLength(1));
      expect(source.rows, isEmpty);
    });

    testWidgets(
        'an under-18 indigency upload reaches the application but not the '
        'Vault without guardian consent', (tester) async {
      _size(tester, const Size(412, 915));
      final now = DateTime.now();
      await tester.pumpWidget(uploadHost(
        _pdf('Indigency.pdf'),
        profile: _profile(birthDate: DateTime(now.year - 16, 1, 1)),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final indigency = find.text('Cert. of Indigency');
      await tester.ensureVisible(indigency);
      await tester.tap(indigency);
      await tester.pumpAndSettle();
      final pick = find.text('Tap to select document file');
      await tester.ensureVisible(pick);
      await tester.tap(pick);
      await tester.pumpAndSettle();
      final upload = find.text('Upload Document');
      await tester.ensureVisible(upload);
      await tester.tap(upload);
      await tester.pumpAndSettle();

      expect(appDocs.uploads.single.documentType, 'certificate_of_indigency');
      expect(source.rows, isEmpty);
      expect(find.textContaining('wasn\'t saved to your Vault'), findsOneWidget);
    });
  });
}

PlatformFile _pdf(String name) {
  final bytes = Uint8List.fromList(List.filled(900, 3));
  return PlatformFile(name: name, size: bytes.length, bytes: bytes);
}

class _FakeAppDocs extends ApplicationDocumentRepository {
  _FakeAppDocs() : super(SupabaseClient('http://localhost', 'test-key'));

  final uploads = <ApplicationDocument>[];

  @override
  Future<List<ApplicationDocument>> fetchForApplication(
          String applicationId) async =>
      uploads.where((d) => d.applicationId == applicationId).toList();

  @override
  Future<ApplicationDocument> uploadAndLinkDocument({
    required String applicationId,
    required String documentType,
    required String fileName,
    required Uint8List fileBytes,
    required String mimeType,
  }) async {
    final doc = ApplicationDocument(
      id: 'doc-${uploads.length + 1}',
      applicationId: applicationId,
      documentType: documentType,
      fileName: fileName,
      filePath: '$applicationId/doc/$fileName',
      fileSizeBytes: fileBytes.length,
      mimeType: mimeType,
      uploadedAt: DateTime(2026, 11, 10),
    );
    uploads.add(doc);
    return doc;
  }
}
