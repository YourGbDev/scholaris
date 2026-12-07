// "Confirm award and schedule disbursement" dialog. Same writes as before:
// insert the disbursement, advance the application to awarded, record the
// status history, and notify the student.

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
    setState(() {
      _busy = true;
      _error = null;
    });
    final item = widget.item;
    try {
      final supabase = Supabase.instance.client;
      // Admin-only RPC (migration 0051): checks an active admin, locks the
      // application and validates its status, recipient and scholarship.
      await supabase.rpc('record_disbursement', params: {
        'p_application_id': item.id,
        'p_scholarship_id': item.scholarshipId,
        'p_recipient_id': item.userId,
        'p_amount': item.scholarshipAmount ?? 0,
        'p_status': 'pending',
        'p_payment_method': _method,
        'p_reference_number':
            _reference.text.trim().isEmpty ? null : _reference.text.trim(),
        'p_notes': _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      });

      // Officially advance the application from approved to awarded
      // (migration 0009 admin policy).
      try {
        await supabase
            .from('applications')
            .update({
              'status': 'awarded',
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('id', item.id);
      } catch (appErr) {
        debugPrint('[ApplicationsOversight] Award update note: $appErr');
      }

      // Status history ledger.
      try {
        await supabase.from('application_status_history').insert({
          'application_id': item.id,
          'changed_by': supabase.auth.currentUser?.id,
          'from_status': 'approved',
          'to_status': 'awarded',
          'remarks':
              'Award officially confirmed and disbursement scheduled by administrator',
        });
      } catch (_) {}

      // Persistent notification for the student.
      try {
        final title = item.scholarshipTitle ?? 'Scholarship';
        await supabase.from('notifications').insert({
          'user_id': item.userId,
          'title': 'Scholarship Officially Awarded! 🎓',
          'message':
              'Congratulations! Your grant for "$title" has been officially confirmed by the administration and disbursement is scheduled.',
          'type': 'application_update',
          'target_id': item.id,
        });
      } catch (_) {}

      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Failed to confirm award and disbursement: $e';
        });
      }
    }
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
