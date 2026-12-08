// lib/features/provider/presentation/widgets/masterlist_export_sheet.dart
//
// Masterlist export and barangay breakdown for LGU / Local Scholarship Board
// sign-off. Builds the masterlist with ProviderMasterlistExporter from the
// applications and column-minimized applicant profiles the provider can
// already see, shows live aggregates, and copies an Excel-ready CSV or a
// printable summary to the clipboard. Nothing leaves the device from here.
//
// Privacy (RA 10173): only academic and residency fields reach the CSV (see
// the exporter). Drafts and withdrawn applications never appear.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/theme/scholaris_colors.dart';
import '../../../applications/models/application.dart';
import '../../../profile/models/applicant_profile.dart';
import '../../../scholarships/models/scholarship.dart';
import '../../services/provider_masterlist_exporter.dart';

/// Opens the masterlist export sheet.
Future<void> showMasterlistExportSheet(
  BuildContext context, {
  required List<Scholarship> scholarships,
  required Iterable<Application> applications,
  required Map<String, ApplicantProfile> profiles,
}) {
  final apps = applications.toList(growable: false);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: context.colors.surface,
    constraints: const BoxConstraints(maxWidth: 760),
    builder: (_) => MasterlistExportSheet(
      scholarships: scholarships,
      applications: apps,
      profiles: profiles,
    ),
  );
}

class MasterlistExportSheet extends StatefulWidget {
  const MasterlistExportSheet({
    super.key,
    required this.scholarships,
    required this.applications,
    required this.profiles,
    this.now,
  });

  final List<Scholarship> scholarships;
  final List<Application> applications;
  final Map<String, ApplicantProfile> profiles;

  /// Clock for the summary timestamp; defaults to [DateTime.now].
  final DateTime Function()? now;

  @override
  State<MasterlistExportSheet> createState() => _MasterlistExportSheetState();
}

class _MasterlistExportSheetState extends State<MasterlistExportSheet> {
  bool _approvedOnly = false;
  String? _toast;
  Timer? _toastTimer;

  @override
  void dispose() {
    _toastTimer?.cancel();
    super.dispose();
  }

  ProviderMasterlist get _masterlist => const ProviderMasterlistExporter().build(
    scholarships: widget.scholarships,
    applications: widget.applications,
    profiles: widget.profiles,
    statuses: _approvedOnly ? kMasterlistApprovedStatuses : null,
  );

  Future<void> _copy(String text, String confirmation) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    _toastTimer?.cancel();
    setState(() => _toast = confirmation);
    _toastTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _toast = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.colors;
    final masterlist = _masterlist;
    final empty = masterlist.applicantCount == 0;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Export masterlist',
              style: AppTypography.style(
                AppTextRole.screenTitle,
                fontSize: 20,
                color: palette.textPrimary,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Academic and residency details only. Drafts and withdrawn '
              'applications are never included.',
              style: AppTypography.style(
                AppTextRole.caption,
                fontSize: 13,
                color: palette.textSupporting,
                height: 1.4,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _filterChip(
                  context,
                  label: 'All submitted',
                  selected: !_approvedOnly,
                  onSelected: () => setState(() => _approvedOnly = false),
                ),
                _filterChip(
                  context,
                  label: 'Approved & awarded',
                  selected: _approvedOnly,
                  onSelected: () => setState(() => _approvedOnly = true),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (empty)
              _emptyState(context)
            else ...[
              _metricStrip(context, masterlist),
              const SizedBox(height: 24),
              _sectionTitle(context, 'By barangay'),
              const SizedBox(height: 8),
              _barangayTable(context, masterlist.barangayBreakdown),
              const SizedBox(height: 24),
              _sectionTitle(context, 'By school'),
              const SizedBox(height: 8),
              _schoolTable(context, masterlist.schoolBreakdown),
            ],
            const SizedBox(height: 24),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: empty
                      ? null
                      : () => _copy(
                          // Clipboard text must not carry a BOM; it would show
                          // up as a stray character in the first header cell.
                          masterlist.toCsv().replaceFirst('﻿', ''),
                          'CSV copied — ready to paste or save as .csv',
                        ),
                  icon: const Icon(Icons.table_view_rounded, size: 18),
                  label: const Text('Copy CSV (Excel-ready)'),
                ),
                OutlinedButton.icon(
                  onPressed: empty
                      ? null
                      : () => _copy(
                          masterlist.toSummaryText(
                            generatedAt: (widget.now ?? DateTime.now)(),
                          ),
                          'Summary copied',
                        ),
                  icon: const Icon(Icons.notes_rounded, size: 18),
                  label: const Text('Copy summary'),
                ),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topLeft,
              child: _toast == null
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Semantics(
                        liveRegion: true,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.check_circle_rounded,
                              size: 18,
                              color: palette.brand,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _toast!,
                                style: AppTypography.style(
                                  AppTextRole.bodyEmphasis,
                                  fontSize: 13,
                                  color: palette.textPrimary,
                                  height: 1.4,
                                  letterSpacing: 0,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(
    BuildContext context, {
    required String label,
    required bool selected,
    required VoidCallback onSelected,
  }) {
    final palette = context.colors;
    return ChoiceChip(
      label: Text(
        label,
        style: AppTypography.style(
          AppTextRole.label,
          fontSize: 13,
          color: selected ? palette.onInverseSurface : palette.textPrimary,
          height: 1.2,
          letterSpacing: 0,
        ),
      ),
      selected: selected,
      showCheckmark: false,
      selectedColor: palette.inverseSurface,
      backgroundColor: palette.surface,
      side: BorderSide(
        color: selected ? palette.inverseSurface : palette.cardBorder,
      ),
      onSelected: (_) => onSelected(),
    );
  }

  Widget _sectionTitle(BuildContext context, String text) => Text(
    text,
    style: AppTypography.style(
      AppTextRole.sectionTitle,
      fontSize: 15,
      color: context.colors.textPrimary,
      height: 1.3,
    ),
  );

  Widget _emptyState(BuildContext context) {
    final palette = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _boxDecoration(palette),
      child: Text(
        _approvedOnly
            ? 'No approved or awarded applications yet. Switch to “All '
                  'submitted” to see everyone who applied.'
            : 'No submitted applications yet. Students who apply to your '
                  'programs will appear here.',
        style: AppTypography.style(
          AppTextRole.body,
          fontSize: 14,
          color: palette.textSupporting,
          height: 1.5,
          letterSpacing: 0,
        ),
      ),
    );
  }

  BoxDecoration _boxDecoration(ScholarisColors palette) => BoxDecoration(
    color: palette.surface,
    borderRadius: BorderRadius.circular(14),
    border: Border.all(color: palette.cardBorder),
  );

  Widget _metricStrip(BuildContext context, ProviderMasterlist m) {
    final palette = context.colors;
    return Container(
      decoration: _boxDecoration(palette),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _metric(context, 'Applicants', '${m.applicantCount}'),
            VerticalDivider(width: 1, color: palette.divider),
            _metric(context, 'Approved', '${m.approvedCount}'),
            VerticalDivider(width: 1, color: palette.divider),
            _metric(context, 'Committed ₱', _pesoNumber(m.committedPesos)),
          ],
        ),
      ),
    );
  }

