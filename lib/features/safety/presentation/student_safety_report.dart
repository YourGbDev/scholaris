// lib/features/safety/presentation/student_safety_report.dart
//
// Student safety reporting interface.
// Confidential scholarship-level safety reports independent of applications.
// Fully compliant with RA 10173 student privacy protections.

import 'package:scholaris/shared/theme/app_typography.dart';

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:scholaris/shared/theme/app_theme.dart';

import '../../auth/controllers/auth_controller.dart';
import '../data/safety_report_repository.dart';

/// Shared input decoration for the report form fields.
InputDecoration _fieldDecoration(
  BuildContext context, {
  String? hintText,
  EdgeInsetsGeometry? contentPadding,
}) {
  return InputDecoration(
    hintText: hintText,
    hintStyle: AppTypography.style(
      AppTextRole.placeholder,
      fontSize: 13,
      color: context.colors.textSupporting,
    ),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: context.colors.divider),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: context.colors.divider),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: context.colors.brand, width: 1.5),
    ),
    contentPadding:
        contentPadding ??
        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
  );
}

class StudentSafetyReportButton extends ConsumerWidget {
  const StudentSafetyReportButton({
    super.key,
    required this.scholarshipId,
    required this.scholarshipTitle,
    this.isIconOnly = false,
  });

  final String scholarshipId;
  final String scholarshipTitle;
  final bool isIconOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (isIconOnly) {
      return IconButton(
        tooltip: 'Report',
        icon: Icon(
          Icons.outlined_flag_rounded,
          size: 22,
          color: context.colors.onSurface,
        ),
        onPressed: () => _openDialog(context),
      );
    }

    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: context.colors.textPrimary,
        side: BorderSide(color: context.colors.divider),
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      icon: const Icon(Icons.outlined_flag_rounded, size: 18),
      label: Text(
        'Report concern',
        style: AppTypography.style(AppTextRole.button, fontSize: 13),
      ),
      onPressed: () => _openDialog(context),
    );
  }

  void _openDialog(BuildContext context) {
    showDialog<bool>(
      context: context,
      builder: (ctx) => StudentSafetyReportDialog(
        scholarshipId: scholarshipId,
        scholarshipTitle: scholarshipTitle,
      ),
    );
  }
}

class StudentSafetyReportDialog extends ConsumerStatefulWidget {
  const StudentSafetyReportDialog({
    super.key,
    required this.scholarshipId,
    required this.scholarshipTitle,
    this.initialAttachments,
  });

  final String scholarshipId;
  final String scholarshipTitle;
  final List<({String name, Uint8List bytes, int size})>? initialAttachments;

  @override
  ConsumerState<StudentSafetyReportDialog> createState() =>
      _StudentSafetyReportDialogState();
}

