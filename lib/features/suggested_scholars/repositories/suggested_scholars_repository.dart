// lib/features/suggested_scholars/repositories/suggested_scholars_repository.dart
//
// Suggested Scholars and "Invite to apply" (migration 0053).
//
// SECURITY: every operation goes through a SECURITY DEFINER RPC or the
// RLS-protected scholarship_invitations table. The RPCs bind the actor to
// auth.uid() and check verified-provider ownership, adult opt-in, existing
// applications and duplicate invitations; this client never decides any of
// that. Client checks here only give earlier, friendlier errors.
//
// The data source is injectable so UI and unit tests run without Supabase.

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../profile/models/portfolio.dart';
import '../models/scholarship_invitation.dart';
import '../models/suggested_scholar.dart';

/// Thrown for a refused or invalid invitation action, with a message that
/// is safe to show the user.
class InvitationException implements Exception {
  const InvitationException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Low-level calls. Each method returns raw rows exactly as Supabase does.
abstract class SuggestedScholarsDataSource {
  /// rpc suggested_scholars_for_scholarship(p_scholarship_id)
  Future<List<Map<String, dynamic>>> fetchSuggestedScholars(
    String scholarshipId,
  );

  /// rpc invite_scholar_to_scholarship(p_scholarship_id, p_student_id, p_message)
  Future<Map<String, dynamic>> inviteScholar({
    required String scholarshipId,
    required String studentId,
    String? message,
  });

  /// rpc respond_to_scholarship_invitation(p_invitation_id, p_status)
  Future<Map<String, dynamic>> respondToInvitation({
    required String invitationId,
    required String status,
  });

  /// scholarship_invitations rows for [studentId], newest first.
  Future<List<Map<String, dynamic>>> fetchInvitationsForStudent(
    String studentId,
  );

