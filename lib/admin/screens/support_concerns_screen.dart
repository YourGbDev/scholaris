import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_format.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_tokens.dart';
import 'package:scholaris/shared/theme/scholaris_colors.dart';

import '../../features/admin/presentation/admin_applicants_provider.dart';
import '../../features/provider/models/support_ledger.dart';
import '../../features/provider/presentation/widgets/support_payment_correction.dart';
import '../../features/provider/presentation/widgets/support_payment_times.dart';
import '../../features/provider/repositories/support_concern_repository.dart';
import '../../features/provider/repositories/support_repository.dart';

/// Plain-language label for a stored concern category or status. Never
/// returns raw snake_case.
String adminConcernLabel(Object? raw, [Map<String, String> known = const {}]) {
  final key = raw?.toString() ?? '';
  if (key.isEmpty) return 'Not recorded';
  final hit = known[key] ?? supportConcernCategories[key];
  if (hit != null) return hit;
  final words = key.replaceAll('_', ' ').trim();
  return words.isEmpty
      ? 'Not recorded'
      : '${words[0].toUpperCase()}${words.substring(1)}';
}

/// Status label + badge tone shared by safety reports and support concerns.
(String, WsTone) adminConcernStatus(Object? raw) => switch (raw) {
  'open' => ('Open', WsTone.warning),
  'under_review' => ('Under review', WsTone.info),
  'resolved' => ('Resolved', WsTone.success),
  'dismissed' => ('Dismissed', WsTone.muted),
  _ => (adminConcernLabel(raw), WsTone.neutral),
};

