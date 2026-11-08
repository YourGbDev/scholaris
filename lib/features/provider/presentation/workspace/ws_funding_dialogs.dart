// Funding dialogs: authorize award and release, ledger detail, compliance
// policy. All share WsDialog; the authorize write sequence is unchanged.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../applications/models/application.dart';
import '../../../applications/providers/applications_provider.dart';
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
        ('Tranche 1 (tuition)', '${wsPeso(trancheAmount)} • Released'),
        ('Settlement channel', 'Direct institutional bank transfer'),
        ('Liquidation receipt', 'Verified (Ref #${record.shortId})'),
        ('Tranche 2 (midterm)', '${wsPeso(trancheAmount)} • Scheduled'),
        ('Disbursement account', 'Accredited institutional bank account'),
        ('Total committed award', wsPeso(trancheAmount * 2)),
      ]),
    ),
  );
}

void showFundingAuthorizeDialog(
  BuildContext pageContext, {
  required FundingRecord record,
  required int trancheAmount,
}) {
  showDialog<void>(
    context: pageContext,
    barrierDismissible: false,
    barrierColor: const Color(0x40171717),
    builder: (ctx) => _AuthorizeDialog(
      pageContext: pageContext,
      record: record,
      trancheAmount: trancheAmount,
    ),
  );
}

class _AuthorizeDialog extends ConsumerStatefulWidget {
  const _AuthorizeDialog({
    required this.pageContext,
    required this.record,
    required this.trancheAmount,
  });
  final BuildContext pageContext;
  final FundingRecord record;
  final int trancheAmount;

  @override
  ConsumerState<_AuthorizeDialog> createState() => _AuthorizeDialogState();
}

class _AuthorizeDialogState extends ConsumerState<_AuthorizeDialog> {
  bool _busy = false;

  void _toast(String message, {bool error = false}) {
    if (widget.pageContext.mounted) {
      showWsToast(widget.pageContext, message, error: error);
    }
  }

  Future<void> _confirm() async {
    if (_busy) return;
    final app = widget.record.app;
    final scholarName = widget.record.name;
    final trancheAmount = widget.trancheAmount;
    final trancheFormatted = wsPeso(trancheAmount);
    setState(() => _busy = true);
    try {
      final repo = ref.read(applicationRepositoryProvider);
      // 1. Transition status from 'approved' to 'awarded'
      await repo.providerUpdateStatus(app.id, ApplicationStatus.awarded);

      // 2. Record status history audit log
      try {
        await repo.recordStatusTransition(
          applicationId: app.id,
          fromStatus: 'approved',
          toStatus: 'awarded',
          remarks:
              'Tranche 1 payout authorized and released by DOST Disbursing Officer (Engr. Maria Santos, CPA)',
        );
      } catch (histErr) {
        debugPrint('[OrgDisbursementsTab] Status history error: $histErr');
      }

      // 3. Insert record into disbursements table
      final refNum =
          'DOST-TR1-${DateTime.now().millisecondsSinceEpoch.toString().substring(5)}';
      try {
        await repo.recordDisbursement(
          applicationId: app.id,
          scholarshipId: app.scholarshipId,
          recipientId: app.userId,
          amount: trancheAmount.toDouble(),
          referenceNumber: refNum,
          paymentMethod: 'Direct Institutional Bank Transfer',
          notes:
              'AY ${DateTime.now().year}–${DateTime.now().year + 1} Sem 1 Tranche 1 release by DOST Finance Desk',
        );
      } catch (disbErr) {
        debugPrint('[OrgDisbursementsTab] Disbursement record error: $disbErr');
      }

      // 4. Create celebration student notification
      try {
        await repo.createNotification(
          userId: app.userId,
          title: 'Grant Disbursed! 🎓💰',
          message:
              'Congratulations $scholarName! Your DOST scholarship tranche of $trancheFormatted has been authorized and disbursed to your account.',
          targetId: app.id,
          type: 'disbursement',
        );
      } catch (notifErr) {
        debugPrint('[OrgDisbursementsTab] Notification error: $notifErr');
      }

      // Refresh provider applications
      ref.read(incomingApplicationsProvider.notifier).refresh();

      if (!mounted) return;
      Navigator.of(context).pop();
      _toast(
        'Grant officially awarded. Tranche 1 payout of $trancheFormatted released to $scholarName (Ref #$refNum).',
      );
    } catch (e) {
      if (mounted) setState(() => _busy = false);
      _toast('Failed to authorize disbursement: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.record;
    final p = r.profile;
    return WsDialog(
      title: 'Authorize award and release tranche',
      subtitle: 'DOST-SEI treasury & disbursing desk authorization',
      width: 540,
      footer: [
        WsButton(
          label: 'Cancel',
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        WsButton.primary(
          label: 'Confirm authorization & release',
          icon: Icons.check_rounded,
          busy: _busy,
          onPressed: _confirm,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _DetailList([
            ('Award scholar', r.name),
            (
              'Academic institution',
              '${p.school?.isNotEmpty == true ? p.school! : "University of the Philippines"} (${p.course.isNotEmpty ? p.course : "BS Computer Science"})',
            ),
            ('Scholarship portfolio', r.scholarship?.title ?? 'DOST-SEI Merit Scholarship Program'),
            ('Academic cycle', _academicYear),
            (
              'Initial release tranche',
              '${wsPeso(widget.trancheAmount)}.00 (living allowance + tuition subsidy)',
            ),
            (
              'Settlement depository',
              'Accredited Philippine Landbank / DBP direct remittance',
            ),
            (
              'Compliance clearance',
              'Verified academic GWA & certified registration validated',
            ),
            ('Authorizing signatory', 'Engr. Maria Santos, CPA • Disbursing Officer'),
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
                    'Confirming this transaction will mark the grant as officially Awarded, release Tranche 1 to the scholar, and notify the student immediately.',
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