  /// scholarship_invitations rows for [scholarshipId], newest first (RLS
  /// limits these to providers who can review that scholarship).
  Future<List<Map<String, dynamic>>> fetchInvitationsForScholarship(
    String scholarshipId,
  );
}

class SupabaseSuggestedScholarsDataSource
    implements SuggestedScholarsDataSource {
  SupabaseSuggestedScholarsDataSource({SupabaseClient? client})
    : _overrideClient = client;
  final SupabaseClient? _overrideClient;
  SupabaseClient get _client => _overrideClient ?? Supabase.instance.client;

  static Map<String, dynamic> _single(Object? result) {
    if (result is Map) return Map<String, dynamic>.from(result);
    if (result is List && result.length == 1 && result.first is Map) {
      return Map<String, dynamic>.from(result.first as Map);
    }
    throw StateError('The server did not confirm this invitation.');
  }

  @override
  Future<List<Map<String, dynamic>>> fetchSuggestedScholars(
    String scholarshipId,
  ) async {
    final rows = await _client.rpc(
      'suggested_scholars_for_scholarship',
      params: {'p_scholarship_id': scholarshipId},
    );
    return [for (final r in rows as List) Map<String, dynamic>.from(r as Map)];
  }

  @override
  Future<Map<String, dynamic>> inviteScholar({
    required String scholarshipId,
    required String studentId,
    String? message,
  }) async => _single(
    await _client.rpc(
      'invite_scholar_to_scholarship',
      params: {
        'p_scholarship_id': scholarshipId,
        'p_student_id': studentId,
        'p_message': message,
      },
    ),
  );

  @override
  Future<Map<String, dynamic>> respondToInvitation({
    required String invitationId,
    required String status,
  }) async => _single(
    await _client.rpc(
      'respond_to_scholarship_invitation',
      params: {'p_invitation_id': invitationId, 'p_status': status},
    ),
  );

  @override
  Future<List<Map<String, dynamic>>> fetchInvitationsForStudent(
    String studentId,
  ) async {
    final rows = await _client
        .from('scholarship_invitations')
        .select()
        .eq('student_id', studentId)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchInvitationsForScholarship(
    String scholarshipId,
  ) async {
    final rows = await _client
        .from('scholarship_invitations')
        .select()
        .eq('scholarship_id', scholarshipId)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }
}

class SuggestedScholarsRepository {
  SuggestedScholarsRepository({
    SuggestedScholarsDataSource? dataSource,
    String? Function()? currentUserId,
  }) : _dataSource = dataSource ?? SupabaseSuggestedScholarsDataSource(),
       _currentUserId =
           currentUserId ??
           (() => Supabase.instance.client.auth.currentUser?.id);

  final SuggestedScholarsDataSource _dataSource;
  final String? Function() _currentUserId;

  String _requireUser() {
    final id = _currentUserId();
    if (id == null) {
      throw const InvitationException('Sign in to continue.');
    }
    return id;
  }

  /// Opted-in adult candidates for [scholarshipId] (provider side). The
  /// server refuses callers who are not verified providers for this open
  /// scholarship; that refusal propagates as an [InvitationException].
  Future<List<SuggestedScholar>> fetchSuggestedScholars(
    String scholarshipId,
  ) async {
    _requireUser();
    final rows = await _guard(
      () => _dataSource.fetchSuggestedScholars(scholarshipId),
    );
    return [for (final row in rows) SuggestedScholar.fromJson(row)];
  }

  /// Sends an official "Invite to apply". Blank messages are sent as null.
  Future<ScholarshipInvitation> invite({
    required String scholarshipId,
    required String studentId,
    String? message,
  }) async {
    _requireUser();
    final trimmed = message?.trim();
    final clean = trimmed == null || trimmed.isEmpty ? null : trimmed;
    if (clean != null && clean.length > kMaxInvitationMessageLength) {
      throw const InvitationException(
        'Invitation messages are limited to $kMaxInvitationMessageLength characters.',
      );
    }
    final row = await _guard(
      () => _dataSource.inviteScholar(
        scholarshipId: scholarshipId,
        studentId: studentId,
        message: clean,
      ),
    );
    return ScholarshipInvitation.fromJson(row);
  }

  /// The signed-in student's invitations, newest first.
  Future<List<ScholarshipInvitation>> fetchMyInvitations() async {
    final userId = _currentUserId();
    if (userId == null) return const [];
    final rows = await _dataSource.fetchInvitationsForStudent(userId);
    return [
      for (final row in rows)
        if (row['student_id'] == userId) ScholarshipInvitation.fromJson(row),
    ];
  }

  /// Invitations already sent for [scholarshipId] (provider side).
  Future<List<ScholarshipInvitation>> fetchInvitationsForScholarship(
    String scholarshipId,
  ) async {
    _requireUser();
    final rows = await _dataSource.fetchInvitationsForScholarship(
      scholarshipId,
    );
    return [
      for (final row in rows)
        if (row['scholarship_id'] == scholarshipId)
          ScholarshipInvitation.fromJson(row),
    ];
  }

  /// Accepts or declines one of the signed-in student's invitations.
  /// [status] must be accepted or declined.
  Future<ScholarshipInvitation> respond({
    required String invitationId,
    required InvitationStatus status,
  }) async {
    _requireUser();
    if (status == InvitationStatus.pending) {
      throw const InvitationException('Choose accept or decline.');
    }
    final row = await _guard(
      () => _dataSource.respondToInvitation(
        invitationId: invitationId,
        status: status.code,
      ),
    );
    final updated = ScholarshipInvitation.fromJson(row);
    if (updated.id != invitationId || updated.status != status) {
      throw StateError('The server did not confirm this response.');
    }
    return updated;
  }

  /// Maps server refusals to [InvitationException] with the server's
  /// user-facing message (the RPCs raise plain-language messages).
  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on PostgrestException catch (e) {
      throw InvitationException(e.message);
    }
  }
}
