// Dialogs for the super-admin Programs screen: program details and the
// "flag for review" form.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_format.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_tokens.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';

import '../widgets/admin_table_kit.dart';
import 'programs_model.dart';
import 'programs_table.dart';

/// Read-only program details. Resolves with the action the admin chose
/// (pause/activate or flag), or null when simply closed.
Future<ProgramAction?> showProgramDetails(BuildContext context, ProgramRow r) {
  final s = r.scholarship;
  return showDialog<ProgramAction>(
    context: context,
    barrierColor: const Color(0x40171717),
    builder: (ctx) => WsDialog(
      title: s.title,
      subtitle: r.providerName,
      width: 560,
      footer: [
        WsButton(label: 'Close', onPressed: () => Navigator.of(ctx).pop()),
        WsButton(
          label: 'Flag for review',
          icon: Icons.flag_outlined,
          onPressed: () => Navigator.of(ctx).pop(ProgramAction.flag),
        ),
        WsButton(
          label: s.isActive ? 'Pause program' : 'Activate program',
          variant: s.isActive ? WsButtonVariant.danger : WsButtonVariant.primary,
          onPressed: () => Navigator.of(ctx).pop(ProgramAction.toggle),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [programStatusBadge(r)]),
          const SizedBox(height: 8),
          AdminDetailRow('Program ID', s.id),
          AdminDetailRow('Provider', r.providerName,
              muted: r.providerName == kNotRecorded),
          AdminDetailRow(
            'Amount',
            '${wsPeso(s.amount)} ${s.formattedFrequency}',
          ),
          AdminDetailRow('Coverage', s.coverage),
          AdminDetailRow(
            'Slots',
            s.slots == null ? kNotRecorded : '${s.slots}',
            muted: s.slots == null,
          ),
          AdminDetailRow('Applications', '${r.demand}'),
          AdminDetailRow('Deadline', adminIsoDate(s.deadline)),
          AdminDetailRow('Minimum GWA', s.minGpa.toStringAsFixed(2)),
          if (s.maxMonthlyIncome != null)
            AdminDetailRow(
              'Income ceiling',
              '${wsPeso(s.maxMonthlyIncome!)} / month',
            ),
          AdminDetailRow(
            'Location',
            (s.locationRestriction?.isNotEmpty ?? false)
                ? s.locationRestriction!
                : 'Nationwide',
          ),
          if (s.requiredCourses != null && s.requiredCourses!.isNotEmpty)
            AdminDetailRow('Required courses', s.requiredCourses!.join(', ')),
          if (s.requiredYearLevels != null && s.requiredYearLevels!.isNotEmpty)
            AdminDetailRow(
              'Year levels',
              s.requiredYearLevels!.map((y) => 'Year $y').join(', '),
            ),
          if (s.description != null && s.description!.isNotEmpty) ...[
            const AdminGroupTitle('Description'),
            const SizedBox(height: 4),
            Text(s.description!, style: WsText.body(context.adapt(WsColors.n700))),
          ],
        ],
      ),
    ),
  );
}

/// Flag form. [onSubmit] performs the write and throws on failure; the dialog
/// stays open with the error shown so the admin can retry.
Future<bool> showFlagProgramDialog(
  BuildContext context, {
  required ProgramRow row,
  required Future<void> Function(String reason) onSubmit,
}) async {
  final done = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierColor: const Color(0x40171717),
    builder: (_) => _FlagDialog(row: row, onSubmit: onSubmit),
  );
  return done == true;
}

class _FlagDialog extends StatefulWidget {
  const _FlagDialog({required this.row, required this.onSubmit});
  final ProgramRow row;
  final Future<void> Function(String reason) onSubmit;

  @override
  State<_FlagDialog> createState() => _FlagDialogState();
}

class _FlagDialogState extends State<_FlagDialog> {
  final _reason = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final text = _reason.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Add a short reason so the follow-up is clear.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit(text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Could not save the flag. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => WsDialog(
    title: 'Flag for review',
    subtitle: widget.row.scholarship.title,
    width: 480,
    footer: [
      WsButton(
        label: 'Cancel',
        onPressed: _busy ? null : () => Navigator.of(context).pop(false),
      ),
      WsButton.primary(label: 'Submit flag', busy: _busy, onPressed: _submit),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Record a compliance notice for administrative follow-up. This is logged in the audit trail.',
          style: WsText.body(context.adapt(WsColors.n600)),
        ),
        const SizedBox(height: 16),
        Text('Reason', style: WsText.label(context.adapt(WsColors.n700))),
        const SizedBox(height: 6),
        TextField(
          controller: _reason,
          minLines: 3,
          maxLines: 5,
          autofocus: true,
          enabled: !_busy,
          style: WsText.body(context.adapt(WsColors.n900)),
          decoration: wsInputDecoration(
            context: context,
            hint: 'For example: quota allocation audit or residency clause inquiry',
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: WsText.small(context.adapt(WsColors.red700))),
        ],
      ],
    ),
  );
}
