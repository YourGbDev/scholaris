// Programs table (>= 1100px) and stacked rows (narrower) for the super-admin
// Programs screen.

import 'package:flutter/material.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_format.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_tokens.dart';

import '../widgets/admin_table_kit.dart';
import 'programs_model.dart';

enum ProgramAction { inspect, toggle, flag }

/// Content-width breakpoint for the table (roughly a 1280px window once the
/// sidebar and gutters are subtracted); narrower content uses stacked rows.
const double kProgramsTableWidth = 880;

Color _dotFor(String id) {
  final sum = id.codeUnits.fold<int>(0, (a, b) => a + b);
  return WsColors.programDots[sum % WsColors.programDots.length];
}

WsBadge programStatusBadge(ProgramRow r) => r.isActive
    ? const WsBadge('Active', tone: WsTone.success)
    : const WsBadge('Paused', tone: WsTone.muted);

List<AdminRowAction<ProgramAction>> _actions(ProgramRow r, bool busy) => [
  const AdminRowAction(
    ProgramAction.inspect,
    'View details',
    icon: Icons.visibility_outlined,
  ),
  AdminRowAction(
    ProgramAction.toggle,
    r.isActive ? 'Pause program' : 'Activate program',
    icon: r.isActive ? Icons.pause_circle_outline : Icons.play_circle_outline,
    danger: r.isActive,
    enabled: !busy,
  ),
  const AdminRowAction(
    ProgramAction.flag,
    'Flag for review',
    icon: Icons.flag_outlined,
  ),
];

class ProgramsTable extends StatelessWidget {
  const ProgramsTable({
    super.key,
    required this.rows,
    required this.sortKey,
    required this.ascending,
    required this.onSort,
    required this.onAction,
    required this.busyIds,
  });

  final List<ProgramRow> rows;
  final ProgramSortKey? sortKey;
  final bool ascending;
  final ValueChanged<ProgramSortKey> onSort;
  final void Function(ProgramRow row, ProgramAction action) onAction;
  final Set<String> busyIds;

  static const _pad = EdgeInsets.symmetric(horizontal: 20, vertical: 12);

  Widget _header() {
    AdminHeaderCell cell(String l, ProgramSortKey? k, {bool end = false}) =>
        AdminHeaderCell(
          label: l,
          alignEnd: end,
          sorted: k != null && sortKey == k,
          ascending: ascending,
          onSort: k == null ? null : () => onSort(k),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Row(
        children: [
          Expanded(flex: 5, child: cell('Program', ProgramSortKey.title)),
          Expanded(flex: 3, child: cell('Provider', null)),
          Expanded(
            flex: 2,
            child: cell('Amount', ProgramSortKey.amount, end: true),
          ),
          Expanded(flex: 1, child: cell('Slots', null, end: true)),
          Expanded(flex: 2, child: cell('Deadline', ProgramSortKey.deadline)),
          Expanded(
            flex: 2,
            child: cell('Applications', ProgramSortKey.applications, end: true),
          ),
          Expanded(flex: 2, child: Align(alignment: Alignment.centerLeft, child: cell('Status', null))),
          const SizedBox(width: 28),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => WsList(
    header: _header(),
    children: [
      for (final r in rows)
        WsRow(
          padding: _pad,
          onTap: () => onAction(r, ProgramAction.inspect),
          semanticLabel: 'View ${r.scholarship.title}',
          child: Row(
            children: [
              Expanded(
                flex: 5,
                child: Row(
                  children: [
                    WsDot(color: _dotFor(r.id), size: 8),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        r.scholarship.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: WsText.rowTitle(),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(flex: 3, child: _ProviderCell(r)),
              Expanded(
                flex: 2,
                child: Text(
                  wsPeso(r.scholarship.amount),
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WsText.tabular(WsText.body(WsColors.n900)),
                ),
              ),
              Expanded(
                flex: 1,
                child: Text(
                  r.scholarship.slots == null ? '-' : '${r.scholarship.slots}',
                  textAlign: TextAlign.end,
                  style: WsText.tabular(WsText.body()),
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  wsShortDate(r.scholarship.deadline),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WsText.tabular(
                    WsText.body(r.isClosed ? WsColors.n400 : WsColors.n700),
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  '${r.demand}',
                  textAlign: TextAlign.end,
                  style: WsText.tabular(WsText.body()),
                ),
              ),
              Expanded(
                flex: 2,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: programStatusBadge(r),
                ),
              ),
              AdminRowMenu<ProgramAction>(
                tooltip: 'Actions for ${r.scholarship.title}',
                actions: _actions(r, busyIds.contains(r.id)),
                onSelected: (a) => onAction(r, a),
              ),
            ],
          ),
        ),
    ],
  );
}

class _ProviderCell extends StatelessWidget {
  const _ProviderCell(this.row);
  final ProgramRow row;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Flexible(
        child: Text(
          row.providerName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: WsText.body(
            row.providerName == kNotRecorded ? WsColors.n400 : WsColors.n700,
          ),
        ),
      ),
      if (row.verified) ...[
        const SizedBox(width: 4),
        const Tooltip(
          message: 'Approved provider',
          child: Icon(
            Icons.verified_outlined,
            size: 14,
            color: WsColors.brand500,
          ),
        ),
      ],
    ],
  );
}

/// Stacked rows for widths below the table breakpoint.
class ProgramsStackedList extends StatelessWidget {
  const ProgramsStackedList({
    super.key,
    required this.rows,
    required this.onAction,
    required this.busyIds,
  });

  final List<ProgramRow> rows;
  final void Function(ProgramRow row, ProgramAction action) onAction;
  final Set<String> busyIds;

  @override
  Widget build(BuildContext context) => WsList(
    children: [
      for (final r in rows)
        WsRow(
          onTap: () => onAction(r, ProgramAction.inspect),
          semanticLabel: 'View ${r.scholarship.title}',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: WsDot(color: _dotFor(r.id), size: 8),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.scholarship.title, style: WsText.rowTitle()),
                        const SizedBox(height: 2),
                        _ProviderCell(r),
                      ],
                    ),
                  ),
                  AdminRowMenu<ProgramAction>(
                    tooltip: 'Actions for ${r.scholarship.title}',
                    actions: _actions(r, busyIds.contains(r.id)),
                    onSelected: (a) => onAction(r, a),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(left: 18),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    programStatusBadge(r),
                    Text(
                      wsPeso(r.scholarship.amount),
                      style: WsText.tabular(WsText.label(WsColors.n900)),
                    ),
                    Text(
                      r.scholarship.slots == null
                          ? 'Slots not recorded'
                          : wsPlural(r.scholarship.slots!, 'slot'),
                      style: WsText.small(),
                    ),
                    Text(
                      'Deadline ${wsShortDate(r.scholarship.deadline)}',
                      style: WsText.tabular(WsText.small()),
                    ),
                    Text(
                      wsPlural(r.demand, 'application'),
                      style: WsText.tabular(WsText.small()),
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
