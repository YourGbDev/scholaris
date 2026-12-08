// lib/features/applications/presentation/widgets/document_upload_sheet.dart
//
// Document upload bottom sheet modal allowing students to attach verified files
// (transcripts, indigency certificates, etc.) to an existing scholarship application.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scholaris/shared/theme/app_motion.dart';

import '../../../scholarships/models/scholarship.dart';
import '../../../scholarships/providers/scholarships_provider.dart';
import '../../providers/application_document_provider.dart';
import '../../providers/applications_provider.dart';
import '../../../../shared/widgets/coming_soon_dialog.dart';
import '../../../vault/models/vault_document.dart';
import '../../../vault/presentation/vault_picker_sheet.dart';
import '../../../vault/providers/vault_provider.dart';
import '../../../vault/services/vault_rules.dart';

/// Whether students can upload documents and use the Vault. On since the
/// November 10 phone test (build 41: upload, Vault save and attach from the
/// Vault all worked on a real iPhone). `--dart-define=SCHOLARIS_DOCUMENT_UPLOAD=false`
/// turns it off again without a code change.
const kDocumentUploadLive = bool.fromEnvironment(
  'SCHOLARIS_DOCUMENT_UPLOAD',
  defaultValue: true,
);

/// [kDocumentUploadLive] as a provider so tests can exercise the live path.
final documentUploadLiveProvider = Provider<bool>((_) => kDocumentUploadLive);

/// Picks the file to upload. A parameter so tests can supply a file.
typedef UploadFilePicker = Future<PlatformFile?> Function();

Future<PlatformFile?> pickUploadFile() async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'docx'],
    withData: true,
  );
  if (result == null || result.files.isEmpty) return null;
  return result.files.first;
}

Future<void> showDocumentUploadSheet(
  BuildContext context, {
  String? preselectedApplicationId,
  UploadFilePicker pickFile = pickUploadFile,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: context.adapt(Colors.white),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => DocumentUploadSheet(
      preselectedApplicationId: preselectedApplicationId,
      pickFile: pickFile,
    ),
  );
}

class DocumentUploadSheet extends ConsumerStatefulWidget {
  const DocumentUploadSheet({
    super.key,
    this.preselectedApplicationId,
    this.pickFile = pickUploadFile,
  });

  final String? preselectedApplicationId;
  final UploadFilePicker pickFile;

  @override
  ConsumerState<DocumentUploadSheet> createState() =>
      _DocumentUploadSheetState();
}

class _DocumentUploadSheetState extends ConsumerState<DocumentUploadSheet> {
  String? _selectedApplicationId;
  String _selectedDocumentType = 'transcript';
  PlatformFile? _pickedFile;
  Uint8List? _fileBytes;
  VaultDocument? _vaultDoc;

  /// Also keep a copy of a directly uploaded file in the student's Vault, so
  /// "save once, reuse" holds whichever way they upload. On by default.
  bool _saveToVault = true;
  bool _isUploading = false;
  String? _uploadError;

