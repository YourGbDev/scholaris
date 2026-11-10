// Student Vault v1: repository, the under-18 income-proof rule, the
// attach-copies behaviour, photo preparation, and a guard on migration 0044.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:scholaris/features/vault/models/vault_document.dart';
import 'package:scholaris/features/vault/repositories/vault_repository.dart';
import 'package:scholaris/features/vault/services/vault_rules.dart';

import 'helpers/fake_vault_data_source.dart';

const _uid = 'user-1';

PreparedVaultFile _pdf([int size = 2048]) => PreparedVaultFile(
      bytes: Uint8List.fromList(List.filled(size, 7)),
      mime: 'application/pdf',
    );

void main() {
  late FakeVaultDataSource source;
  late VaultRepository repo;
  var ids = 0;

  setUp(() {
    source = FakeVaultDataSource(actingUserId: _uid);
    ids = 0;
    repo = VaultRepository(
      source,
      newId: () => '00000000-0000-4000-8000-${(++ids).toString().padLeft(12, '0')}',
      now: () => DateTime(2026, 11, 10),
    );
  });

  group('save, list, rename, delete', () {
    test('writes the row first, then the object at <user>/<uuid>.<ext>',
        () async {
      final doc = await repo.save(
        userId: _uid,
        kind: VaultDocumentKind.reportCard,
        label: '  Grade 12   report card ',
        file: _pdf(),
      );
      expect(source.calls, ['insertRow', 'upload']);
      expect(doc.label, 'Grade 12 report card');
      expect(doc.storagePath,
          '$_uid/00000000-0000-4000-8000-000000000001.pdf');
      expect(source.vaultObjects.keys, [doc.storagePath]);
      expect(source.rows.single['kind'], 'report_card');
      expect(source.rows.single['size_bytes'], 2048);

      final listed = await repo.list(_uid);
      expect(listed.map((d) => d.id), [doc.id]);
    });

    test('rejects an empty name and files over 5 MB before any write',
        () async {
      await expectLater(
        repo.save(
          userId: _uid,
          kind: VaultDocumentKind.other,
          label: '   ',
          file: _pdf(),
        ),
        throwsA(isA<VaultException>()),
      );
      await expectLater(
        repo.save(
          userId: _uid,
          kind: VaultDocumentKind.other,
          label: 'Big scan',
          file: _pdf(kVaultMaxBytes + 1),
        ),
        throwsA(isA<VaultException>()),
      );
      expect(source.calls, isEmpty);
    });

    test('a failed upload soft-deletes the new row', () async {
      source.failNextUpload = true;
      await expectLater(
        repo.save(
          userId: _uid,
          kind: VaultDocumentKind.coe,
          label: 'COE',
          file: _pdf(),
        ),
        throwsA(isA<StateError>()),
      );
      expect(source.calls, ['insertRow', 'upload', 'softDelete']);
      expect(source.rows.single['deleted_at'], isNotNull);
      expect(await repo.list(_uid), isEmpty);
    });

    test('rename trims; delete soft-deletes and removes the Vault object',
        () async {
      final doc = await repo.save(
        userId: _uid,
        kind: VaultDocumentKind.id,
        label: 'ID',
        file: _pdf(),
      );
      final renamed = await repo.rename(doc, '  School ID 2026 ');
      expect(renamed.label, 'School ID 2026');
      expect(source.rows.single['label'], 'School ID 2026');

      await repo.delete(renamed);
      expect(source.rows.single['deleted_at'], isNotNull);
      expect(source.vaultObjects, isEmpty);
      expect(await repo.list(_uid), isEmpty);
    });

    test('the storage policy refuses an object with no live row', () async {
      await expectLater(
        source.uploadObject(
          '$_uid/00000000-0000-4000-8000-000000000099.pdf',
          Uint8List(10),
          'application/pdf',
        ),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('under-18 income proof needs guardian consent', () {
    final today = DateTime(2026, 11, 10);

    test('isUnder18 matches the 0042 rule at the birthday boundary', () {
      expect(isUnder18(DateTime(2008, 11, 10), today), isFalse); // turns 18
      expect(isUnder18(DateTime(2008, 11, 11), today), isTrue); // tomorrow
      expect(isUnder18(DateTime(2000, 1, 1), today), isFalse);
      expect(isUnder18(null, today), isFalse); // unknown is not a minor
    });

    test('blocked only for a minor without recorded consent', () {
      final minor = DateTime(2010, 3, 1);
      expect(
        incomeProofNeedsGuardianConsent(
            birthDate: minor, guardianConsentAt: null, today: today),
        isTrue,
      );
      expect(
        incomeProofNeedsGuardianConsent(
            birthDate: minor, guardianConsentAt: today, today: today),
        isFalse,
      );
      expect(
        incomeProofNeedsGuardianConsent(
            birthDate: DateTime(2001, 3, 1),
            guardianConsentAt: null,
            today: today),
        isFalse,
      );
    });

    test('repository refuses before writing anything', () async {
      await expectLater(
        repo.save(
          userId: _uid,
          kind: VaultDocumentKind.incomeProof,
          label: 'ITR',
          file: _pdf(),
          birthDate: DateTime(2010, 3, 1),
        ),
        throwsA(isA<VaultException>().having(
            (e) => e.message, 'message', kIncomeProofConsentMessage)),
      );
      expect(source.calls, isEmpty);
    });

    test('minors can still save other kinds, and income proof with consent',
        () async {
      final birth = DateTime(2010, 3, 1);
      await repo.save(
        userId: _uid,
        kind: VaultDocumentKind.reportCard,
        label: 'Report card',
        file: _pdf(),
        birthDate: birth,
      );
      await repo.save(
        userId: _uid,
        kind: VaultDocumentKind.incomeProof,
        label: 'ITR',
        file: _pdf(),
        birthDate: birth,
        guardianConsentAt: DateTime(2026, 11, 1),
      );
      expect(source.vaultObjects, hasLength(2));
    });

    test('server trigger still blocks a client that skips the check, and no '
        'object is stored', () async {
      final now = DateTime.now();
      source.profiles[_uid] = (
        birthDate: DateTime(now.year - 15, 1, 1),
        consentAt: null,
      );
      await expectLater(
        repo.save(
          userId: _uid,
          kind: VaultDocumentKind.incomeProof,
          label: 'ITR',
          file: _pdf(),
          // birthDate omitted: the client mirror cannot see the age.
        ),
        throwsA(isA<StateError>()),
      );
      expect(source.calls, ['insertRow']);
      expect(source.rows, isEmpty);
      expect(source.vaultObjects, isEmpty);
    });
  });

  group('attach copies into application_documents', () {
    setUp(() => source.applicationOwners['app-1'] = _uid);

    test('copies the object under the application folder and records it',
        () async {
      final doc = await repo.save(
        userId: _uid,
        kind: VaultDocumentKind.coe,
        label: 'COE 1st sem',
        file: _pdf(),
      );
      final attached = await repo.attachToApplication(
        doc: doc,
        applicationId: 'app-1',
      );
      expect(source.calls.sublist(2), ['copy', 'insertApplicationDocument']);
      expect(attached.applicationId, 'app-1');
      expect(attached.documentType, 'enrollment_certificate');
      expect(attached.fileName, 'COE 1st sem.pdf');
      expect(attached.filePath, startsWith('app-1/vault-'));
      expect(attached.filePath, endsWith('/COE_1st_sem.pdf'));
      expect(attached.filePath, isNot(doc.storagePath));
      expect(source.applicationObjects[attached.filePath],
          source.vaultObjects[doc.storagePath]);
    });

    test('deleting or renaming the Vault file never changes the copy',
        () async {
      final doc = await repo.save(
        userId: _uid,
        kind: VaultDocumentKind.transcript,
        label: 'TOR',
        file: _pdf(),
      );
      final attached = await repo.attachToApplication(
        doc: doc,
        applicationId: 'app-1',
        documentType: 'transcript',
      );
      final copy = source.applicationObjects[attached.filePath];
      final renamed = await repo.rename(doc, 'Old TOR');
      await repo.delete(renamed);

      expect(source.vaultObjects, isEmpty);
      expect(source.applicationObjects[attached.filePath], same(copy));
      expect(source.applicationDocuments.single['file_name'], 'TOR.pdf');
      expect(source.applicationDocuments.single['file_path'],
          attached.filePath);
    });

    test('cannot attach to someone else\'s application', () async {
      source.applicationOwners['app-2'] = 'user-2';
      final doc = await repo.save(
        userId: _uid,
        kind: VaultDocumentKind.other,
        label: 'Letter',
        file: _pdf(),
      );
      await expectLater(
        repo.attachToApplication(doc: doc, applicationId: 'app-2'),
        throwsA(isA<StateError>()),
      );
      expect(source.applicationObjects, isEmpty);
      expect(source.applicationDocuments, isEmpty);
    });

    test('a failed record removes the copied object', () async {
      final doc = await repo.save(
        userId: _uid,
        kind: VaultDocumentKind.other,
        label: 'Letter',
        file: _pdf(),
      );
      source.failNextApplicationInsert = true;
      await expectLater(
        repo.attachToApplication(doc: doc, applicationId: 'app-1'),
        throwsA(isA<StateError>()),
      );
      expect(source.applicationObjects, isEmpty);
      expect(source.vaultObjects, hasLength(1));
    });

    test('kinds map to existing application document types', () {
      const allowed = {
        'transcript',
        'certificate_of_indigency',
        'certificate_of_grades',
        'recommendation_letter',
        'enrollment_certificate',
        'id_document',
        'other',
      };
      for (final kind in VaultDocumentKind.values) {
        expect(allowed, contains(kind.applicationDocumentType));
      }
    });
  });

  group('file preparation', () {
    test('only PDF, JPG, PNG and HEIC are accepted', () async {
      expect(vaultMimeForFileName('a.PDF'), 'application/pdf');
      expect(vaultMimeForFileName('a.jpeg'), 'image/jpeg');
      expect(vaultMimeForFileName('a.heic'), 'image/heic');
      expect(vaultMimeForFileName('a.docx'), isNull);
      await expectLater(
        prepareVaultFile(bytes: Uint8List(10), fileName: 'essay.docx'),
        throwsA(isA<VaultException>()),
      );
    });

    test('PDFs over 5 MB are refused; PDFs are not altered', () async {
      await expectLater(
        prepareVaultFile(
          bytes: Uint8List(kVaultMaxBytes + 1),
          fileName: 'scan.pdf',
        ),
        throwsA(isA<VaultException>()),
      );
      final small = Uint8List.fromList(List.filled(100, 1));
      final prepared = await prepareVaultFile(bytes: small, fileName: 'a.pdf');
      expect(prepared.bytes, same(small));
      expect(prepared.extension, 'pdf');
    });

    test('a large photo is resized to 2000 px and saved as JPEG', () {
      // Photo-like noise: a solid colour PNG would already be tiny.
      final big = img.Image(width: 3000, height: 1200);
      var seed = 7;
      for (final p in big) {
        seed = (seed * 1103515245 + 12345) & 0x7fffffff;
        p
          ..r = seed & 0xff
          ..g = (seed >> 8) & 0xff
          ..b = (seed >> 16) & 0xff;
      }
      final png = Uint8List.fromList(img.encodePng(big));
      final out = compressVaultPhoto(png);
      expect(out, isNotNull);
      final decoded = img.decodeJpg(out!)!;
      expect(decoded.width, kVaultPhotoMaxEdge);
      expect(decoded.height, 800);
      expect(out.length, lessThan(png.length));
    });

    test('a small photo is kept as it is', () {
      final small = img.Image(width: 400, height: 300);
      final jpg = Uint8List.fromList(img.encodeJpg(small));
      expect(compressVaultPhoto(jpg), isNull);
    });

    test('an unreadable photo gives a friendly error', () {
      expect(
        () => compressVaultPhoto(Uint8List.fromList([1, 2, 3])),
        throwsA(isA<VaultException>()),
      );
    });

    test('generated object names are version-4 UUIDs', () {
      final re = RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
      for (var i = 0; i < 50; i++) {
        expect(generateVaultUuid(), matches(re));
      }
    });
  });

  group('migration 0044', () {
    final sql = File('supabase/migrations/0044_student_vault.sql')
        .readAsStringSync()
        .toLowerCase();
    final code = sql
        .split('\n')
        .where((l) => !l.trimLeft().startsWith('--'))
        .join('\n');

    test('private bucket with 5 MB cap and the four allowed types', () {
      expect(code, contains("'student_vault', 'student_vault', false, 5242880"));
      for (final mime in kVaultMimeByExtension.values) {
        expect(code, contains("'$mime'"));
      }
      expect(code, contains('size_bytes <= 5242880'));
    });

    test('owner-only, soft-delete, consent rule, no change to application '
        'documents', () {
      expect(code, contains('enable row level security'));
      expect(code, isNot(contains('for delete to authenticated\n  using (user_id')));
      expect(code, contains('revoke delete, truncate on public.student_documents'));
      expect(code, contains("new.kind = 'income_proof'"));
      expect(code, contains('guardian_consent_at'));
      expect(code, contains("interval '18 years'"));
      expect(code, isNot(contains('alter table public.application_documents')));
      expect(code, isNot(contains('on public.application_documents')));
      expect(code, isNot(contains('drop table')));
      expect(code, isNot(contains("bucket_id = 'application_documents'")));
    });
  });
}
