// lib/features/vault/presentation/vault_picker_sheet.dart
//
// "Choose from Vault": pick a saved document to attach to an application.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:scholaris/shared/theme/scholaris_colors.dart';

import '../models/vault_document.dart';
import '../providers/vault_provider.dart';
import 'vault_widgets.dart';

Future<VaultDocument?> showVaultPickerSheet(BuildContext context) {
  return showModalBottomSheet<VaultDocument>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: context.colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const VaultPickerSheet(),
  );
}

class VaultPickerSheet extends ConsumerWidget {
  const VaultPickerSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final docsAsync = ref.watch(vaultDocumentsProvider);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.8,
      ),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text(
            'Choose from Vault',
            style: vaultText(
              AppTextRole.sectionTitle,
              17,
              colors.textPrimary,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'A copy is attached to this application. Changing your Vault '
            'later won\'t change it.',
            style: vaultText(AppTextRole.subtitle, 12.5, colors.textSecondary),
          ),
          const SizedBox(height: 16),
          ...docsAsync.when(
            loading: () => const [
              Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
            ],
            error: (_, _) => const [
              VaultNotice(
                icon: Icons.cloud_off_rounded,
                message: 'We couldn\'t load your Vault. Check your '
                    'connection and try again.',
              ),
            ],
            data: (docs) => docs.isEmpty
                ? const [
                    VaultNotice(
                      icon: Icons.folder_open_rounded,
                      message: 'Your Vault is empty. Save documents from '
                          'Profile > Document vault, or upload a new file '
                          'here instead.',
                    ),
                  ]
                : [
                    for (final doc in docs) ...[
                      VaultDocumentTile(
                        key: ValueKey('vault-pick-${doc.id}'),
                        doc: doc,
                        onTap: () => Navigator.of(context).pop(doc),
                        trailing: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Icon(
                            Icons.chevron_right_rounded,
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
          ),
        ],
      ),
    );
  }
}
