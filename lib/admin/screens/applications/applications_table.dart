// Sortable applications table (wide) and stacked rows (narrow).

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:scholaris/features/admin/presentation/widgets/admin_table_kit.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_format.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_tokens.dart';

import 'application_panel.dart';
import 'application_record.dart';
import 'application_status.dart';

enum ApplicationSortKey { applicant, program, submitted, status }

/// A record with its provider resolved for display and filtering.
class ApplicationRow {
  const ApplicationRow(this.record, this.providerName);
  final ApplicationRecord record;
  final String providerName;

  String get applicantLabel => record.applicantName ?? 'Name not set';
  String get programLabel => record.scholarshipTitle ?? kApplicationNotRecorded;
}

int compareApplications(ApplicationRow a, ApplicationRow b, ApplicationSortKey k) {
  switch (k) {
    case ApplicationSortKey.applicant:
      return a.applicantLabel.toLowerCase().compareTo(b.applicantLabel.toLowerCase());
    case ApplicationSortKey.program:
      return a.programLabel.toLowerCase().compareTo(b.programLabel.toLowerCase());
    case ApplicationSortKey.submitted:
      final x = a.record.appliedAt;
      final y = b.record.appliedAt;
      if (x == null && y == null) return 0;
      if (x == null) return -1;
      if (y == null) return 1;
      return x.compareTo(y);
    case ApplicationSortKey.status:
      return applicationStatusLabel(a.record.status)
          .compareTo(applicationStatusLabel(b.record.status));
  }
}

/// Content width at which the table replaces stacked rows.
const double kApplicationsTableWidth = 760;

String _submitted(ApplicationRecord r) =>
    r.appliedAt == null ? 'Not submitted' : wsShortDate(r.appliedAt!);

class ApplicationsTable extends StatelessWidget {
  const ApplicationsTable({
    super.key,
    required this.rows,
    required this.sortKey,
    required this.ascending,
    required this.onSort,
    required this.onOpen,
  });

  final List<ApplicationRow> rows;
  final ApplicationSortKey? sortKey;
  final bool ascending;
  final ValueChanged<ApplicationSortKey> onSort;
  final ValueChanged<ApplicationRow> onOpen;

  @override
  Widget build(BuildContext context) {
    AdminHeaderCell cell(String l, ApplicationSortKey? k) => AdminHeaderCell(
      label: l,
      sorted: k != null && sortKey == k,
      ascending: ascending,
      onSort: k == null ? null : () => onSort(k),
    );
    return WsList(
      header: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Row(
          children: [
            Expanded(flex: 4, child: cell('Applicant', ApplicationSortKey.applicant)),
            Expanded(flex: 3, child: cell('Program', ApplicationSortKey.program)),
            Expanded(flex: 3, child: cell('Provider', null)),
            Expanded(flex: 2, child: cell('Submitted', ApplicationSortKey.submitted)),
            Expanded(flex: 2, child: cell('Status', ApplicationSortKey.status)),
            const SizedBox(width: 16),
          ],
        ),
      ),
      children: [
        for (final row in rows)
          WsRow(
            onTap: () => onOpen(row),
            semanticLabel: 'Open application from ${row.applicantLabel}',
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  flex: 4,
                  child: Row(
                    children: [
                      WsAvatar(name: row.record.applicantName ?? ''),
                      const SizedBox(width: 10),
                      Expanded(child: _Applicant(row)),
                    ],
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: _Muted(row.programLabel, missing: row.record.scholarshipTitle == null, strong: true),
                ),
                Expanded(
                  flex: 3,
                  child: _Muted(
                    row.providerName,
                    missing: row.providerName == kApplicationNotRecorded,
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    _submitted(row.record),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: WsText.tabular(
                      WsText.body(
                        row.record.appliedAt == null ? context.adapt(WsColors.n400) : context.adapt(WsColors.n700),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: StatusBadge(status: row.record.status),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: context.adapt(WsColors.n300),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Applicant extends StatelessWidget {
  const _Applicant(this.row);
  final ApplicationRow row;

  @override
  Widget build(BuildContext context) {
    final r = row.record;
    final sub = [
      r.school,
      applicationCourseYear(r.course, r.yearLevel),
    ].whereType<String>().join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          row.applicantLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: WsText.rowTitle(
            r.applicantName == null ? context.adapt(WsColors.n400) : context.adapt(WsColors.n900),
          ),
        ),
        if (sub.isNotEmpty)
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: WsText.small(context.adapt(WsColors.n500)),
          ),
      ],
    );
  }
}

class _Muted extends StatelessWidget {
  const _Muted(this.text, {required this.missing, this.strong = false});
  final String text;
  final bool missing;
  final bool strong;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 12),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: WsText.body(
        missing ? context.adapt(WsColors.n400) : (strong ? context.adapt(WsColors.n900) : context.adapt(WsColors.n700)),
      ),
    ),
  );
}

class ApplicationsStackedList extends StatelessWidget {
  const ApplicationsStackedList({
    super.key,
    required this.rows,
    required this.onOpen,
  });

  final List<ApplicationRow> rows;
  final ValueChanged<ApplicationRow> onOpen;

  @override
  Widget build(BuildContext context) => WsList(
    children: [
      for (final row in rows)
        WsRow(
          onTap: () => onOpen(row),
          semanticLabel: 'Open application from ${row.applicantLabel}',
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              WsAvatar(name: row.record.applicantName ?? ''),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Applicant(row),
                    const SizedBox(height: 6),
                    Text(
                      '${row.programLabel} · ${row.providerName}',
                      style: WsText.small(context.adapt(WsColors.n600)),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 12,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusBadge(status: row.record.status),
                        Text(
                          _submitted(row.record),
                          style: WsText.tabular(WsText.small(context.adapt(WsColors.n500))),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
    ],
  );
}
