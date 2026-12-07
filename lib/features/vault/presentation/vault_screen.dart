// lib/features/vault/presentation/vault_screen.dart
//
// Student Vault: save a document once, reuse it across applications.
// Reached from the student Profile tab.


import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scholaris/shared/theme/app_motion.dart';
import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:scholaris/shared/widgets/responsive_container.dart';

import '../../profile/providers/profile_setup_provider.dart';
import '../models/lgu_document_presets.dart';
import '../models/vault_document.dart';
import '../providers/vault_provider.dart';
import '../services/vault_rules.dart';
import 'vault_widgets.dart';

/// A picked file before it is checked and compressed.
typedef VaultPickedFile = ({String name, Uint8List bytes});

/// Opens the platform file picker for the Vault's allowed types.
typedef VaultFilePicker = Future<VaultPickedFile?> Function();

Future<VaultPickedFile?> pickVaultFile() async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'heic'],
    withData: true,
  );
  final file = result?.files.firstOrNull;
  if (file == null || file.bytes == null) return null;
  return (name: file.name, bytes: file.bytes!);
}

class VaultScreen extends ConsumerWidget {
  const VaultScreen({super.key, this.pickFile = pickVaultFile});

  /// Tests replace the platform picker.
  final VaultFilePicker pickFile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final docsAsync = ref.watch(vaultDocumentsProvider);