/// "Nov 6, 9:42 AM" (local time). "Not recorded" when missing.
String adminStamp(DateTime? value) {
  if (value == null) return 'Not recorded';
  final d = value.toLocal();
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '${wsShortDate(d)}, $h:$m ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// Student names by profile id, when the profile list is available.
Map<String, String> adminProfileNames(WidgetRef ref) {
  final profiles = ref.watch(adminApplicantsProvider).valueOrNull;
  if (profiles == null) return const {};
  return {
    for (final p in profiles)
      if (p.fullName.trim().isNotEmpty) p.id: p.fullName.trim(),
  };
}

/// Standalone Support concerns page (also used by the dev preview).
class SupportConcernsScreen extends ConsumerWidget {
  const SupportConcernsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => const WsPage(
    children: [
      WsPageHeader(
        title: 'Support concerns',
        subtitle:
            'Private student reports and provider payment review requests.',
      ),
      SizedBox(height: WsSpace.x8),
      SupportConcernsBody(),
    ],
  );
}

/// The concern list itself, so Reports & safety can embed it.
class SupportConcernsBody extends ConsumerWidget {
  const SupportConcernsBody({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final concerns = ref.watch(supportConcernsProvider(null));
    final names = adminProfileNames(ref);
    return concerns.when(
      loading: () => const WsLoadingRows(),
      error: (_, _) => WsError(
        message: 'Could not load concerns.',
        onRetry: () => ref.invalidate(supportConcernsProvider(null)),
      ),
      data: (rows) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Review the facts and update the reporter. Requests do not '
            'automatically change access, decisions or payments.',
            style: WsText.small(context.adapt(WsColors.n500)),
          ),
          const SizedBox(height: WsSpace.x3),
          if (rows.isEmpty)
            Container(
              decoration: wsPanel(context: context),
              child: const WsEmpty(
                title: 'No support concerns',
                message: 'No support concerns have been reported.',
              ),
            )
          else
            WsList(
              children: [
                for (final row in rows)
                  _ConcernRow(
                    key: ValueKey(row['id']),
                    row: row,
                    reporterName: names[row['reporter_id']],
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _ConcernRow extends ConsumerStatefulWidget {
  const _ConcernRow({super.key, required this.row, this.reporterName});
  final Map<String, dynamic> row;
  final String? reporterName;
  @override
  ConsumerState<_ConcernRow> createState() => _ConcernRowState();
}

class _ConcernRowState extends ConsumerState<_ConcernRow> {
  bool _busy = false;
  bool _expanded = false;

  Future<void> _update(String status) async {
    final providerRequest =
        widget.row['category'] == 'payment_record_correction';
    final result = await showDialog<String>(
      context: context,
      barrierColor: const Color(0x40171717),
      builder: (ctx) => _ConcernUpdateDialog(
        status: status,
        providerRequest: providerRequest,
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(supportConcernRepositoryProvider)
          .review(widget.row['id'] as String, status, result);
      ref.invalidate(supportConcernsProvider(null));
      ref.invalidate(
        supportConcernsProvider(widget.row['application_id'] as String),
      );
    } catch (_) {
      if (mounted) {
        showWsToast(
          context,
          'Could not update the concern. Refresh before retrying.',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    final closed = ['resolved', 'dismissed'].contains(row['status']);
    final (statusLabel, tone) = adminConcernStatus(row['status']);
    final title = row['category'] == 'payment_record_correction'
        ? 'Provider payment correction request'
        : adminConcernLabel(row['category']);
    final received = DateTime.tryParse(row['created_at']?.toString() ?? '');
    final appId = row['application_id']?.toString() ?? '';
    final reporter = widget.reporterName ?? 'Not recorded';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WsRow(
          onTap: () => setState(() => _expanded = !_expanded),
          semanticLabel: title,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: WsText.rowTitle(context.adapt(WsColors.n900))),
                    const SizedBox(height: 2),
                    Text(
                      'Reporter: $reporter'
                      '${received == null ? '' : ' · ${adminStamp(received)}'}',
                      style: WsText.small(context.adapt(WsColors.n500)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: WsSpace.x3),
              WsBadge(statusLabel, tone: tone),
              const SizedBox(width: WsSpace.x2),
              Icon(
                _expanded
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded,
                size: 18,
                color: context.adapt(WsColors.n400),
              ),
            ],
          ),
        ),
        if (_expanded)
          Container(
            color: context.adapt(WsColors.n50),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appId.isEmpty
                      ? 'Application: Not recorded'
                      : 'Application on file',
                  style: WsText.small(context.adapt(WsColors.n500)),
                ),
                const SizedBox(height: WsSpace.x3),
                SelectableText(
                  (row['description'] as String?) ?? 'Description unavailable',
                  style: WsText.body(context.adapt(WsColors.n700)),
                ),
                if (row['resolution_note'] != null)
                  Padding(
                    padding: const EdgeInsets.only(top: WsSpace.x3),
                    child: Text(
                      'Latest update: ${row['resolution_note']}',
                      style: WsText.rowTitle(context.adapt(WsColors.n900)),
                    ),
                  ),
                if (!closed) ...[
                  const SizedBox(height: WsSpace.x4),
                  Wrap(
                    spacing: WsSpace.x2,
                    runSpacing: WsSpace.x2,
                    children: [
                      WsButton(
                        label: 'Start review',
                        small: true,
                        onPressed: _busy ? null : () => _update('under_review'),
                      ),
                      WsButton(
                        label: 'Resolve',
                        small: true,
                        variant: WsButtonVariant.primary,
                        busy: _busy,
                        onPressed: _busy ? null : () => _update('resolved'),
                      ),
                      WsButton(
                        label: 'Close without action',
                        small: true,
                        variant: WsButtonVariant.ghost,
                        onPressed: _busy ? null : () => _update('dismissed'),
                      ),
                    ],
                  ),
                ],
                if (appId.isNotEmpty)
                  _ConcernPayments(
                    application: appId,
                    paymentId: row['payment_id'] as String?,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ConcernUpdateDialog extends StatefulWidget {
  const _ConcernUpdateDialog({
    required this.status,
    required this.providerRequest,
  });
  final String status;
  final bool providerRequest;
  @override
  State<_ConcernUpdateDialog> createState() => _ConcernUpdateDialogState();
}

class _ConcernUpdateDialogState extends State<_ConcernUpdateDialog> {
  final _form = GlobalKey<FormState>();
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _save() {
    if (_form.currentState!.validate()) {
      Navigator.pop(context, _note.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final audience = widget.providerRequest ? 'provider' : 'student';
    return WsDialog(
      title: widget.status == 'under_review'
          ? 'Start review'
          : widget.status == 'resolved'
          ? 'Resolve concern'
          : 'Close without action',
      subtitle:
          'This update is visible to the $audience. It does not '
          'automatically suspend a provider or reverse a payment.',
      footer: [
        WsButton(label: 'Cancel', onPressed: () => Navigator.pop(context)),
        WsButton(
          label: 'Save update',
          variant: WsButtonVariant.primary,
          onPressed: _save,
        ),
      ],
      child: Form(
        key: _form,
        child: TextFormField(
          controller: _note,
          minLines: 3,
          maxLines: 5,
          maxLength: 1000,
          style: WsText.body(context.adapt(WsColors.n900)),
          decoration: wsInputDecoration(hint: 'Explain the next step or outcome', context: context)
              .copyWith(
                labelText: widget.providerRequest
                    ? 'Update for provider'
                    : 'Update for student',
                labelStyle: WsText.small(context.adapt(WsColors.n500)),
              ),
          validator: (v) => (v?.trim().length ?? 0) < 10
              ? 'Include at least 10 characters'
              : null,
        ),
      ),
    );
  }
}

class _ConcernPayments extends ConsumerWidget {
  const _ConcernPayments({required this.application, this.paymentId});
  final String application;
  final String? paymentId;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(supportLedgerProvider)
      .when(
        loading: () => Padding(
          padding: const EdgeInsets.only(top: WsSpace.x4),
          child: Text(
            'Loading related payment records…',
            style: WsText.small(context.adapt(WsColors.n500)),
          ),
        ),
        error: (_, _) => Padding(
          padding: const EdgeInsets.only(top: WsSpace.x4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: WsButton(
              label: 'Payment records unavailable. Retry',
              small: true,
              onPressed: () => ref.invalidate(supportLedgerProvider),
            ),
          ),
        ),
        data: (ledger) {
          final payments = ledger.payments
              .where(
                (p) =>
                    p['application_id'] == application &&
                    (paymentId == null || p['id'] == paymentId),
              )
              .toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: WsSpace.x4),
              Divider(height: 1, color: context.adapt(WsColors.n200)),
              const SizedBox(height: WsSpace.x4),
              Text(
                paymentId == null
                    ? 'Related payment records'
                    : 'Requested payment record',
                style: WsText.section(context.adapt(WsColors.n950)),
              ),
              if (payments.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: WsSpace.x2),
                  child: Text(
                    'No recorded support payments for this application.',
                    style: WsText.small(context.adapt(WsColors.n500)),
                  ),
                ),
              for (final p in payments)
                Padding(
                  padding: const EdgeInsets.only(top: WsSpace.x3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableText(
                        'Payment ID: ${p['id']}',
                        style: WsText.small(context.adapt(WsColors.n500)),
                      ),
                      Text(
                        '${supportMoney((p['amount_cents'] as num).toInt())} · ${p['reference']}',
                        style: WsText.tabular(WsText.body(context.adapt(WsColors.n700))),
                      ),
                      Text(
                        p['received_at'] == null
                            ? 'Student receipt not confirmed'
                            : 'Student confirmed receipt',
                        style: WsText.small(context.adapt(WsColors.n500)),
                      ),
                      SupportPaymentTimes(payment: p),
                      SupportPaymentCorrection(payment: p, admin: true),
                    ],
                  ),
                ),
            ],
          );
        },
      );
}
