// lib/features/vault/providers/vault_provider.dart
//
// The signed-in student's live Vault documents.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../applications/models/application_document.dart';
import '../../applications/providers/application_document_provider.dart';
import '../../auth/controllers/auth_controller.dart';
import '../../profile/providers/profile_setup_provider.dart';
import '../models/vault_document.dart';
import '../repositories/vault_repository.dart';
import '../services/vault_rules.dart';

final vaultDocumentsProvider =
    AsyncNotifierProvider<VaultDocumentsNotifier, List<VaultDocument>>(
  VaultDocumentsNotifier.new,
);

class VaultDocumentsNotifier extends AsyncNotifier<List<VaultDocument>> {
  @override
  Future<List<VaultDocument>> build() async {
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null) return const [];
    return ref.watch(vaultRepositoryProvider).list(userId);
  }

  String _userId() {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) {
      throw const VaultException('Sign in to use your Vault.');
    }
    return userId;
  }

  Future<VaultDocument> save({
    required VaultDocumentKind kind,
    required String label,
    required PreparedVaultFile file,
  }) async {
    final userId = _userId();
    final profile = await ref.read(currentProfileProvider.future);
    final doc = await ref.read(vaultRepositoryProvider).save(
          userId: userId,
          kind: kind,
          label: label,
          file: file,
          birthDate: profile?.birthDate,
          guardianConsentAt: profile?.guardianConsentAt,
        );
    final current = state.valueOrNull ?? const <VaultDocument>[];
    state = AsyncData([doc, ...current.where((d) => d.id != doc.id)]);
    return doc;
  }

  Future<void> rename(VaultDocument doc, String label) async {
    final updated = await ref.read(vaultRepositoryProvider).rename(doc, label);
    final current = state.valueOrNull ?? const <VaultDocument>[];
    state = AsyncData([
      for (final d in current) d.id == doc.id ? updated : d,
    ]);
  }

  Future<void> delete(VaultDocument doc) async {
    await ref.read(vaultRepositoryProvider).delete(doc);
    final current = state.valueOrNull ?? const <VaultDocument>[];
    state = AsyncData(current.where((d) => d.id != doc.id).toList());
  }

  /// Copies [doc] into an application and refreshes that application's list.
  Future<ApplicationDocument> attach({
    required VaultDocument doc,
    required String applicationId,
    String? documentType,
  }) async {
    final attached = await ref.read(vaultRepositoryProvider).attachToApplication(
          doc: doc,
          applicationId: applicationId,
          documentType: documentType,
        );
    ref.invalidate(applicationDocumentsProvider(applicationId));
    return attached;
  }
}
