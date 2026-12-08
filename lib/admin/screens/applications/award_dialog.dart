// "Confirm award and schedule disbursement" dialog. All writes (released
// disbursement, approved -> awarded, status history, student notification)
// happen atomically in the award_application RPC (migration 0057).

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:scholaris/features/admin/presentation/widgets/admin_table_kit.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_format.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_tokens.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'application_record.dart';

/// Resolves true once the disbursement was created.
Future<bool> showAwardDialog(BuildContext context, ApplicationRecord item) async {
  final done = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierColor: const Color(0x40171717),
    builder: (_) => _AwardDialog(item: item),
  );
  return done == true;
}

class _AwardDialog extends StatefulWidget {
  const _AwardDialog({required this.item});
  final ApplicationRecord item;

  @override
  State<_AwardDialog> createState() => _AwardDialogState();
}

class _AwardDialogState extends State<_AwardDialog> {
  static const _methods = [
    ('gcash', 'GCash'),
    ('bank_transfer', 'Bank transfer'),
    ('cash', 'Cash'),
    ('check', 'Check'),
  ];

  String _method = 'gcash';
  final _reference = TextEditingController();
  final _notes = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _reference.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final item = widget.item;
    final amount = item.scholarshipAmount;
    if (amount == null || amount <= 0) {
      setState(() => _error =
          'This scholarship has no award amount recorded. Add a positive amount to the scholarship before confirming the award.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Admin-only RPC (migration 0057): one transaction that checks an
      // active admin, locks the approved application, records the released
      // disbursement, advances it to awarded, writes the status history and
      // notifies the student. Any failure rolls every write back.
      await Supabase.instance.client.rpc('award_application', params: {
        'p_application_id': item.id,
        'p_amount': amount,
        'p_payment_method': _method,
        'p_reference_number':
            _reference.text.trim().isEmpty ? null : _reference.text.trim(),
        'p_notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      debugPrint('[ApplicationsOversight] award_application failed: $e');
      if (mounted) {
        setState(() {
          _busy = false;
          _error = _awardErrorMessage(e);
        });
      }
    }
  }

  static String _awardErrorMessage(Object e) {
    if (e is PostgrestException) {
      switch (e.code) {
        case '42501':
          return 'Only an active administrator can confirm awards. Sign in again with an administrator account.';
        case 'P0002':
          return 'This application no longer exists. Refresh the list and try again.';
        case '23514':
          return 'Only approved applications can be awarded. This application may already have been awarded or changed. Refresh the list.';
        case '22023':
          return 'The award amount must be greater than zero.';
        case '23505':
          return 'A disbursement has already been recorded for this application.';
      }
    }
    return 'Could not confirm the award. Check your connection and try again.';
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return WsDialog(
      title: 'Confirm Award & Schedule Disbursement',
      width: 520,
      footer: [
        WsButton(
          label: 'Cancel',
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        WsButton.primary(
          label: 'Confirm disbursement',
          busy: _busy,
          onPressed: _submit,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: context.adapt(WsColors.n50),
              borderRadius: BorderRadius.circular(WsRadius.control),
              border: Border.all(color: context.adapt(WsColors.n200)),
            ),
            child: Column(
              children: [
                AdminDetailRow(
                  'Recipient',
                  item.applicantName ?? kApplicationNotRecorded,
                  muted: item.applicantName == null,
                ),
                AdminDetailRow(
                  'Scholarship',
                  item.scholarshipTitle ?? kApplicationNotRecorded,
                  muted: item.scholarshipTitle == null,
                ),
                AdminDetailRow(
                  'Amount',
                  item.scholarshipAmount == null
                      ? kApplicationNotRecorded
                      : wsPeso(item.scholarshipAmount!),
                  muted: item.scholarshipAmount == null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('Payment method', style: WsText.label(context.adapt(WsColors.n700))),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            initialValue: _method,
            isExpanded: true,
            isDense: true,
            style: WsText.body(context.adapt(WsColors.n900)),
            dropdownColor: context.adapt(Colors.white),
            decoration: wsInputDecoration(context: context),
            items: [
              for (final m in _methods)
                DropdownMenuItem(value: m.$1, child: Text(m.$2)),
            ],
            onChanged: _busy
                ? null
                : (v) {
                    if (v != null) setState(() => _method = v);
                  },
          ),
          const SizedBox(height: 14),
          Text('Reference number (optional)', style: WsText.label(context.adapt(WsColors.n700))),
          const SizedBox(height: 6),
          TextField(
            controller: _reference,
            enabled: !_busy,
            style: WsText.body(context.adapt(WsColors.n900)),
            decoration: wsInputDecoration(hint: 'For example GC-2026-XXXX', context: context),
          ),
          const SizedBox(height: 14),
          Text('Notes (optional)', style: WsText.label(context.adapt(WsColors.n700))),
          const SizedBox(height: 6),
          TextField(
            controller: _notes,
            enabled: !_busy,
            minLines: 2,
            maxLines: 4,
            style: WsText.body(context.adapt(WsColors.n900)),
            decoration: wsInputDecoration(
              hint: 'Internal disbursement notes or instructions',
              context: context,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: WsText.small(context.adapt(WsColors.red700))),
          ],
        ],
      ),
    );
  }
}
