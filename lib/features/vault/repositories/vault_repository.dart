// lib/features/vault/repositories/vault_repository.dart
//
// Student Vault storage (migration 0044). Files live in the private
// `student_vault` bucket at <user_id>/<uuid>.<ext> with a row in
// public.student_documents. Attaching a file to an application COPIES it into
// the private `application_documents` bucket and creates the normal
// application_documents row, so provider access stays exactly as before and
// later Vault changes never alter a submitted application.

import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../applications/models/application_document.dart';
import '../models/vault_document.dart';
import '../services/vault_rules.dart';

const String kVaultBucket = 'student_vault';
const String kApplicationDocumentsBucket = 'application_documents';

/// The Supabase calls the Vault needs, behind an interface so tests can run
/// the repository without a network client.
abstract class VaultDataSource {
  Future<List<Map<String, dynamic>>> fetchDocuments(String userId);
  Future<Map<String, dynamic>> insertDocument(Map<String, dynamic> row);
  Future<void> updateLabel(String id, String label);
  Future<void> softDelete(String id);

  Future<void> uploadObject(String path, Uint8List bytes, String mime);
  Future<void> removeObject(String bucket, String path);

  /// Server-side copy from the Vault bucket into application_documents.
  Future<void> copyToApplicationBucket(String fromPath, String toPath);
  Future<Map<String, dynamic>> insertApplicationDocument(
    Map<String, dynamic> row,
  );

  Future<String?> signedUrl(String path, int expiresIn);
}

class SupabaseVaultDataSource implements VaultDataSource {
  SupabaseVaultDataSource(this._client);
  final SupabaseClient _client;

  @override
  Future<List<Map<String, dynamic>>> fetchDocuments(String userId) async {
    final rows = await _client
        .from('student_documents')
        .select()
        .eq('user_id', userId)
        .isFilter('deleted_at', null)
        .order('created_at', ascending: false);
    return [for (final r in rows) Map<String, dynamic>.of(r)];
  }

  @override
  Future<Map<String, dynamic>> insertDocument(Map<String, dynamic> row) =>
      _client.from('student_documents').insert(row).select().single();

  @override
  Future<void> updateLabel(String id, String label) => _client
      .from('student_documents')
      .update({'label': label})
      .eq('id', id)
      .select('id')
      .single();

  @override
  Future<void> softDelete(String id) => _client
      .from('student_documents')
      .update({'deleted_at': DateTime.now().toUtc().toIso8601String()})
      .eq('id', id)
      .select('id')
      .single();

  @override
  Future<void> uploadObject(String path, Uint8List bytes, String mime) =>
      _client.storage.from(kVaultBucket).uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: mime, upsert: false),
          );

  @override
  Future<void> removeObject(String bucket, String path) =>
      _client.storage.from(bucket).remove([path]);

  @override
  Future<void> copyToApplicationBucket(String fromPath, String toPath) =>
      _client.storage.from(kVaultBucket).copy(
            fromPath,
            toPath,
            destinationBucket: kApplicationDocumentsBucket,
          );

  @override
  Future<Map<String, dynamic>> insertApplicationDocument(
    Map<String, dynamic> row,
  ) =>
      _client.from('application_documents').insert(row).select().single();

  @override
  Future<String?> signedUrl(String path, int expiresIn) async {
    try {
      return await _client.storage
          .from(kVaultBucket)
          .createSignedUrl(path, expiresIn);
    } catch (_) {
      return null;
    }
  }
}

final vaultDataSourceProvider = Provider<VaultDataSource>(
  (ref) => SupabaseVaultDataSource(Supabase.instance.client),
);

final vaultRepositoryProvider = Provider<VaultRepository>(
  (ref) => VaultRepository(ref.watch(vaultDataSourceProvider)),
);

