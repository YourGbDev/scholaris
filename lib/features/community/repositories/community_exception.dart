// lib/features/community/repositories/community_exception.dart

import 'package:supabase_flutter/supabase_flutter.dart';

/// A refused or invalid review/community action, with a message that is
/// safe to show the user. The 0055 RPCs raise plain-language messages.
class ReviewsCommunityException implements Exception {
  const ReviewsCommunityException(this.message, {this.code});

  final String message;

  /// PostgreSQL error code when the server refused (e.g. 42501 not allowed,
  /// 22023 invalid input, 23505 duplicate review, 54000 daily post limit).
  final String? code;

  bool get isDuplicate => code == '23505';
  bool get isForbidden => code == '42501';
  bool get isRateLimited => code == '54000';

  @override
  String toString() => message;
}

/// Runs [call], mapping server refusals to [ReviewsCommunityException].
Future<T> guardCommunityCall<T>(Future<T> Function() call) async {
  try {
    return await call();
  } on PostgrestException catch (e) {
    throw ReviewsCommunityException(e.message, code: e.code);
  }
}

/// One row from an RPC that returns a single composite row.
Map<String, dynamic> singleCommunityRow(Object? result) {
  if (result is Map) return Map<String, dynamic>.from(result);
  if (result is List && result.length == 1 && result.first is Map) {
    return Map<String, dynamic>.from(result.first as Map);
  }
  throw StateError('The server did not confirm this action.');
}

List<Map<String, dynamic>> communityRows(Object? result) => [
  for (final row in (result as List? ?? const []))
    Map<String, dynamic>.from(row as Map),
];
