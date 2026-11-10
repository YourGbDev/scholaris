import 'dart:typed_data';

import 'package:scholaris/features/vault/repositories/vault_repository.dart';

/// In-memory Vault backend that mirrors the server rules in migration 0044
/// (row trigger, owner-only storage policies, bucket limits) and the existing
/// application_documents insert policy, acting as [actingUserId].
class FakeVaultDataSource implements VaultDataSource {
  FakeVaultDataSource({this.actingUserId = 'user-1'});

  String actingUserId;

  /// profiles rows used by the income-proof trigger: id -> (birth, consent).
  final Map<String, ({DateTime? birthDate, DateTime? consentAt})> profiles =
      {};

  /// applications the acting user owns (application id -> owner id).
  final Map<String, String> applicationOwners = {};

  final List<Map<String, dynamic>> rows = [];
  final Map<String, Uint8List> vaultObjects = {};
  final Map<String, Uint8List> applicationObjects = {};
  final List<Map<String, dynamic>> applicationDocuments = [];

  bool failNextUpload = false;
  bool failNextApplicationInsert = false;
  final List<String> calls = [];
  int _seq = 0;

  static const _maxBytes = 5242880;
  static const _mimes = {
    'application/pdf',
    'image/jpeg',
    'image/png',
    'image/heic',
  };

  Map<String, dynamic>? _row(String id) =>
      rows.where((r) => r['id'] == id).firstOrNull;

  void _checkIncomeProof(Map<String, dynamic> row) {
    if (row['kind'] != 'income_proof') return;
    final p = profiles[row['user_id']];
    final birth = p?.birthDate;
    if (birth == null || p?.consentAt != null) return;
    final now = DateTime.now();
    final cutoff = DateTime(now.year - 18, now.month, now.day);
    if (birth.isAfter(cutoff)) {
      throw StateError('Guardian consent is required before a student under '
          '18 saves proof of income.');
    }
  }

  @override
  Future<List<Map<String, dynamic>>> fetchDocuments(String userId) async {
    calls.add('fetch');
    return [
      for (final r in rows.reversed)
        if (r['user_id'] == userId &&
            userId == actingUserId &&
            r['deleted_at'] == null)
          Map<String, dynamic>.of(r),
    ];
  }

  @override
  Future<Map<String, dynamic>> insertDocument(Map<String, dynamic> row) async {
    calls.add('insertRow');
    if (row['user_id'] != actingUserId) throw StateError('RLS: not owner');
    final size = row['size_bytes'] as int;
    if (size <= 0 || size > _maxBytes) throw StateError('size check');
    if (!_mimes.contains(row['mime'])) throw StateError('mime check');
    final path = row['storage_path'] as String;
    if (!path.startsWith('$actingUserId/')) throw StateError('path check');
    if (rows.any((r) => r['storage_path'] == path)) {
      throw StateError('unique path');
    }
    _checkIncomeProof(row);
    final stored = {
      ...row,
      'id': 'doc-${++_seq}',
      'created_at': DateTime.utc(2026, 11, 10, 8, _seq).toIso8601String(),
      'deleted_at': null,
    };
    rows.add(stored);
    return Map<String, dynamic>.of(stored);
  }

  @override
  Future<void> updateLabel(String id, String label) async {
    calls.add('rename');
    final r = _row(id);
    if (r == null || r['user_id'] != actingUserId || r['deleted_at'] != null) {
      throw StateError('RLS: no row');
    }
    r['label'] = label;
  }

  @override
  Future<void> softDelete(String id) async {
    calls.add('softDelete');
    final r = _row(id);
    if (r == null || r['user_id'] != actingUserId || r['deleted_at'] != null) {
      throw StateError('RLS: no row');
    }
    r['deleted_at'] = DateTime.now().toUtc().toIso8601String();
  }

  @override
  Future<void> uploadObject(String path, Uint8List bytes, String mime) async {
    calls.add('upload');
    if (failNextUpload) {
      failNextUpload = false;
      throw StateError('network');
    }
    // Bucket limits.
    if (bytes.length > _maxBytes || !_mimes.contains(mime)) {
      throw StateError('bucket limits');
    }
    // student_vault_owner_insert: own folder and a live row with this path.
    final ok = path.split('/').first == actingUserId &&
        rows.any((r) =>
            r['storage_path'] == path &&
            r['user_id'] == actingUserId &&
            r['deleted_at'] == null);
    if (!ok) throw StateError('storage RLS: insert denied');
    if (vaultObjects.containsKey(path)) throw StateError('exists');
    vaultObjects[path] = bytes;
  }

  @override
  Future<void> removeObject(String bucket, String path) async {
    calls.add('remove:$bucket');
    if (bucket == kVaultBucket) {
      if (path.split('/').first != actingUserId) throw StateError('denied');
      vaultObjects.remove(path);
    } else {
      applicationObjects.remove(path);
    }
  }

  @override
  Future<void> copyToApplicationBucket(String fromPath, String toPath) async {
    calls.add('copy');
    // Source: student_vault_owner_select.
    if (fromPath.split('/').first != actingUserId) {
      throw StateError('storage RLS: read denied');
    }
    final bytes = vaultObjects[fromPath];
    if (bytes == null) throw StateError('source missing');
    // Destination: existing application_documents insert policy (0019).
    final appId = toPath.split('/').first;
    if (applicationOwners[appId] != actingUserId) {
      throw StateError('storage RLS: application insert denied');
    }
    applicationObjects[toPath] = Uint8List.fromList(bytes);
  }

  @override
  Future<Map<String, dynamic>> insertApplicationDocument(
    Map<String, dynamic> row,
  ) async {
    calls.add('insertApplicationDocument');
    if (failNextApplicationInsert) {
      failNextApplicationInsert = false;
      throw StateError('network');
    }
    if (applicationOwners[row['application_id']] != actingUserId) {
      throw StateError('RLS: application not owned');
    }
    final stored = {...row, 'id': 'appdoc-${++_seq}'};
    applicationDocuments.add(stored);
    return Map<String, dynamic>.of(stored);
  }

  @override
  Future<String?> signedUrl(String path, int expiresIn) async =>
      'https://example.test/$path';
}
