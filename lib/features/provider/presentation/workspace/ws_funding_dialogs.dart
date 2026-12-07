// Funding dialogs: award and release status, ledger detail, compliance
// policy. All share WsDialog. Providers cannot award or record payouts
// (platform-admin only), so these dialogs report status and never write.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';

import 'ws_components.dart';
import 'ws_format.dart';
import 'ws_funding_table.dart';
import 'ws_tokens.dart';

String get _academicYear =>
    'AY ${DateTime.now().year}–${DateTime.now().year + 1} • Semester 1';

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 9),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 140, child: Text(label, style: WsText.small(context.adapt(WsColors.n500)))),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: WsText.tabular(WsText.body(context.adapt(WsColors.n900))),
          ),
        ),
      ],
    ),
  );
}

class _DetailList extends StatelessWidget {
  const _DetailList(this.rows);
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < rows.length; i++) ...[
        if (i > 0) Divider(height: 1, color: context.adapt(WsColors.n100)),
        _DetailRow(rows[i].$1, rows[i].$2),
      ],
    ],
  );
}

void showFundingPolicyDialog(BuildContext context) {
  showDialog<void>(
    context: context,
    barrierColor: const Color(0x40171717),
    builder: (ctx) => WsDialog(
      title: 'CHED & BIR liquidation protocol',
      subtitle: 'Statutory Philippine higher education grant compliance',
      width: 540,
      footer: [
        WsButton.primary(label: 'Understood', onPressed: () => Navigator.of(ctx).pop()),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('1. Direct matriculation settlement', style: WsText.rowTitle(context.adapt(WsColors.n900))),
          const SizedBox(height: 4),
          Text(
            'Tuition disbursements (Tranche 1) are remitted directly to accredited Philippine higher education institutions via institutional bank transfer against official registrar billing assessment forms.',
            style: WsText.body(context.adapt(WsColors.n600)),
          ),
          const SizedBox(height: 16),
          Text('2. Living allowance & device stipends', style: WsText.rowTitle(context.adapt(WsColors.n900))),
          const SizedBox(height: 4),
          Text(
            'Subsequent student tranches are disbursed directly to confirmed scholar bank accounts upon certified midterm enrollment verification and minimum passing grade maintenance (GWA ≥ 2.0).',
            style: WsText.body(context.adapt(WsColors.n600)),
          ),
        ],
      ),
    ),
  );
}

void showFundingLedgerDialog(
  BuildContext context, {
  required FundingRecord record,
  required int trancheAmount,
  required VoidCallback onPrint,
}) {
  // Ledger rows follow the record's real status. A payout is only recorded
  // by a platform administrator once the grant is awarded; before that the
  // workspace must not describe money as released or receipts as verified.
  final released = record.released;
  showDialog<void>(
    context: context,
    barrierColor: const Color(0x40171717),
    builder: (ctx) => WsDialog(
      title: record.name,
      subtitle: '${record.appCode} • ${record.school} (${record.course})',
      footer: [
        WsButton(
          label: 'Print voucher',
          icon: Icons.print_outlined,
          onPressed: () {
            Navigator.of(ctx).pop();
            onPrint();
          },
        ),
        WsButton.primary(label: 'Close ledger', onPressed: () => Navigator.of(ctx).pop()),
      ],
      child: _DetailList([
        ('Grant program', record.programTitle),
        ('Academic year cycle', _academicYear),
        (
          'Tranche 1 (tuition)',
          '${wsPeso(trancheAmount)} • ${released ? 'Released' : 'Awaiting platform award'}',
        ),
        ('Settlement channel', 'Direct institutional bank transfer'),
        (
          'Liquidation receipt',
          released ? 'Ref #${record.shortId}' : 'Not yet recorded',
        ),
        ('Tranche 2 (midterm)', '${wsPeso(trancheAmount)} • Scheduled'),
        ('Disbursement account', 'Accredited institutional bank account'),
        ('Total committed award', wsPeso(trancheAmount * 2)),
      ]),
    ),
  );
}

/// Explains how an approved grant becomes awarded and paid out.
///
/// Providers cannot do this themselves: `approved → awarded` is a
/// platform-admin transition (0025/0051 RLS) and `public.disbursements`
/// accepts writes only through the admin-only `record_disbursement` RPC
/// (0051). This dialog therefore states the real status and the next step
/// instead of attempting writes that the backend rejects.
void showFundingAuthorizeDialog(
  BuildContext pageContext, {
  required FundingRecord record,
  required int trancheAmount,
}) {
  showDialog<void>(
    context: pageContext,
    barrierColor: const Color(0x40171717),
    builder: (ctx) => _AwardStatusDialog(
      record: record,
      trancheAmount: trancheAmount,
    ),
  );
}

class _AwardStatusDialog extends StatelessWidget {
  const _AwardStatusDialog({
    required this.record,
    required this.trancheAmount,
  });
  final FundingRecord record;
  final int trancheAmount;

  @override
  Widget build(BuildContext context) {
    final r = record;
    final p = r.profile;
    final school = (p.school?.trim().isNotEmpty ?? false) ? p.school!.trim() : 'School not provided';
    final course = p.course.trim().isNotEmpty ? p.course.trim() : 'Course not provided';
    return WsDialog(
      title: 'Award and release status',
      subtitle: 'Recorded by a Scholaris platform administrator',
      width: 540,
      footer: [
        WsButton.primary(
          label: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _DetailList([
            ('Scholar', r.name),
            ('Academic institution', '$school ($course)'),
            ('Scholarship program', r.scholarship?.title ?? 'Program unavailable'),
            ('Academic cycle', _academicYear),
            ('Application status', 'Approved • awaiting platform award'),
            ('Planned first tranche', wsPeso(trancheAmount)),
          ]),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.adapt(WsColors.n50),
              borderRadius: BorderRadius.circular(WsRadius.control),
              border: Border.all(color: context.adapt(WsColors.n200)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 16, color: context.adapt(WsColors.n500)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Your approval is saved. Marking the grant as awarded and recording a payout are done by a Scholaris platform administrator, so this workspace does not release money or record disbursements. This scholar moves to Released once the award is recorded.',
                    style: WsText.small(context.adapt(WsColors.n600)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
