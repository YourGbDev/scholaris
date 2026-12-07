// lib/features/suggested_scholars/providers/suggested_scholars_providers.dart
//
// Riverpod entry points for Suggested Scholars (provider side) and
// scholarship invitations (student side). Tests and previews override
// [suggestedScholarsRepositoryProvider] with a repository built on a fake
// SuggestedScholarsDataSource; nothing here touches Supabase directly.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/controllers/auth_controller.dart';
import '../../scholarships/models/scholarship.dart';
import '../models/scholarship_invitation.dart';
import '../repositories/suggested_scholars_repository.dart';
import '../services/suggested_scholars_service.dart';

final suggestedScholarsRepositoryProvider =
    Provider<SuggestedScholarsRepository>(
      (ref) => SuggestedScholarsRepository(
        currentUserId: () => ref.read(currentUserIdProvider),
      ),
    );

final suggestedScholarsServiceProvider = Provider<SuggestedScholarsService>(
  (ref) => const SuggestedScholarsService(),
);

/// Matched, opted-in adult scholars for one of the provider's scholarships.
/// Keyed by the [Scholarship] itself so matching needs no second fetch.
/// Empty for a closed scholarship (no server call). Recomputed on every auth
/// transition. Invalidate after sending an invitation.
final suggestedScholarsProvider = FutureProvider.autoDispose
    .family<List<SuggestedScholarMatch>, Scholarship>((ref, scholarship) async {
      final userId = ref.watch(currentUserIdProvider);
      if (userId == null) return const [];
      if (!SuggestedScholarsService.isOpen(scholarship)) return const [];
      final candidates = await ref
          .watch(suggestedScholarsRepositoryProvider)
          .fetchSuggestedScholars(scholarship.id);
      return ref
          .watch(suggestedScholarsServiceProvider)
          .match(scholarship, candidates);
    });

/// Invitations already sent for a scholarship id (provider side).
final scholarshipInvitationsProvider = FutureProvider.autoDispose
    .family<List<ScholarshipInvitation>, String>((ref, scholarshipId) async {
      final userId = ref.watch(currentUserIdProvider);
      if (userId == null) return const [];
      return ref
          .watch(suggestedScholarsRepositoryProvider)
          .fetchInvitationsForScholarship(scholarshipId);
    });

/// The signed-in student's invitations, newest first; empty when signed out.
/// Invalidate after accepting or declining.
final studentInvitationsProvider =
    FutureProvider.autoDispose<List<ScholarshipInvitation>>((ref) async {
      final userId = ref.watch(currentUserIdProvider);
      if (userId == null) return const [];
      return ref.watch(suggestedScholarsRepositoryProvider).fetchMyInvitations();
    });

/// Count of the student's unanswered invitations (for a banner or badge).
final pendingInvitationCountProvider = Provider.autoDispose<int>(
  (ref) =>
      ref
          .watch(studentInvitationsProvider)
          .valueOrNull
          ?.where((i) => i.isPending)
          .length ??
      0,
);
