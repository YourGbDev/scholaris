import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../repositories/support_repository.dart';
import '../workspace/ws_components.dart';
import '../workspace/ws_tokens.dart';

class SupportPaymentCorrection extends ConsumerStatefulWidget {
  const SupportPaymentCorrection({
    super.key,
    required this.payment,
    this.admin = false,
  });
  final Map<String, dynamic> payment;
  final bool admin;
  @override
  ConsumerState<SupportPaymentCorrection> createState() =>
      _SupportPaymentCorrectionState();
}

class _SupportPaymentCorrectionState
    extends ConsumerState<SupportPaymentCorrection> {
  bool _busy = false;

  OutlineInputBorder _errorBorder(BuildContext context) => OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(WsRadius.control)),
    borderSide: BorderSide(color: context.adapt(WsColors.red600)),
  );

  Future<void> _correct({bool request = false}) async {
    var reason = '';
    final form = GlobalKey<FormState>();
    final value = await showDialog<String>(
      context: context,
      barrierColor: const Color(0x40171717),
      builder: (ctx) => WsDialog(
        title: request
            ? 'Request platform review'
            : 'Correct this payment record?',
        subtitle: request
            ? 'Ask platform admins to review this specific confirmed payment. The record and totals stay unchanged until reviewed. This request does not reveal private student reports.'
            : 'The original entry stays in history and will no longer count as sent. The student is notified. This does not reverse a transfer or issue a refund.',
        width: 460,
        footer: [
          WsButton(label: 'Keep record', onPressed: () => Navigator.pop(ctx)),
          WsButton(
            label: request ? 'Submit review request' : 'Mark entered in error',
            variant: request ? WsButtonVariant.primary : WsButtonVariant.danger,
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(ctx, reason.trim());
              }
            },
          ),
        ],
        child: Form(
          key: form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Reason for correction', style: WsText.label(context.adapt(WsColors.n700))),
              const SizedBox(height: 6),
              TextFormField(
                onChanged: (v) => reason = v,
                minLines: 2,
                maxLines: 4,
                maxLength: 500,
                style: WsText.body(context.adapt(WsColors.n900)),
                decoration: wsInputDecoration(context: context).copyWith(
                  helperText: request
                      ? 'Shared with platform admins. Do not include credentials.'
                      : 'Visible to the student. Do not include private credentials.',
                  helperMaxLines: 2,
                  helperStyle: WsText.small(context.adapt(WsColors.n500)),
                  errorMaxLines: 2,
                  errorStyle: WsText.small(context.adapt(WsColors.red700)),
                  errorBorder: _errorBorder(context),
                  focusedErrorBorder: _errorBorder(context),
                ),
                validator: (v) => (v?.trim().length ?? 0) < (request ? 10 : 5)
                    ? (request
                          ? 'Explain the request in at least 10 characters'
                          : 'Explain the correction in at least 5 characters')
                    : null,
              ),
            ],
          ),
        ),
      ),
    );

    if (value == null || !mounted) return;
    setState(() => _busy = true);
    try {
      if (request) {
        await ref
            .read(supportRepositoryProvider)
            .requestReview(widget.payment['id'] as String, value);
      } else {
        await ref
            .read(supportRepositoryProvider)
            .voidPayment(widget.payment['id'] as String, value);
      }
      ref.invalidate(supportLedgerProvider);
      if (mounted) {
        showWsToast(
          context,
          request
              ? 'Review request submitted. Your payment record is unchanged.'
              : 'Record corrected. No money was moved.',
        );
      }
    } catch (_) {
      if (mounted) {
        showWsToast(
          context,
          request
              ? 'Could not submit the review request. An open request may already exist for this application; contact the platform admin if needed.'
              : 'Could not correct this record. Refresh first; student-confirmed records require admin review.',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.payment['voided_at'] != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          'Entered in error: ${widget.payment['void_reason']}\nKept in history; excluded from sent totals.',
          style: WsText.small(context.adapt(WsColors.red700)),
        ),
      );
    }
    if (widget.payment['received_at'] != null && !widget.admin) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 6),
          Text(
            'Student-confirmed record. Corrections require platform review.',
            style: WsText.small(context.adapt(WsColors.n500)),
          ),
          const SizedBox(height: 8),
          WsButton(
            label: _busy ? 'Submitting…' : 'Request platform review',
            small: true,
            busy: _busy,
            onPressed: () => _correct(request: true),
          ),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: WsButton(
          label: _busy ? 'Correcting…' : 'Correct record',
          icon: Icons.edit_note_outlined,
          small: true,
          busy: _busy,
          onPressed: () => _correct(),
        ),
      ),
    );
  }
}