/// Random version-4 UUID for object names (no extra package needed).
String generateVaultUuid([Random? random]) {
  final rng = random ?? Random.secure();
  final b = List<int>.generate(16, (_) => rng.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  String hex(int from, int to) => b
      .sublist(from, to)
      .map((x) => x.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
}

String _cleanLabel(String label) =>
    label.trim().replaceAll(RegExp(r'\s+'), ' ');

class VaultRepository {
  VaultRepository(
    this._source, {
    String Function()? newId,
    DateTime Function()? now,
  })  : _newId = newId ?? generateVaultUuid,
        _now = now ?? DateTime.now;

  final VaultDataSource _source;
  final String Function() _newId;
  final DateTime Function() _now;

  Future<List<VaultDocument>> list(String userId) async {
    final rows = await _source.fetchDocuments(userId);
    return [
      for (final r in rows)
        if (r['deleted_at'] == null) VaultDocument.fromJson(r),
    ];
  }

  /// Saves a prepared file. The row is written first: the storage policy only
  /// accepts an object whose live row already exists, so the server checks
  /// (kind, size, type, under-18 consent) run before any bytes are stored.
  /// If the upload then fails the row is soft-deleted again.
  Future<VaultDocument> save({
    required String userId,
    required VaultDocumentKind kind,
    required String label,
    required PreparedVaultFile file,
    DateTime? birthDate,
    DateTime? guardianConsentAt,
  }) async {
    final cleanLabel = _cleanLabel(label);
    if (cleanLabel.isEmpty) {
      throw const VaultException('Give this document a name.');
    }
    if (cleanLabel.length > 120) {
      throw const VaultException('Keep the name under 120 characters.');
    }
    if (file.bytes.length > kVaultMaxBytes) {
      throw const VaultException('Files must be 5 MB or smaller.');
    }
    if (kind == VaultDocumentKind.incomeProof &&
        incomeProofNeedsGuardianConsent(
          birthDate: birthDate,
          guardianConsentAt: guardianConsentAt,
          today: _now(),
        )) {
      throw const VaultException(kIncomeProofConsentMessage);
    }

    final path = '$userId/${_newId()}.${file.extension}';
    final row = await _source.insertDocument({
      'user_id': userId,
      'kind': kind.dbValue,
      'label': cleanLabel,
      'storage_path': path,
      'size_bytes': file.bytes.length,
      'mime': file.mime,
    });
    final doc = VaultDocument.fromJson(row);
    try {
      await _source.uploadObject(path, file.bytes, file.mime);
    } catch (_) {
      try {
        await _source.softDelete(doc.id);
      } catch (_) {
        // A live row without a file is harmless; the student can delete it.
      }
      rethrow;
    }
    return doc;
  }

  Future<VaultDocument> rename(VaultDocument doc, String label) async {
    final cleanLabel = _cleanLabel(label);
    if (cleanLabel.isEmpty) {
      throw const VaultException('Give this document a name.');
    }
    if (cleanLabel.length > 120) {
      throw const VaultException('Keep the name under 120 characters.');
    }
    await _source.updateLabel(doc.id, cleanLabel);
    return doc.copyWith(label: cleanLabel);
  }

  /// Soft-deletes the row, then removes the stored file. Copies already
  /// attached to applications live in another bucket and are not touched.
  Future<void> delete(VaultDocument doc) async {
    await _source.softDelete(doc.id);
    try {
      await _source.removeObject(kVaultBucket, doc.storagePath);
    } catch (_) {
      // The row is already gone from the Vault; the private object stays
      // owner-only and can be cleaned up later.
    }
  }

  /// Copies [doc] into [applicationId]'s folder in application_documents and
  /// records it there, exactly like a direct upload would.
  Future<ApplicationDocument> attachToApplication({
    required VaultDocument doc,
    required String applicationId,
    String? documentType,
  }) async {
    if (doc.isDeleted) {
      throw const VaultException('This document was deleted from your Vault.');
    }
    final safeName = doc.fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final destination =
        '$applicationId/vault-${_newId()}/$safeName';
    await _source.copyToApplicationBucket(doc.storagePath, destination);
    try {
      final row = await _source.insertApplicationDocument({
        'application_id': applicationId,
        'document_type': documentType ?? doc.kind.applicationDocumentType,
        'file_name': doc.fileName,
        'file_path': destination,
        'storage_url': null,
        'file_size_bytes': doc.sizeBytes,
        'mime_type': doc.mime,
        'uploaded_at': _now().toUtc().toIso8601String(),
      });
      return ApplicationDocument.fromJson(row);
    } catch (_) {
      try {
        await _source.removeObject(kApplicationDocumentsBucket, destination);
      } catch (_) {
        // An orphaned private copy can be cleaned up by an operator.
      }
      rethrow;
    }
  }

  Future<String?> signedUrl(VaultDocument doc, {int expiresIn = 600}) =>
      _source.signedUrl(doc.storagePath, expiresIn);
}