  Widget _metric(BuildContext context, String label, String value) {
    final palette = context.colors;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.style(
                AppTextRole.caption,
                fontSize: 12,
                color: palette.textSupporting,
                height: 1.3,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: AppTypography.style(
                  AppTextRole.metric,
                  fontSize: 20,
                  color: palette.textPrimary,
                  height: 1.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _barangayTable(BuildContext context, List<BarangayBreakdown> rows) =>
      _table(
        context,
        headers: const ['Barangay', 'Applicants', 'Approved', 'Committed ₱'],
        flexes: const [5, 3, 3, 4],
        rows: [
          for (final r in rows)
            [
              r.barangay,
              '${r.applicantCount}',
              '${r.approvedCount}',
              _pesoNumber(r.committedPesos),
            ],
        ],
      );

  Widget _schoolTable(BuildContext context, List<SchoolBreakdown> rows) =>
      _table(
        context,
        headers: const ['School', 'Applicants', 'Approved'],
        flexes: const [6, 3, 3],
        rows: [
          for (final r in rows)
            [r.school, '${r.applicantCount}', '${r.approvedCount}'],
        ],
      );

  Widget _table(
    BuildContext context, {
    required List<String> headers,
    required List<int> flexes,
    required List<List<String>> rows,
  }) {
    final palette = context.colors;
    Widget line(List<String> cells, {required bool header}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < cells.length; i++)
            Expanded(
              flex: flexes[i],
              child: Padding(
                padding: EdgeInsets.only(left: i == 0 ? 0 : 8),
                child: Text(
                  cells[i],
                  maxLines: header ? 2 : 3,
                  overflow: TextOverflow.ellipsis,
                  textAlign: i == 0 ? TextAlign.start : TextAlign.end,
                  style: AppTypography.style(
                    header ? AppTextRole.label : AppTextRole.body,
                    fontSize: header ? 12 : 13,
                    color: header
                        ? palette.textSupporting
                        : palette.textPrimary,
                    height: 1.35,
                    letterSpacing: 0,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    return Container(
      decoration: _boxDecoration(palette),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            color: palette.surfaceSubtle,
            child: line(headers, header: true),
          ),
          for (final r in rows) ...[
            Divider(height: 1, color: palette.divider),
            line(r, header: false),
          ],
        ],
      ),
    );
  }

  /// `1,234,567.50` — pesos without a currency prefix (column headers say ₱).
  static String _pesoNumber(double amount) =>
      formatPesos(amount).replaceFirst('PHP ', '');
}