class _StudentSafetyReportDialogState
    extends ConsumerState<StudentSafetyReportDialog> {
  final _formKey = GlobalKey<FormState>();
  final _descriptionController = TextEditingController();

  String _selectedCategory = 'fraud';
  String _selectedRelationship = 'experienced';
  DateTime? _incidentDate;
  bool _submitting = false;
  String? _errorMessage;
  bool _submitted = false;
  String? _persistedReportId;
  int _seq = 0;
  final Set<String> _attachedIds = {};
  final List<({String id, String name, Uint8List bytes, int size})>
  _attachedFiles = [];

  @override
  void initState() {
    super.initState();
    if (widget.initialAttachments != null) {
      for (final a in widget.initialAttachments!) {
        _attachedFiles.add((
          id: 'att_${++_seq}',
          name: a.name,
          bytes: a.bytes,
          size: a.size,
        ));
      }
    }
  }

  static const _categories = [
    MapEntry('fraud', 'Fraud or scam'),
    MapEntry('unsafe_meetup', 'Unsafe or private meetup'),
    MapEntry('harassment', 'Harassment or misconduct'),
    MapEntry('threat', 'Threat or intimidation'),
    MapEntry('release_fee', 'Demand for fee or payment'),
    MapEntry('payment_problem', 'Delayed or unreleased stipend'),
    MapEntry('other', 'Other concern'),
  ];

  static const _relationships = [
    MapEntry('experienced', 'It happened to me (first-hand)'),
    MapEntry('witnessed', 'I saw or witnessed it'),
    MapEntry('told', 'I was told about it by someone else'),
  ];

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickEvidence() async {
    if (_attachedFiles.length >= 3) {
      setState(() => _errorMessage = 'Maximum of 3 evidence files allowed.');
      return;
    }
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
        withData: true,
      );
      if (result != null && result.files.isNotEmpty) {
        final file = result.files.first;
        if (file.bytes != null) {
          if (file.size > 5 * 1024 * 1024) {
            setState(
              () => _errorMessage = 'File "${file.name}" exceeds 5 MB limit.',
            );
            return;
          }
          setState(() {
            _errorMessage = null;
            _attachedFiles.add((
              id: 'att_${++_seq}',
              name: file.name,
              bytes: file.bytes!,
              size: file.size,
            ));
          });
        }
      }
    } catch (e) {
      setState(() => _errorMessage = 'Could not select file: $e');
    }
  }

  Future<void> _pickIncidentDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _incidentDate ?? now,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
    );
    if (picked != null && mounted) {
      setState(() => _incidentDate = picked);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    try {
      final repo = ref.read(safetyReportRepositoryProvider);
      final String reportId;
      if (_persistedReportId != null) {
        reportId = _persistedReportId!;
      } else {
        reportId = await repo.submitReport(
          scholarshipId: widget.scholarshipId,
          category: _selectedCategory,
          relationship: _selectedRelationship,
          description: _descriptionController.text.trim(),
          incidentOn: _incidentDate,
        );
        _persistedReportId = reportId;

        // Invalidate history immediately upon report persistence
        final userId = ref.read(currentUserIdProvider);
        if (userId != null) {
          ref.invalidate(studentSafetyReportsProvider(userId));
        }
        ref.invalidate(adminSafetyReportsProvider);
      }

      for (final file in _attachedFiles) {
        if (_attachedIds.contains(file.id)) continue;
        await repo.attachEvidence(
          reportId: reportId,
          bytes: file.bytes,
          fileName: file.name,
          attachmentKey: file.id,
        );
        _attachedIds.add(file.id);
      }

      final userId = ref.read(currentUserIdProvider);
      if (userId != null) {
        ref.invalidate(studentSafetyReportsProvider(userId));
      }
      ref.invalidate(adminSafetyReportsProvider);

      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submitted = true;
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;
      final userId = ref.read(currentUserIdProvider);
      if (userId != null && _persistedReportId != null) {
        ref.invalidate(studentSafetyReportsProvider(userId));
      }
      if (_persistedReportId != null) {
        ref.invalidate(adminSafetyReportsProvider);
      }
      setState(() {
        _submitting = false;
        final msg = e.toString();
        if (_persistedReportId != null) {
          _errorMessage = 'Report recorded, but evidence upload failed. Tap "Retry upload" to finish attaching files.';
        } else if (msg.contains('Daily report submission limit')) {
          _errorMessage = 'You have reached the daily report limit (5 reports per 24 hours). If you need immediate assistance, contact support.';
        } else if (msg.contains('one_open_safety_report') ||
            msg.contains('duplicate')) {
          _errorMessage = 'You already have an active report for this scholarship and category. Our platform team is reviewing it.';
        } else {
          _errorMessage = 'Could not submit report. Your draft has been preserved. Please try again.';
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bodyStyle = AppTypography.style(
      AppTextRole.body,
      fontSize: 13,
      color: context.colors.textPrimary,
    );
    final labelStyle = AppTypography.style(
      AppTextRole.label,
      fontSize: 13,
      color: context.colors.textPrimary,
    );

    if (_submitted) {
      return AlertDialog(
        backgroundColor: context.adapt(Colors.white),
        surfaceTintColor: Colors.transparent,
        title: Row(
          children: [
            Icon(Icons.check_circle_rounded, color: context.colors.brand),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Report submitted',
                style: AppTypography.style(
                  AppTextRole.screenTitle,
                  fontSize: 17,
                  color: context.colors.textPrimary,
                ),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Thank you for reporting this concern regarding "${widget.scholarshipTitle}".',
                style: bodyStyle,
              ),
              const SizedBox(height: 12),
              Text(
                'Your report is kept strictly confidential. Platform administrators will review your concern. Scholarship providers never receive your identity, report text, or notes.',
                style: AppTypography.style(
                  AppTextRole.body,
                  fontSize: 13,
                  color: context.colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.colors.brand,
              minimumSize: const Size(44, 44),
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'Close',
              style: AppTypography.style(AppTextRole.button, fontSize: 13),
            ),
          ),
        ],
      );
    }

    final locked = _submitting || _persistedReportId != null;

    // The title and subtitle live inside the scrollable content so that at
    // enlarged text sizes they scroll with the form instead of squeezing it.
    return AlertDialog(
      backgroundColor: context.adapt(Colors.white),
      surfaceTintColor: Colors.transparent,
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.outlined_flag_rounded,
                        color: context.colors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Report safety or integrity concern',
                        style: AppTypography.style(
                          AppTextRole.screenTitle,
                          fontSize: 17,
                          color: context.colors.textPrimary,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  widget.scholarshipTitle,
                  style: AppTypography.style(
                    AppTextRole.subtitle,
                    fontSize: 13,
                    color: context.colors.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: context.colors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.lock_outline,
                        size: 18,
                        color: context.colors.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Strictly confidential. Reviewed by platform safety administrators only. Providers cannot view reports.',
                          style: AppTypography.style(
                            AppTextRole.body,
                            fontSize: 12,
                            color: context.colors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: context.colors.brand,
                      minimumSize: const Size(44, 44),
                    ),
                    icon: const Icon(Icons.history, size: 16),
                    label: Text(
                      'View your report history',
                      style: AppTypography.style(
                        AppTextRole.button,
                        fontSize: 13,
                      ),
                    ),
                    onPressed: () {
                      Navigator.pop(context);
                      showDialog<void>(
                        context: context,
                        builder: (_) =>
                            const StudentSafetyReportHistoryDialog(),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
                Text('Concern category', style: labelStyle),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: _selectedCategory,
                  isExpanded: true,
                  decoration: _fieldDecoration(context),
                  items: _categories
                      .map(
                        (c) => DropdownMenuItem(
                          value: c.key,
                          child: Text(c.value, style: bodyStyle),
                        ),
                      )
                      .toList(),
                  onChanged: locked
                      ? null
                      : (val) {
                          if (val != null) setState(() => _selectedCategory = val);
                        },
                ),
                const SizedBox(height: 16),
                Text('How are you connected to this concern?', style: labelStyle),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: _selectedRelationship,
                  isExpanded: true,
                  decoration: _fieldDecoration(context),
                  items: _relationships
                      .map(
                        (r) => DropdownMenuItem(
                          value: r.key,
                          child: Text(r.value, style: bodyStyle),
                        ),
                      )
                      .toList(),
                  onChanged: locked
                      ? null
                      : (val) {
                          if (val != null) setState(() => _selectedRelationship = val);
                        },
                ),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Text('Incident date (optional)', style: labelStyle),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: context.colors.brand,
                        minimumSize: const Size(44, 44),
                      ),
                      onPressed: locked ? null : _pickIncidentDate,
                      icon: const Icon(Icons.calendar_today_outlined, size: 16),
                      label: Text(
                        _incidentDate != null
                            ? _incidentDate!.toIso8601String().substring(0, 10)
                            : 'Select date',
                        style: AppTypography.style(
                          AppTextRole.button,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text('Description of concern', style: labelStyle),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _descriptionController,
                  readOnly: locked,
                  minLines: 3,
                  maxLines: 6,
                  style: AppTypography.style(
                    AppTextRole.input,
                    fontSize: 13,
                    color: context.colors.textPrimary,
                  ),
                  decoration: _fieldDecoration(
                    context,
                    hintText: 'Describe what happened.',
                    contentPadding: const EdgeInsets.all(12),
                  ),
                  validator: (val) {
                    if (val == null || val.trim().length < 10) {
                      return 'Please provide at least 10 characters describing the issue.';
                    }
                    if (val.trim().length > 2000) {
                      return 'Description cannot exceed 2000 characters.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Evidence files (optional, up to 3)', style: labelStyle),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: context.colors.textPrimary,
                        side: BorderSide(color: context.colors.divider),
                        minimumSize: const Size(44, 44),
                      ),
                      onPressed: _submitting || _attachedFiles.length >= 3
                          ? null
                          : _pickEvidence,
                      icon: const Icon(Icons.attach_file, size: 16),
                      label: Text(
                        'Add file',
                        style: AppTypography.style(
                          AppTextRole.button,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                if (_attachedFiles.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (var i = 0; i < _attachedFiles.length; i++)
                        Chip(
                          backgroundColor: context.colors.surfaceSubtle,
                          side: BorderSide(color: context.colors.divider),
                          avatar: _attachedIds.contains(_attachedFiles[i].id)
                              ? Icon(
                                  Icons.check_circle_rounded,
                                  size: 16,
                                  color: context.colors.brand,
                                )
                              : null,
                          label: Text(
                            _attachedFiles[i].name,
                            style: AppTypography.style(
                              AppTextRole.caption,
                              fontSize: 12,
                              color: context.colors.textPrimary,
                            ),
                          ),
                          deleteIcon:
                              _attachedIds.contains(_attachedFiles[i].id)
                              ? null
                              : const Icon(Icons.close, size: 14),
                          onDeleted:
                              (_submitting ||
                                  _attachedIds.contains(_attachedFiles[i].id))
                              ? null
                              : () =>
                                    setState(() => _attachedFiles.removeAt(i)),
                        ),
                    ],
                  ),
                ],
                if (_errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: context.colors.errorSoft,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: context.adapt(kErrorContainer)),
                    ),
                    child: Text(
                      _errorMessage!,
                      style: AppTypography.style(
                        AppTextRole.body,
                        fontSize: 13,
                        color: context.colors.error,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
                if (_submitting) ...[
                  const SizedBox(height: 12),
                  LinearProgressIndicator(color: context.colors.brand),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: context.colors.textSecondary,
            minimumSize: const Size(44, 44),
          ),
          onPressed: _submitting
              ? null
              : () => Navigator.pop(context, _persistedReportId != null),
          child: Text(
            _persistedReportId != null ? 'Close' : 'Cancel',
            style: AppTypography.style(AppTextRole.button, fontSize: 13),
          ),
        ),
        // Submitting a report is not destructive: primary green action.
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: context.colors.brand,
            foregroundColor: context.adapt(Colors.white),
            minimumSize: const Size(44, 44),
          ),
          onPressed: _submitting ? null : _submit,
          child: Text(
            _persistedReportId != null ? 'Retry upload' : 'Submit report',
            style: AppTypography.style(AppTextRole.button, fontSize: 13),
          ),
        ),
      ],
    );
  }
}

class StudentSafetyReportHistoryDialog extends ConsumerWidget {
  const StudentSafetyReportHistoryDialog({super.key});

  static String _statusLabel(String status) {
    final words = status.replaceAll('_', ' ').trim();
    if (words.isEmpty) return words;
    return words[0].toUpperCase() + words.substring(1).toLowerCase();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final titleStyle = AppTypography.style(
      AppTextRole.screenTitle,
      fontSize: 17,
      color: context.colors.textPrimary,
    );
    final bodyStyle = AppTypography.style(
      AppTextRole.body,
      fontSize: 13,
      color: context.colors.textPrimary,
    );
    final closeButton = TextButton(
      style: TextButton.styleFrom(
        foregroundColor: context.colors.brand,
        minimumSize: const Size(44, 44),
      ),
      onPressed: () => Navigator.pop(context),
      child: Text(
        'Close',
        style: AppTypography.style(AppTextRole.button, fontSize: 13),
      ),
    );

    final userId = ref.watch(currentUserIdProvider);
    if (userId == null) {
      return AlertDialog(
        backgroundColor: context.adapt(Colors.white),
        surfaceTintColor: Colors.transparent,
        title: Text('Report history', style: titleStyle),
        content: Text(
          'Please sign in to view your report history.',
          style: bodyStyle,
        ),
        actions: [closeButton],
      );
    }

    final reportsAsync = ref.watch(studentSafetyReportsProvider(userId));

    return AlertDialog(
      backgroundColor: context.adapt(Colors.white),
      surfaceTintColor: Colors.transparent,
      title: Row(
        children: [
          Icon(Icons.history, color: context.colors.textSecondary),
          const SizedBox(width: 8),
          Expanded(child: Text('Your safety reports', style: titleStyle)),
        ],
      ),
      content: SizedBox(
        width: 500,
        child: reportsAsync.when(
          loading: () => Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(color: context.colors.brand),
            ),
          ),
          error: (e, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Could not load your report history.', style: bodyStyle),
              const SizedBox(height: 8),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: context.colors.brand,
                  minimumSize: const Size(44, 44),
                ),
                onPressed: () =>
                    ref.invalidate(studentSafetyReportsProvider(userId)),
                child: Text(
                  'Try again',
                  style: AppTypography.style(AppTextRole.button, fontSize: 13),
                ),
              ),
            ],
          ),
          data: (reports) {
            if (reports.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    'You have not submitted any safety reports.',
                    textAlign: TextAlign.center,
                    style: AppTypography.style(
                      AppTextRole.body,
                      fontSize: 13,
                      color: context.colors.textSecondary,
                    ),
                  ),
                ),
              );
            }
            return ListView.separated(
              shrinkWrap: true,
              itemCount: reports.length,
              separatorBuilder: (_, _) =>
                  Divider(height: 24, color: context.colors.divider),
              itemBuilder: (ctx, index) {
                final r = reports[index];
                // Green = resolved, neutral = dismissed, amber = in review.
                final Color chipBg;
                final Color chipFg;
                if (r.isResolved) {
                  chipBg = context.adapt(kPrimarySoft);
                  chipFg = context.colors.brand;
                } else if (r.isDismissed) {
                  chipBg = context.colors.surfaceSubtle;
                  chipFg = context.colors.textSecondary;
                } else {
                  chipBg = context.adapt(kTertiaryFixed);
                  chipFg = context.adapt(kOnTertiaryFixedVariant);
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          r.scholarshipTitle ?? 'Scholarship concern',
                          style: AppTypography.style(
                            AppTextRole.cardTitle,
                            fontSize: 13,
                            color: context.colors.textPrimary,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: chipBg,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            _statusLabel(r.status),
                            style: AppTypography.style(
                              AppTextRole.badge,
                              fontSize: 12,
                              color: chipFg,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Category: ${r.categoryLabel} · ${r.relationshipLabel}',
                      style: AppTypography.style(
                        AppTextRole.caption,
                        fontSize: 12,
                        color: context.colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      r.description,
                      style: bodyStyle,
                    ),
                    if (r.resolutionNote != null &&
                        r.resolutionNote!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: context.colors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: context.colors.divider),
                        ),
                        child: Text(
                          'Update from safety team: ${r.resolutionNote}',
                          style: AppTypography.style(
                            AppTextRole.body,
                            fontSize: 12,
                            color: context.colors.textPrimary,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              },
            );
          },
        ),
      ),
      actions: [closeButton],
    );
  }
}