    return Scaffold(
      backgroundColor: colors.canvas,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0.5,
        centerTitle: true,
        leading: BackButton(color: colors.textPrimary),
        title: Text(
          'Document vault',
          style: AppTypography.style(
            AppTextRole.screenTitle,
            fontSize: 17,
            color: colors.textPrimary,
            height: 1.25,
            letterSpacing: -0.15,
          ),
        ),
      ),
      body: ResponsiveContainer(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 36),
          children: [
            Text(
              'Save a document once, then attach it to any application. '
              'Only you can see your Vault. Attaching sends a copy to that '
              'application.',
              style: vaultText(AppTextRole.subtitle, 13, colors.textSecondary),
            ),
            const SizedBox(height: 16),
            PressableScale(
              child: FilledButton.icon(
                key: const ValueKey('vault-add-button'),
                onPressed: () => showVaultSaveSheet(context, pickFile: pickFile),
                icon: const Icon(Icons.add_rounded, size: 20),
                label: Text(
                  'Add a document',
                  style: AppTypography.style(
                    AppTextRole.button,
                    fontSize: 14,
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: colors.brandFill,
                  foregroundColor: colors.onBrand,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            ...docsAsync.when(
              loading: () => const [
                Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ],
              error: (_, _) => [
                const VaultNotice(
                  icon: Icons.cloud_off_rounded,
                  message: 'We couldn\'t load your Vault. Check your '
                      'connection and try again.',
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => ref.invalidate(vaultDocumentsProvider),
                    child: Text(
                      'Try again',
                      style: vaultText(AppTextRole.button, 13, colors.brand),
                    ),
                  ),
                ),
              ],
              data: (docs) => docs.isEmpty
                  ? const [
                      VaultNotice(
                        icon: Icons.folder_open_rounded,
                        message: 'Your Vault is empty. Add your transcript, '
                            'report card, certificate of enrollment or ID '
                            'once and reuse it.',
                      ),
                    ]
                  : [
                      for (final doc in docs) ...[
                        VaultDocumentTile(
                          key: ValueKey('vault-doc-${doc.id}'),
                          doc: doc,
                          trailing: _VaultDocumentMenu(doc: doc),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ],
            ),
            if (docsAsync.valueOrNull case final loaded?) ...[
              const SizedBox(height: 8),
              LguPresetBar(
                documents: loaded,
                onSelected: (preset) => showVaultSaveSheet(
                  context,
                  pickFile: pickFile,
                  preset: preset,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

enum _VaultAction { rename, delete }

class _VaultDocumentMenu extends ConsumerWidget {
  const _VaultDocumentMenu({required this.doc});
  final VaultDocument doc;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    return PopupMenuButton<_VaultAction>(
      tooltip: 'Options for ${doc.label}',
      icon: Icon(Icons.more_vert_rounded, color: colors.textSecondary),
      onSelected: (action) => switch (action) {
        _VaultAction.rename => _rename(context, ref),
        _VaultAction.delete => _delete(context, ref),
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: _VaultAction.rename,
          child: Text(
            'Rename',
            style: vaultText(AppTextRole.body, 14, colors.textPrimary),
          ),
        ),
        PopupMenuItem(
          value: _VaultAction.delete,
          child: Text(
            'Delete',
            style: vaultText(AppTextRole.body, 14, colors.error),
          ),
        ),
      ],
    );
  }

  Future<void> _rename(BuildContext context, WidgetRef ref) async {
    final label = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(initial: doc.label),
    );
    if (label == null || label.trim() == doc.label) return;
    try {
      await ref.read(vaultDocumentsProvider.notifier).rename(doc, label);
    } catch (e) {
      if (context.mounted) _showError(context, e);
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Delete "${doc.label}"?',
          style: vaultText(
            AppTextRole.sectionTitle,
            17,
            ctx.colors.textPrimary,
            height: 1.25,
          ),
        ),
        content: Text(
          'It will be removed from your Vault. Copies already attached to '
          'applications stay with those applications.',
          style: vaultText(AppTextRole.body, 14, ctx.colors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: vaultText(AppTextRole.button, 14, ctx.colors.textSecondary)),
          ),
          TextButton(
            key: const ValueKey('vault-delete-confirm'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Delete', style: vaultText(AppTextRole.button, 14, ctx.colors.error)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(vaultDocumentsProvider.notifier).delete(doc);
    } catch (e) {
      if (context.mounted) _showError(context, e);
    }
  }
}

/// Owns its controller so it outlives the dialog's closing animation.
class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.initial});
  final String initial;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AlertDialog(
      title: Text(
        'Rename document',
        style: vaultText(
          AppTextRole.sectionTitle,
          17,
          colors.textPrimary,
          height: 1.25,
        ),
      ),
      content: TextField(
        key: const ValueKey('vault-rename-field'),
        controller: _controller,
        autofocus: true,
        maxLength: 120,
        style: vaultText(AppTextRole.input, 15, colors.textPrimary),
        decoration: const InputDecoration(labelText: 'Name'),
        onSubmitted: (v) => Navigator.of(context).pop(v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            'Cancel',
            style: vaultText(AppTextRole.button, 14, colors.textSecondary),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: Text(
            'Save',
            style: vaultText(AppTextRole.button, 14, colors.brand),
          ),
        ),
      ],
    );
  }
}

void _showError(BuildContext context, Object error) {
  showScholarisToast(
    context,
    message: error is VaultException
        ? error.message
        : 'Something went wrong. Please try again.',
    icon: Icons.error_outline_rounded,
    isError: true,
  );
}

Future<VaultDocument?> showVaultSaveSheet(
  BuildContext context, {
  VaultFilePicker pickFile = pickVaultFile,
  LguDocumentPreset? preset,
}) {
  return showModalBottomSheet<VaultDocument>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: context.colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => VaultSaveSheet(pickFile: pickFile, preset: preset),
  );
}

class VaultSaveSheet extends ConsumerStatefulWidget {
  const VaultSaveSheet({
    super.key,
    this.pickFile = pickVaultFile,
    this.preset,
  });
  final VaultFilePicker pickFile;

  /// Pre-fills kind, name and guidance for an LGU scholarship document.
  final LguDocumentPreset? preset;

  @override
  ConsumerState<VaultSaveSheet> createState() => _VaultSaveSheetState();
}

class _VaultSaveSheetState extends ConsumerState<VaultSaveSheet> {
  VaultDocumentKind _kind = VaultDocumentKind.transcript;
  late final TextEditingController _labelController;
  PreparedVaultFile? _file;
  String? _fileName;
  bool _preparing = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final preset = widget.preset;
    if (preset != null) _kind = preset.kind;
    _labelController = TextEditingController(text: preset?.label ?? '');
  }

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  bool get _consentBlocked {
    if (_kind != VaultDocumentKind.incomeProof) return false;
    final profile = ref.read(currentProfileProvider).valueOrNull;
    return incomeProofNeedsGuardianConsent(
      birthDate: profile?.birthDate,
      guardianConsentAt: profile?.guardianConsentAt,
      today: DateTime.now(),
    );
  }

  Future<void> _choose() async {
    setState(() => _error = null);
    final VaultPickedFile? picked;
    try {
      picked = await widget.pickFile();
    } catch (_) {
      if (mounted) setState(() => _error = 'We couldn\'t open that file.');
      return;
    }
    if (picked == null || !mounted) return;
    setState(() => _preparing = true);
    try {
      final prepared =
          await prepareVaultFile(bytes: picked.bytes, fileName: picked.name);
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() {
        _file = prepared;
        _fileName = picked!.name;
        if (_labelController.text.trim().isEmpty) {
          final dot = picked.name.lastIndexOf('.');
          _labelController.text =
              dot > 0 ? picked.name.substring(0, dot) : picked.name;
        }
      });
    } on VaultException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'We couldn\'t read that file.');
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  Future<void> _save() async {
    final file = _file;
    if (file == null) {
      setState(() => _error = 'Choose a file first.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final doc = await ref.read(vaultDocumentsProvider.notifier).save(
            kind: _kind,
            label: _labelController.text,
            file: file,
          );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop(doc);
    } on VaultException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'We couldn\'t save this document. '
            'Check your connection and try again.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    ref.watch(currentProfileProvider);
    final blocked = _consentBlocked;
    final busy = _preparing || _saving;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Add to your Vault',
              style: vaultText(
                AppTextRole.sectionTitle,
                17,
                colors.textPrimary,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'PDF, JPG, PNG or HEIC, up to 5 MB. Large photos are '
              'compressed before upload.',
              style: vaultText(AppTextRole.subtitle, 12.5, colors.textSecondary),
            ),
            const SizedBox(height: 16),
            Text(
              'What is it?',
              style: vaultText(AppTextRole.label, 13, colors.textPrimary),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final kind in VaultDocumentKind.values)
                  ChoiceChip(
                    key: ValueKey('vault-kind-${kind.dbValue}'),
                    label: Text(kind.label),
                    selected: _kind == kind,
                    onSelected: busy
                        ? null
                        : (_) => setState(() {
                              _kind = kind;
                              _error = null;
                            }),
                    labelStyle: vaultText(
                      AppTextRole.label,
                      12.5,
                      _kind == kind ? colors.onBrand : colors.textPrimary,
                      height: 1.25,
                    ),
                    selectedColor: colors.brandFill,
                    backgroundColor: colors.surfaceSubtle,
                    showCheckmark: false,
                    side: BorderSide(
                      color: _kind == kind ? colors.brandFill : colors.cardBorder,
                    ),
                  ),
              ],
            ),
            if (widget.preset case final preset?) ...[
              const SizedBox(height: 10),
              Text(
                preset.hint,
                key: const ValueKey('vault-preset-hint'),
                style: vaultText(
                  AppTextRole.caption,
                  12.5,
                  colors.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
            if (blocked) ...[
              const SizedBox(height: 12),
              const VaultNotice(
                key: ValueKey('vault-consent-notice'),
                icon: Icons.family_restroom_outlined,
                message: kIncomeProofConsentMessage,
              ),
            ],
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('vault-label-field'),
              controller: _labelController,
              maxLength: 120,
              enabled: !busy,
              style: vaultText(AppTextRole.input, 15, colors.textPrimary),
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'e.g. Grade 12 report card',
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('vault-choose-file'),
              onPressed: busy ? null : _choose,
              icon: _preparing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      _file == null
                          ? Icons.folder_open_rounded
                          : Icons.check_circle_rounded,
                      size: 18,
                    ),
              label: Text(
                _file == null
                    ? 'Choose file'
                    : '${_fileName ?? 'File'} · ${formatVaultBytes(_file!.bytes.length)}',
                style: vaultText(AppTextRole.button, 13.5, colors.brand),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.brand,
                minimumSize: const Size.fromHeight(48),
                side: BorderSide(color: colors.cardBorder),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                key: const ValueKey('vault-save-error'),
                style: vaultText(AppTextRole.caption, 12.5, colors.error),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              key: const ValueKey('vault-save-button'),
              onPressed: busy || blocked || _file == null ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: colors.brandFill,
                foregroundColor: colors.onBrand,
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                _saving ? 'Saving…' : 'Save to Vault',
                style: AppTypography.style(
                  AppTextRole.button,
                  fontSize: 14,
                  height: 1.25,
                  letterSpacing: 0,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Quiet checklist of common Philippine LGU scholarship documents. Tapping
/// one opens the add sheet pre-filled; saved ones show a check.
class LguPresetBar extends StatelessWidget {
  const LguPresetBar({
    super.key,
    required this.documents,
    required this.onSelected,
  });

  final List<VaultDocument> documents;
  final ValueChanged<LguDocumentPreset> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final missing = LguDocumentPreset.missingFrom(documents).toSet();
    return Column(
      key: const ValueKey('vault-lgu-presets'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'LGU scholarship presets',
          style: vaultText(AppTextRole.label, 13, colors.textPrimary),
        ),
        const SizedBox(height: 4),
        Text(
          'Common city and barangay scholarship requirements. Tap one to add it.',
          style: vaultText(AppTextRole.subtitle, 12.5, colors.textSecondary),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in LguDocumentPreset.values)
              ActionChip(
                key: ValueKey('vault-preset-${preset.name}'),
                avatar: Icon(
                  missing.contains(preset)
                      ? Icons.add_rounded
                      : Icons.check_circle_rounded,
                  size: 16,
                  color: missing.contains(preset)
                      ? colors.textSecondary
                      : colors.brand,
                ),
                label: Text(
                  preset.shortLabel,
                  semanticsLabel: missing.contains(preset)
                      ? '${preset.shortLabel}, not saved'
                      : '${preset.shortLabel}, saved',
                ),
                onPressed: () => onSelected(preset),
                labelStyle: vaultText(
                  AppTextRole.label,
                  12.5,
                  colors.textPrimary,
                  height: 1.25,
                ),
                backgroundColor: colors.surfaceSubtle,
                side: BorderSide(color: colors.cardBorder),
              ),
          ],
        ),
      ],
    );
  }
}
