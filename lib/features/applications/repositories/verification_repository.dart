import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/controllers/auth_controller.dart';
import '../models/application_verification.dart';

/// Reviewer verifications of declared income and supporting documents.
/// Writes go through the `set_application_verification` RPC, which enforces
/// who may verify (reviewers of the scholarship, never the applicant) and
/// closes verification once a decision is recorded (migration 0041).
abstract class VerificationRepository {
  Future<List<ApplicationVerification>> load(String applicationId);

  Future<void> setVerified({
    required String applicationId,
    required VerificationKind kind,
    String? documentId,
    required bool verified,
    String? note,
  });
}

class SupabaseVerificationRepository implements VerificationRepository {
  SupabaseClient get _client => Supabase.instance.client;

  @override
  Future<List<ApplicationVerification>> load(String applicationId) async {
    final rows = await _client.rpc(
      'get_application_verifications',
      params: {'p_application_id': applicationId},
    );
    return [
      for (final row in (rows as List).cast<Map<String, dynamic>>())
        ApplicationVerification.fromJson(row),
    ];
  }

  @override
  Future<void> setVerified({
    required String applicationId,
    required VerificationKind kind,
    String? documentId,
    required bool verified,
    String? note,
  }) => _client.rpc(
    'set_application_verification',
    params: {
      'p_application_id': applicationId,
      'p_item_kind': kind.dbValue,
      'p_document_id': documentId,
      'p_verified': verified,
      'p_note': note,
    },
  );
}

final verificationRepositoryProvider = Provider<VerificationRepository>((ref) {
  ref.watch(currentUserIdProvider);
  return SupabaseVerificationRepository();
});

/// Active verifications for one application.
final applicationVerificationsProvider = FutureProvider.autoDispose
    .family<List<ApplicationVerification>, String>(
      (ref, applicationId) =>
          ref.watch(verificationRepositoryProvider).load(applicationId),
    );