  final List<({String key, String label, IconData icon})> _docTypes = const [
    (
      key: 'transcript',
      label: 'Academic Transcript',
      icon: Icons.school_outlined,
    ),
    (
      key: 'certificate_of_indigency',
      label: 'Cert. of Indigency',
      icon: Icons.family_restroom_outlined,
    ),
    (
      key: 'certificate_of_grades',
      label: 'True Copy of Grades',
      icon: Icons.grade_outlined,
    ),
    (
      key: 'recommendation_letter',
      label: 'Recommendation Letter',
      icon: Icons.mail_outline_rounded,
    ),
    (
      key: 'enrollment_certificate',
      label: 'Cert. of Registration (COR)',
      icon: Icons.assignment_turned_in_outlined,
    ),
    (
      key: 'id_document',
      label: 'Student / Valid ID',
      icon: Icons.badge_outlined,
    ),
    (
      key: 'other',
      label: 'Other Supporting Document',
      icon: Icons.attach_file_rounded,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _selectedApplicationId = widget.preselectedApplicationId;
  }

  /// Shown only when uploads are switched off ([kDocumentUploadLive] false):
  /// the sheet still lists the documents scholarships ask for.
  Future<void> _comingSoon() => showComingSoonDialog(
    context,
    icon: Icons.upload_file_rounded,
    title: 'Document upload is on the way',
    message:
        'You can already see which documents scholarships ask for. Uploading and saving them to your application opens in a future update.',
  );

  bool get _live => ref.read(documentUploadLiveProvider);

  Future<void> _chooseFromVault() async {
    if (!_live) return _comingSoon();
    final doc = await showVaultPickerSheet(context);
    if (doc == null || !mounted) return;
    HapticFeedback.lightImpact();
    setState(() {
      _vaultDoc = doc;
      _pickedFile = null;
      _fileBytes = null;
      _uploadError = null;
      if (_docTypes.any((t) => t.key == doc.kind.applicationDocumentType)) {
        _selectedDocumentType = doc.kind.applicationDocumentType;
      }
    });
  }

  Future<void> _pickFile() async {
    if (!_live) return _comingSoon();
    try {
      final file = await widget.pickFile();
      if (file != null && mounted) {
        HapticFeedback.lightImpact();
        setState(() {
          _pickedFile = file;
          _fileBytes = file.bytes;
          _vaultDoc = null;
          _uploadError = null;
        });
      }
    } catch (e) {
      setState(() => _uploadError = 'Could not select file: $e');
    }
  }

  Future<void> _submitUpload() async {
    if (!_live) return _comingSoon();
    if (_selectedApplicationId == null) {
      HapticFeedback.vibrate();
      setState(() => _uploadError = 'Please select a scholarship application.');
      return;
    }
    final vaultDoc = _vaultDoc;
    if (vaultDoc == null && (_pickedFile == null || _fileBytes == null)) {
      HapticFeedback.vibrate();
      setState(() => _uploadError = 'Please choose a document file to upload.');
      return;
    }

    setState(() {
      _isUploading = true;
      _uploadError = null;
    });

    try {
      if (vaultDoc != null) {
        await ref.read(vaultDocumentsProvider.notifier).attach(
              doc: vaultDoc,
              applicationId: _selectedApplicationId!,
              documentType: _selectedDocumentType,
            );
        if (!mounted) return;
        HapticFeedback.mediumImpact();
        Navigator.of(context).pop();
        showScholarisToast(
          context,
          message: 'Document attached from your Vault.',
          icon: Icons.check_circle_rounded,
        );
        return;
      }
      final ext = _pickedFile!.extension?.toLowerCase() ?? '';
      String mime = 'application/octet-stream';
      if (ext == 'pdf') {
        mime = 'application/pdf';
      } else if (ext == 'jpg' || ext == 'jpeg') {
        mime = 'image/jpeg';
      } else if (ext == 'png') {
        mime = 'image/png';
      } else if (ext == 'docx') {
        mime = 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      }

      final fileName = _pickedFile!.name;
      final bytes = _fileBytes!;
      final documentType = _selectedDocumentType;
      await ref
          .read(applicationDocumentsProvider(_selectedApplicationId!).notifier)
          .uploadDocument(
            documentType: documentType,
            fileName: fileName,
            fileBytes: bytes,
            mimeType: mime,
          );

      // The application upload is what the student asked for, so a Vault
      // problem never turns it into a failure; it only changes the message.
      String message = 'Document uploaded successfully.';
      if (_saveToVault && _canSaveToVault) {
        final vaultProblem = await _saveCopyToVault(
          fileName: fileName,
          bytes: bytes,
          documentType: documentType,
        );
        message = vaultProblem == null
            ? 'Document uploaded and saved to your Vault.'
            : 'Document uploaded. $vaultProblem';
      }

      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop();
      showScholarisToast(
        context,
        message: message,
        icon: Icons.check_circle_rounded,
        displayDuration: message.length > 60
            ? const Duration(seconds: 5)
            : const Duration(seconds: 3),
      );
    } catch (e) {
      HapticFeedback.vibrate();
      setState(() {
        _isUploading = false;
        _uploadError = 'Upload failed: $e';
      });
    }
  }

  bool get _hasFile => _pickedFile != null || _vaultDoc != null;

  /// The Vault keeps PDF, JPG, PNG and HEIC files; Word files can only go to
  /// an application.
  bool get _canSaveToVault =>
      _pickedFile != null && vaultMimeForFileName(_pickedFile!.name) != null;

  /// Saves a Vault copy of a file already uploaded to an application. Returns
  /// null when saved, otherwise a sentence saying why it was not.
  Future<String?> _saveCopyToVault({
    required String fileName,
    required Uint8List bytes,
    required String documentType,
  }) async {
    try {
      final prepared = await prepareVaultFile(bytes: bytes, fileName: fileName);
      final dot = fileName.lastIndexOf('.');
      var label = (dot > 0 ? fileName.substring(0, dot) : fileName).trim();
      if (label.isEmpty) label = 'Document';
      if (label.length > 120) label = label.substring(0, 120).trim();
      await ref.read(vaultDocumentsProvider.notifier).save(
            kind: VaultDocumentKind.fromApplicationDocumentType(documentType),
            label: label,
            file: prepared,
          );
      return null;
    } on VaultException catch (e) {
      return 'It wasn\'t saved to your Vault: ${e.message}';
    } catch (_) {
      return 'It couldn\'t be saved to your Vault. You can add it there later.';
    }
  }

  Widget _buildSaveToVaultRow(BuildContext context) {
    final colors = context.colors;
    final enabled = _canSaveToVault && !_isUploading;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Also save to my Vault',
                  style: AppTypography.style(
                    AppTextRole.label,
                    fontSize: 13.5,
                    color: enabled ? colors.textPrimary : colors.textSupporting,
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _canSaveToVault
                      ? 'Keep a copy to reuse on other applications.'
                      : 'Word files can\'t be saved to the Vault. Save it as a PDF to keep a copy.',
                  style: AppTypography.style(
                    AppTextRole.caption,
                    fontSize: 11.5,
                    color: colors.textSupporting,
                    height: 1.4,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Switch.adaptive(
            key: const ValueKey('save-to-vault-switch'),
            value: _saveToVault && _canSaveToVault,
            onChanged: enabled
                ? (value) => setState(() => _saveToVault = value)
                : null,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final appsAsync = ref.watch(applicationsProvider);
    final scholarshipsAsync = ref.watch(scholarshipsProvider);

    return Container(
      decoration: BoxDecoration(
        color: context.adapt(Colors.white),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: mediaQuery.viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        physics: const AppleBouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Title Header
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: context.adapt(Color(0xFF0058BC)).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.upload_file_rounded,
                    color: context.adapt(Color(0xFF0058BC)),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Upload Application Document',
                        style: AppTypography.style(
                          AppTextRole.sectionTitle,
                          fontSize: 17,
                          color: context.colors.textPrimary,
                          height: 1.25,
                          letterSpacing: -0.15,
                        ),
                      ),
                      Text(
                        ref.watch(documentUploadLiveProvider)
                            ? 'Attach verified proof to an active grant submission'
                            : 'See which documents scholarships ask for. Uploading opens soon.',
                        style: AppTypography.style(
                          AppTextRole.subtitle,
                          fontSize: 12,
                          color: context.adapt(Color(0xFF707971)),
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Step 1: Select Application
            Text(
              '1. SELECT SCHOLARSHIP APPLICATION',
              style: AppTypography.style(
                AppTextRole.sectionTitle,
                fontSize: 11,
                letterSpacing: 0.8,
                color: context.adapt(Color(0xFF707971)),
                height: 1.25,
              ),
            ),
            const SizedBox(height: 8),
            appsAsync.when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text(
                'Could not load applications: $e',
                style: AppTypography.style(AppTextRole.caption, fontSize: 12, color: context.colors.error),
              ),
              data: (apps) {
                if (apps.isEmpty) {
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: context.adapt(Color(0xFFF4F3F8)),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'No active scholarship applications found. Start an application first to upload documents.',
                      style: AppTypography.style(
                        AppTextRole.body,
                        fontSize: 12.5,
                        color: context.adapt(Color(0xFF404942)),
                        height: 1.4,
                        letterSpacing: 0,
                      ),
                    ),
                  );
                }

                final scholarships = scholarshipsAsync.valueOrNull ?? [];
                // Set default if not set yet
                if (_selectedApplicationId == null && apps.isNotEmpty) {
                  _selectedApplicationId = apps.first.id;
                }

                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: context.adapt(Color(0xFFF9F9FF)),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: context.adapt(Color(0xFFE2E8F3))),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: _selectedApplicationId,
                      items: apps.map((app) {
                        final sch = scholarships
                            .cast<Scholarship?>()
                            .firstWhere(
                              (s) => s?.id == app.scholarshipId,
                              orElse: () => null,
                            );
                        final title =
                            sch?.title ?? 'Application (${app.status.dbValue})';
                        return DropdownMenuItem<String>(
                          value: app.id,
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.style(
                              AppTextRole.input,
                              fontSize: 13.5,
                              color: context.colors.textPrimary,
                              height: 1.25,
                              letterSpacing: 0,
                            ),
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          HapticFeedback.selectionClick();
                          setState(() => _selectedApplicationId = val);
                        }
                      },
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 20),

            // Step 2: Document Type
            Text(
              '2. SELECT DOCUMENT TYPE',
              style: AppTypography.style(
                AppTextRole.sectionTitle,
                fontSize: 11,
                letterSpacing: 0.8,
                color: context.adapt(Color(0xFF707971)),
                height: 1.25,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _docTypes.map((dt) {
                final isSelected = _selectedDocumentType == dt.key;
                return PressableScale(
                  child: ChoiceChip(
                    label: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          dt.icon,
                          size: 14,
                          color: isSelected
                              ? context.adapt(Colors.white)
                              : context.adapt(Color(0xFF404942)),
                        ),
                        const SizedBox(width: 5),
                        // Wraps instead of overflowing on narrow phones
                        // with large text.
                        Flexible(child: Text(dt.label)),
                      ],
                    ),
                    selected: isSelected,
                    selectedColor: context.adapt(Color(0xFF0F4D2E)),
                    backgroundColor: context.adapt(Color(0xFFF4F3F8)),
                    labelStyle: AppTypography.style(
                      AppTextRole.label,
                      fontSize: 12,
                      color: isSelected
                          ? context.adapt(Colors.white)
                          : context.adapt(Color(0xFF404942)),
                      height: 1.25,
                      letterSpacing: 0,
                    ),
                    side: BorderSide(
                      color: isSelected
                          ? context.adapt(Color(0xFF0F4D2E))
                          : context.adapt(Color(0xFFE2E8F3)),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    onSelected: (_) {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedDocumentType = dt.key);
                    },
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),

            // Step 3: Choose File
            Text(
              '3. CHOOSE FILE',
              style: AppTypography.style(
                AppTextRole.sectionTitle,
                fontSize: 11,
                letterSpacing: 0.8,
                color: context.adapt(Color(0xFF707971)),
                height: 1.25,
              ),
            ),
            const SizedBox(height: 8),
            PressableScale(
              child: InkWell(
                onTap: _isUploading ? null : _pickFile,
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: context.adapt(Color(0xFFF9F9FF)),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _hasFile
                          ? context.adapt(Color(0xFF0F4D2E))
                          : context.adapt(Color(0xFFE2E8F3)),
                      width: _hasFile ? 1.5 : 1.0,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: _hasFile
                              ? context.adapt(Color(0xFFDCF3E5))
                              : context.adapt(Color(0xFFEEEDF3)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          _hasFile
                              ? Icons.description_rounded
                              : Icons.folder_open_rounded,
                          color: _hasFile
                              ? context.adapt(Color(0xFF0F4D2E))
                              : context.adapt(Color(0xFF707971)),
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _vaultDoc?.label ??
                                  _pickedFile?.name ??
                                  'Tap to select document file',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.style(
                                AppTextRole.bodyEmphasis,
                                fontSize: 13.5,
                                color: context.colors.textPrimary,
                                height: 1.25,
                                letterSpacing: 0,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _vaultDoc != null
                                  ? 'From your Vault • ${_vaultDoc!.formattedSize} • ${_vaultDoc!.extension.toUpperCase()}'
                                  : _pickedFile != null
                                  ? '${(_pickedFile!.size / 1024).toStringAsFixed(1)} KB • ${_pickedFile!.extension?.toUpperCase() ?? "FILE"}'
                                  : 'Supported: PDF, JPG, PNG, DOCX (Max 15MB)',
                              style: AppTypography.style(
                                AppTextRole.caption,
                                fontSize: 11.5,
                                color: context.adapt(Color(0xFF707971)),
                                height: 1.4,
                                letterSpacing: 0,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        _hasFile
                            ? Icons.check_circle_rounded
                            : Icons.arrow_forward_ios_rounded,
                        size: 16,
                        color: _hasFile
                            ? context.adapt(Color(0xFF0F4D2E))
                            : context.adapt(Color(0xFF707971)),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            if (_pickedFile != null) _buildSaveToVaultRow(context),

            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: const ValueKey('choose-from-vault'),
              onPressed: _isUploading ? null : _chooseFromVault,
              icon: const Icon(Icons.inventory_2_outlined, size: 18),
              label: Text(
                'Choose from Vault',
                style: AppTypography.style(
                  AppTextRole.button,
                  fontSize: 13,
                  height: 1.25,
                  letterSpacing: 0,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: context.colors.brand,
                minimumSize: const Size.fromHeight(46),
                side: BorderSide(color: context.colors.cardBorder),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),

            if (_uploadError != null) ...[
              const SizedBox(height: 12),
              Text(
                _uploadError!,
                style: AppTypography.style(
                  AppTextRole.caption,
                  fontSize: 12,
                  color: context.adapt(Color(0xFFBA1A1A)),
                  height: 1.4,
                  letterSpacing: 0,
                ),
              ),
            ],
            const SizedBox(height: 24),

            // Submit Button
            PressableScale(
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.adapt(Color(0xFF0F4D2E)),
                  foregroundColor: context.adapt(Colors.white),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                onPressed: _isUploading ? null : _submitUpload,
                icon: _isUploading
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: context.adapt(Colors.white),
                        ),
                      )
                    : const Icon(Icons.cloud_upload_outlined, size: 20),
                label: Text(
                  _isUploading
                      ? (_vaultDoc != null
                          ? 'Attaching Document...'
                          : 'Uploading Document...')
                      : (_vaultDoc != null
                          ? 'Attach Document'
                          : 'Upload Document'),
                  style: AppTypography.style(
                    AppTextRole.button,
                    fontSize: 13,
                    height: 1.25,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
