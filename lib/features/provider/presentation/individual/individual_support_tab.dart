import 'package:scholaris/shared/theme/scholaris_colors.dart';
// Budget & support for individual providers: what you set aside, what you
// promised, and what you recorded as sent. Approving a student commits support
// but never moves money, and these records are not a bank balance.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/mascot_pose_view.dart';
import '../../../applications/models/application.dart';
import '../../../applications/providers/applications_provider.dart';
import '../../../scholarships/models/scholarship.dart';
import '../../models/support_ledger.dart';
import '../../providers/provider_scholarships_provider.dart';
import '../../repositories/support_repository.dart';
import '../widgets/support_payment_correction.dart';
import '../widgets/support_payment_times.dart';
import '../workspace/ws_components.dart';
import '../workspace/ws_format.dart';
import '../workspace/ws_settings_parts.dart' show SettingsInfoRow;
import '../workspace/ws_tokens.dart';

const double _kTableBreakpoint = 760;

class IndividualSupportTab extends ConsumerStatefulWidget {
  const IndividualSupportTab({super.key});

  @override
  ConsumerState<IndividualSupportTab> createState() =>
      _IndividualSupportTabState();
}

class _IndividualSupportTabState extends ConsumerState<IndividualSupportTab> {
  final _search = TextEditingController();
  final Set<String> _busy = {};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _retry() {
    ref.invalidate(supportLedgerProvider);
    ref.invalidate(providerScholarshipsProvider);
    ref.invalidate(incomingApplicationsProvider);
  }

  Future<void> _edit({
    required String kind,
    required String id,
    Map<String, dynamic>? budget,
    int? maximum,
  }) => showDialog<void>(
    context: context,
    barrierColor: const Color(0x40171717),
    builder: (_) => _SupportRecordDialog(
      kind: kind,
      id: id,
      budget: budget,
      maximum: maximum,
    ),
  );

  Future<void> _schedule(String appId, DateTime? due) async {
    setState(() => _busy.add('plan:$appId'));
    try {
      await ref.read(supportRepositoryProvider).schedule(appId, due);
      ref.invalidate(supportLedgerProvider);
      if (mounted) {
        showWsToast(
          context,
          due == null ? 'Planned date cleared.' : 'Planned payment date saved.',
        );
      }
    } catch (_) {
      if (mounted) {
        showWsToast(
          context,
          due == null
              ? 'Could not clear the planned date. Try again.'
              : 'Could not save the planned date. Please try again.',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busy.remove('plan:$appId'));
    }
  }

  Future<void> _pickDate(SupportLedger ledger, String appId) async {
    final due = await showDatePicker(
      context: context,
      initialDate:
          DateTime.tryParse(
            ledger.commitment(appId)!['next_due_on'] as String? ?? '',
          ) ??
          DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 36500)),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (due == null) return;
    await _schedule(appId, due);
  }

  @override
  Widget build(BuildContext context) {
    final ledger = ref.watch(supportLedgerProvider);
    final programs = ref.watch(providerScholarshipsProvider);
    final applications = ref.watch(incomingApplicationsProvider);
    final profiles =
        ref.watch(providerApplicantProfilesProvider).valueOrNull ?? {};
    final names = profiles.map((k, v) => MapEntry(k, v.fullName));

    const header = WsPageHeader(
      title: 'Budget & support',
      subtitle:
          'Approving a student promises your support, but it does not send any money. Use this page to keep track of what you have set aside, promised and sent.',
    );

    if (ledger.isLoading || programs.isLoading || applications.isLoading) {
      return const WsPage(
        maxWidth: 1040,
        children: [header, SizedBox(height: 32), WsLoadingRows(count: 3)],
      );
    }
    if (ledger.hasError || programs.hasError || applications.hasError) {
      return WsPage(
        maxWidth: 1040,
        children: [
          header,
          const SizedBox(height: 32),
          WsError(
            message:
                'Your support records could not load. Check your connection and try again.',
            onRetry: _retry,
          ),
        ],
      );
    }

    final data = ledger.requireValue;
    final progList = programs.valueOrNull ?? <Scholarship>[];
    final apps = applications.valueOrNull ?? <Application>[];

    // Aggregate figures from the same ledger math the rows use.
    final hasBudget = data.budgets.isNotEmpty;
    final budgetTotal = data.budgets.fold<int>(
      0,
      (n, r) => n + (r['budget_cents'] as num).toInt(),
    );
    final committedTotal = data.commitments.fold<int>(
      0,
      (n, r) => n + (r['amount_cents'] as num).toInt(),
    );
    final sentTotal = data.payments
        .where((p) => p['voided_at'] == null)
        .fold<int>(0, (n, r) => n + (r['amount_cents'] as num).toInt());
    final unallocatedTotal = data.budgets.fold<int>(
      0,
      (n, r) =>
          n +
          ((r['budget_cents'] as num).toInt() -
              data.committed(r['scholarship_id'] as String)),
    );

    final records = <_StudentRecord>[
      for (final program in progList)
        for (final a in apps.where(
          (a) =>
              a.scholarshipId == program.id &&
              (a.status == ApplicationStatus.approved ||
                  a.status == ApplicationStatus.awarded),
        ))
          _StudentRecord(
            app: a,
            program: program,
            name: names[a.userId]?.isNotEmpty == true
                ? names[a.userId]!
                : 'Student application',
          ),
    ];
    final query = _search.text.trim().toLowerCase();
    final shown = query.isEmpty
        ? records
        : records
              .where(
                (r) =>
                    r.name.toLowerCase().contains(query) ||
                    r.program.title.toLowerCase().contains(query),
              )
              .toList();

    return WsPage(
      maxWidth: 1040,
      children: [
        header,
        const SizedBox(height: 32),
        WsMetricStrip(
          metrics: [
            WsMetric(
              label: 'Set aside',
              value: hasBudget ? supportMoney(budgetTotal) : 'Not set',
              caption: hasBudget ? null : 'Add a budget to a program',
              available: hasBudget,
            ),
            WsMetric(
              label: 'Promised',
              value: supportMoney(committedTotal),
              caption: 'Agreed with students',
            ),
            WsMetric(
              label: 'Marked sent',
              value: supportMoney(sentTotal),
              caption: 'Recorded by you',
            ),
            WsMetric(
              label: unallocatedTotal < 0 ? 'Over budget' : 'Still free',
              value: hasBudget ? supportMoney(unallocatedTotal) : 'Not set',
              caption: hasBudget && unallocatedTotal < 0
                  ? 'Review before promising more'
                  : null,
              captionTone: WsTone.danger,
              available: hasBudget,
            ),
          ],
        ),
        const SizedBox(height: 40),
        WsSectionHeader(
          title: 'Your programs',
          meta: progList.isEmpty ? null : wsPlural(progList.length, 'program'),
        ),
        if (progList.isEmpty)
          Container(
            decoration: wsPanel(context: context),
            child: const _GentleEmpty(
              title: 'No programs to budget yet',
              message:
                  'Create a scholarship first, then set its cycle budget here.',
            ),
          )
        else
          _ProgramList(
            programs: progList,
            apps: apps,
            ledger: data,
            onEdit: (program, budget) =>
                _edit(kind: 'budget', id: program.id, budget: budget),
          ),
        if (progList.isNotEmpty) ...[
          const SizedBox(height: 40),
          WsSectionHeader(
            title: 'Students & payments',
            meta: records.isEmpty ? null : wsPlural(records.length, 'student'),
          ),
          if (records.isEmpty)
            Container(
              decoration: wsPanel(context: context),
              child: const _GentleEmpty(
                title: 'No approved students yet',
                message:
                    'Approved students will appear here. No support has been committed yet.',
              ),
            )
          else ...[
            Align(
              alignment: Alignment.centerLeft,
              child: WsSearchField(
                controller: _search,
                hint: 'Search students or programs',
                width: 320,
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(height: 12),
            if (shown.isEmpty)
              Container(
                decoration: wsPanel(context: context),
                child: WsEmpty(
                  icon: Icons.search_rounded,
                  title: 'No matches',
                  message: 'Try a different name or program.',
                  action: WsButton(
                    label: 'Clear search',
                    small: true,
                    onPressed: () => setState(_search.clear),
                  ),
                ),
              )
            else
              LayoutBuilder(
                builder: (context, c) {
                  final wide = c.maxWidth >= _kTableBreakpoint;
                  return WsList(
                    header: wide ? const _StudentHeader() : null,
                    children: [
                      for (final r in shown)
                        _StudentBlock(
                          record: r,
                          ledger: data,
                          wide: wide,
                          busyPlan: _busy.contains('plan:${r.app.id}'),
                          onAgree: () =>
                              _edit(kind: 'commitment', id: r.app.id),
                          onPayment: () => _edit(
                            kind: 'payment',
                            id: r.app.id,
                            maximum: data.outstanding(r.app.id),
                          ),
                          onPickDate: () => _pickDate(data, r.app.id),
                          onClearDate: () => _schedule(r.app.id, null),
                        ),
                    ],
                  );
                },
              ),
          ],
        ],
        const SizedBox(height: 40),
        const WsSectionHeader(title: 'Supporting students safely'),
        const WsList(
          children: [
            SettingsInfoRow(
              title: 'Choose traceable ways to pay',
              body:
                  'Prefer bank transfer, GCash, Maya, or direct payment to a school. If distribution must be in person, use a school or official public venue with staff present. Never make a private meetup a condition of receiving support.',
            ),
            SettingsInfoRow(
              title: 'Keep private details private',
              body:
                  'Never ask for a student’s PIN, password, OTP, or a fee to release an award. Keep account details outside payment references. Students should confirm receipt only after checking their own account or school receipt.',
            ),
            SettingsInfoRow(
              title: 'About the support assistant',
              body:
                  'Budget insights above are calculated from your records. AI assistance is not connected yet. When enabled, it can help draft program details and explain recorded information; you will still approve every decision. Student private chats will not be shared here.',
              trailing: WsBadge('Not connected', tone: WsTone.muted, dot: false),
            ),
          ],
        ),
      ],
    );
  }
}

class _StudentRecord {
  _StudentRecord({
    required this.app,
    required this.program,
    required this.name,
  });
  final Application app;
  final Scholarship program;
  final String name;
}

/// Friendly empty state with the gender-matched mascot (still image).
class _GentleEmpty extends StatelessWidget {
  const _GentleEmpty({required this.title, required this.message});
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const ExcludeSemantics(
          child: MascotPoseView(pose: MascotPose.searching, height: 100),
        ),
        const SizedBox(height: 12),
        Text(title, style: WsText.rowTitle(context.adapt(WsColors.n900)), textAlign: TextAlign.center),
        const SizedBox(height: 4),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Text(
            message,
            style: WsText.small(context.adapt(WsColors.n500)),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------------------
// Programs
// ---------------------------------------------------------------------------

Widget _valueCell(BuildContext context, String label, String value, {bool danger = false}) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(label, style: WsText.small(context.adapt(WsColors.n400))),
    const SizedBox(height: 2),
    Text(
      value,
      style: WsText.tabular(
        WsText.rowTitle(danger ? context.adapt(WsColors.red700) : context.adapt(WsColors.n900)),
      ),
    ),
  ],
);

class _ProgramList extends StatelessWidget {
  const _ProgramList({
    required this.programs,
    required this.apps,
    required this.ledger,
    required this.onEdit,
  });
  final List<Scholarship> programs;
  final List<Application> apps;
  final SupportLedger ledger;
  final void Function(Scholarship program, Map<String, dynamic>? budget) onEdit;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final wide = c.maxWidth >= _kTableBreakpoint;
      return WsList(
        header: wide
            ? Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: Text('Program', style: WsText.label(context.adapt(WsColors.n500))),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text('Budget', style: WsText.label(context.adapt(WsColors.n500))),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text('Promised', style: WsText.label(context.adapt(WsColors.n500))),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text('Left', style: WsText.label(context.adapt(WsColors.n500))),
                    ),
                    const SizedBox(width: 120),
                  ],
                ),
              )
            : null,
        children: [
          for (final p in programs)
            _ProgramRow(
              program: p,
              apps: apps,
              ledger: ledger,
              wide: wide,
              onEdit: onEdit,
            ),
        ],
      );
    },
  );
}

class _ProgramRow extends StatelessWidget {
  const _ProgramRow({
    required this.program,
    required this.apps,
    required this.ledger,
    required this.wide,
    required this.onEdit,
  });
  final Scholarship program;
  final List<Application> apps;
  final SupportLedger ledger;
  final bool wide;
  final void Function(Scholarship program, Map<String, dynamic>? budget) onEdit;

  @override
  Widget build(BuildContext context) {
    final budget = ledger.budget(program.id);
    final remaining = ledger.unallocated(program.id);
    final committed = ledger.committed(program.id);
    final missing = apps
        .where(
          (a) =>
              a.scholarshipId == program.id &&
              (a.status == ApplicationStatus.approved ||
                  a.status == ApplicationStatus.awarded) &&
              ledger.commitment(a.id) == null,
        )
        .length;
    final cents = (program.amount * 100).round();
    final budgetText = budget == null
        ? 'Not set'
        : supportMoney((budget['budget_cents'] as num).toInt());
    final leftText = remaining == null
        ? 'Set a budget'
        : supportMoney(remaining);
    final over = remaining != null && remaining < 0;

    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(program.title, style: WsText.rowTitle(context.adapt(WsColors.n900))),
        const SizedBox(height: 2),
        Text(
          budget?['cycle_label'] as String? ?? 'No cycle budget set',
          style: WsText.small(context.adapt(WsColors.n500)),
        ),
      ],
    );
    final action = WsButton(
      label: budget == null ? 'Set budget' : 'Edit budget',
      icon: Icons.edit_outlined,
      small: true,
      onPressed: () => onEdit(program, budget),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(flex: 4, child: title),
                Expanded(
                  flex: 2,
                  child: Text(
                    budgetText,
                    style: WsText.tabular(WsText.body(context.adapt(WsColors.n900))),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    supportMoney(committed),
                    style: WsText.tabular(WsText.body(context.adapt(WsColors.n900))),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    over ? 'Over by ${supportMoney(-remaining)}' : leftText,
                    style: WsText.tabular(
                      WsText.body(over ? context.adapt(WsColors.red700) : context.adapt(WsColors.n900)),
                    ),
                  ),
                ),
                SizedBox(
                  width: 120,
                  child: Align(alignment: Alignment.centerRight, child: action),
                ),
              ],
            )
          else ...[
            title,
            const SizedBox(height: 12),
            Wrap(
              spacing: 24,
              runSpacing: 10,
              children: [
                _valueCell(context, 'Budget', budgetText),
                _valueCell(context, 'Promised', supportMoney(committed)),
                _valueCell(
                  context,
                  over ? 'Over budget' : 'Left',
                  over ? supportMoney(-remaining) : leftText,
                  danger: over,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Align(alignment: Alignment.centerLeft, child: action),
          ],
          if (remaining != null) ...[
            const SizedBox(height: 12),
            _ProgressBar(
              value: (budget!['budget_cents'] as num) == 0
                  ? 0
                  : (committed / (budget['budget_cents'] as num)).clamp(
                      0.0,
                      1.0,
                    ),
              danger: over,
            ),
            const SizedBox(height: 8),
            Text(
              over
                  ? 'Promised support goes over this budget by ${supportMoney(-remaining)}. Review your funding before making another promise.'
                  : cents > 0
                  ? 'At the current listed award of ${supportMoney(cents)}, this budget can cover ${remaining ~/ cents} more full awards.'
                  : 'Set a listed award amount to estimate additional support.',
              style: WsText.small(over ? context.adapt(WsColors.red700) : context.adapt(WsColors.n500)),
            ),
          ],
          if (missing > 0) ...[
            const SizedBox(height: 8),
            Text(
              '${wsCount(missing)} approved ${missing == 1 ? 'application has' : 'applications have'} no recorded commitment yet. Totals are incomplete until you record the agreed amounts.',
              // Incomplete records are a warning (amber), matching the same
              // notice on Applications; red stays reserved for over-budget.
              style: WsText.small(context.adapt(WsColors.amber700)),
            ),
          ],
        ],
      ),
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.value, required this.danger});
  final double value;
  final bool danger;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Budget promised',
    value: '${(value * 100).round()}%',
    child: ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: SizedBox(
        height: 4,
        child: LayoutBuilder(
          builder: (context, c) => Stack(
            children: [
              Container(color: context.adapt(WsColors.n100)),
              Container(
                width: c.maxWidth * value,
                color: danger ? context.adapt(WsColors.red600) : context.adapt(WsColors.brand600),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Students & recorded payments
// ---------------------------------------------------------------------------

class _StudentHeader extends StatelessWidget {
  const _StudentHeader();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
    child: Row(
      children: [
        Expanded(flex: 4, child: Text('Student', style: WsText.label(context.adapt(WsColors.n500)))),
        Expanded(flex: 2, child: Text('Promised', style: WsText.label(context.adapt(WsColors.n500)))),
        Expanded(flex: 2, child: Text('Marked sent', style: WsText.label(context.adapt(WsColors.n500)))),
        Expanded(flex: 2, child: Text('Confirmed', style: WsText.label(context.adapt(WsColors.n500)))),
        Expanded(flex: 2, child: Text('To send', style: WsText.label(context.adapt(WsColors.n500)))),
      ],
    ),
  );
}

class _StudentBlock extends StatelessWidget {
  const _StudentBlock({
    required this.record,
    required this.ledger,
    required this.wide,
    required this.busyPlan,
    required this.onAgree,
    required this.onPayment,
    required this.onPickDate,
    required this.onClearDate,
  });
  final _StudentRecord record;
  final SupportLedger ledger;
  final bool wide;
  final bool busyPlan;
  final VoidCallback onAgree, onPayment, onPickDate, onClearDate;

  @override
  Widget build(BuildContext context) {
    final id = record.app.id;
    final commitment = ledger.commitment(id);
    final outstanding = ledger.outstanding(id);
    final dueRaw = commitment?['next_due_on'] as String?;
    final due = dueRaw == null ? null : DateTime.tryParse(dueRaw);
    final payments = ledger.payments.where((p) => p['application_id'] == id);

    final WsBadge status = commitment == null
        ? const WsBadge('Needs agreed award', tone: WsTone.warning)
        : outstanding == 0
        ? const WsBadge('Fully sent', tone: WsTone.success)
        : ledger.sent(id) > 0
        ? const WsBadge('Partly sent', tone: WsTone.info)
        : const WsBadge('Awaiting payment', tone: WsTone.neutral);

    final who = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(record.name, style: WsText.rowTitle(context.adapt(WsColors.n900))),
        const SizedBox(height: 2),
        Text(record.program.title, style: WsText.small(context.adapt(WsColors.n500))),
        const SizedBox(height: 6),
        Align(alignment: Alignment.centerLeft, child: status),
      ],
    );

    String m(int v) => supportMoney(v);
    final cells = commitment == null
        ? null
        : [
            ('Promised', m((commitment['amount_cents'] as num).toInt())),
            ('Marked sent', m(ledger.sent(id))),
            ('Confirmed', m(ledger.received(id))),
            ('To send', m(outstanding)),
          ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 4, child: who),
                for (final c in cells ?? const <(String, String)>[])
                  Expanded(
                    flex: 2,
                    child: Text(
                      c.$2,
                      style: WsText.tabular(WsText.body(context.adapt(WsColors.n900))),
                    ),
                  ),
                if (cells == null)
                  Expanded(
                    flex: 8,
                    child: Text(
                      'Record the amount you agreed with this student.',
                      style: WsText.small(context.adapt(WsColors.n500)),
                    ),
                  ),
              ],
            )
          else ...[
            who,
            if (cells != null) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 24,
                runSpacing: 10,
                children: [for (final c in cells) _valueCell(context, c.$1, c.$2)],
              ),
            ],
          ],
          const SizedBox(height: 12),
          if (commitment != null && outstanding == 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Support fully marked sent — no payment remains planned.',
                style: WsText.small(context.adapt(WsColors.n500)),
              ),
            ),
          if (commitment != null && outstanding > 0 && due != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Planned payment date: ${wsShortDate(due)}',
                style: WsText.small(context.adapt(WsColors.n500)),
              ),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (commitment == null)
                WsButton.primary(
                  label: 'Record agreed award',
                  small: true,
                  onPressed: onAgree,
                ),
              if (commitment != null && outstanding > 0)
                WsButton.primary(
                  label: 'Record payment sent',
                  icon: Icons.add_rounded,
                  small: true,
                  onPressed: onPayment,
                ),
              if (commitment != null && outstanding > 0)
                WsButton(
                  label: 'Set next payment date',
                  small: true,
                  busy: busyPlan,
                  onPressed: onPickDate,
                ),
              if (commitment != null && due != null)
                WsButton(
                  label: 'Clear planned date',
                  variant: WsButtonVariant.ghost,
                  small: true,
                  busy: busyPlan,
                  onPressed: onClearDate,
                ),
            ],
          ),
          for (final p in payments) ...[
            const SizedBox(height: 12),
            _PaymentEntry(payment: p),
          ],
        ],
      ),
    );
  }
}

class _PaymentEntry extends StatelessWidget {
  const _PaymentEntry({required this.payment});
  final Map<String, dynamic> payment;

  @override
  Widget build(BuildContext context) {
    final voided = payment['voided_at'] != null;
    final confirmed = payment['received_at'] != null;
    final status = voided
        ? const WsBadge('Entered in error', tone: WsTone.danger)
        : confirmed
        ? const WsBadge('Student confirmed receipt', tone: WsTone.success)
        : const WsBadge('Awaiting student confirmation', tone: WsTone.warning);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.adapt(WsColors.n50),
        borderRadius: BorderRadius.circular(WsRadius.control),
        border: Border.all(color: context.adapt(WsColors.n200)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                supportMoney((payment['amount_cents'] as num).toInt()),
                style: WsText.tabular(WsText.rowTitle(context.adapt(WsColors.n900))),
              ),
              Text(
                '${supportMethods[payment['method']] ?? payment['method']}',
                style: WsText.body(context.adapt(WsColors.n700)),
              ),
              status,
            ],
          ),
          const SizedBox(height: 4),
          Text('Reference: ${payment['reference']}', style: WsText.small(context.adapt(WsColors.n500))),
          SupportPaymentTimes(payment: payment),
          SupportPaymentCorrection(payment: payment),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Record dialog (budget, agreed award, payment sent)
// ---------------------------------------------------------------------------

class _SupportRecordDialog extends ConsumerStatefulWidget {
  const _SupportRecordDialog({
    required this.kind,
    required this.id,
    this.budget,
    this.maximum,
  });
  final String kind, id;
  final Map<String, dynamic>? budget;
  final int? maximum;
  @override
  ConsumerState<_SupportRecordDialog> createState() =>
      _SupportRecordDialogState();
}

class _SupportRecordDialogState extends ConsumerState<_SupportRecordDialog> {
  final _form = GlobalKey<FormState>();
  late final _label = TextEditingController(
    text: widget.budget?['cycle_label'] as String? ?? '',
  );
  late final _amount = TextEditingController(
    text: widget.budget == null
        ? ''
        : ((widget.budget!['budget_cents'] as num) / 100).toStringAsFixed(2),
  );
  final _reference = TextEditingController();
  String _method = 'bank';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _label.dispose();
    _amount.dispose();
    _reference.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    final cents = parsePesoCents(_amount.text)!;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(supportRepositoryProvider);
      if (widget.kind == 'budget') {
        await repo.saveBudget(widget.id, _label.text.trim(), cents);
      } else if (widget.kind == 'commitment') {
        await repo.recordCommitment(widget.id, cents);
      } else {
        await repo.recordPayment(
          widget.id,
          cents,
          _method,
          _reference.text.trim(),
        );
      }
      ref.invalidate(supportLedgerProvider);
      if (mounted) {
        showWsToast(
          context,
          widget.kind == 'budget'
              ? 'Budget saved.'
              : widget.kind == 'commitment'
              ? 'Agreed award recorded.'
              : 'Payment recorded. The student will be asked to confirm receipt.',
        );
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error =
              'Could not save this record. Refresh and check whether it was saved before trying again.';
          _busy = false;
        });
      }
    }
  }

  InputDecoration _decoration({String? hint, String? prefix, String? helper}) {
    final base = wsInputDecoration(hint: hint, context: context);
    final err = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(WsRadius.control)),
      borderSide: BorderSide(color: context.adapt(WsColors.red600)),
    );
    return base.copyWith(
      prefixText: prefix,
      prefixStyle: WsText.body(context.adapt(WsColors.n500)),
      helperText: helper,
      helperMaxLines: 3,
      helperStyle: WsText.small(context.adapt(WsColors.n500)),
      errorMaxLines: 3,
      errorStyle: WsText.small(context.adapt(WsColors.red700)),
      errorBorder: err,
      focusedErrorBorder: err,
      disabledBorder: base.enabledBorder,
      counterText: '',
    );
  }

  Widget _field(String label, Widget input) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: WsText.label(context.adapt(WsColors.n700))),
      const SizedBox(height: 6),
      input,
    ],
  );

  @override
  Widget build(BuildContext context) {
    final kind = widget.kind;
    return WsDialog(
      title: kind == 'budget'
          ? 'Set cycle budget'
          : kind == 'commitment'
          ? 'Record agreed award'
          : 'Record payment sent',
      subtitle: kind == 'budget'
          ? 'This budget covers this scholarship listing’s funding cycle. Create a separate listing for a new cycle.'
          : kind == 'commitment'
          ? 'Enter the award amount you already agreed with the student. This becomes a fixed record; changing the listing later will not change it.'
          : 'Record a payment you have already made. Scholaris does not transfer money or verify your bank balance.',
      width: 480,
      onSubmit: _busy ? null : _save,
      footer: [
        WsButton(
          label: 'Cancel',
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        WsButton.primary(
          label: kind == 'payment' ? 'Confirm record' : 'Save record',
          busy: _busy,
          onPressed: _save,
        ),
      ],
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (kind == 'budget') ...[
              _field(
                'Cycle label',
                TextFormField(
                  controller: _label,
                  enabled: !_busy,
                  maxLength: 80,
                  style: WsText.body(context.adapt(WsColors.n900)),
                  decoration: _decoration(hint: '2026–2027 academic year'),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Enter a cycle label'
                      : null,
                ),
              ),
              const SizedBox(height: 16),
            ],
            _field(
              'Amount in pesos',
              TextFormField(
                controller: _amount,
                enabled: !_busy,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: WsText.tabular(WsText.body(context.adapt(WsColors.n900))),
                decoration: _decoration(hint: '0.00', prefix: '₱ '),
                validator: (v) {
                  final cents = parsePesoCents(v ?? '');
                  if (cents == null) {
                    return 'Enter a positive amount with up to 2 decimal places';
                  }
                  if (widget.maximum != null && cents > widget.maximum!) {
                    return 'Amount exceeds remaining support';
                  }
                  return null;
                },
              ),
            ),
            if (kind == 'payment') ...[
              const SizedBox(height: 16),
              _field(
                'Payment method',
                DropdownButtonFormField<String>(
                  initialValue: _method,
                  isExpanded: true,
                  style: WsText.body(context.adapt(WsColors.n900)),
                  decoration: _decoration(),
                  items: supportMethods.entries
                      .map(
                        (e) => DropdownMenuItem(
                          value: e.key,
                          child: Text(e.value),
                        ),
                      )
                      .toList(),
                  onChanged: _busy
                      ? null
                      : (v) => setState(() => _method = v!),
                ),
              ),
              if (_method == 'official_venue')
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'Use a school or official public venue with staff present. Never require a private meeting, favor, or release fee.',
                    style: WsText.small(context.adapt(WsColors.amber700)),
                  ),
                ),
              const SizedBox(height: 16),
              _field(
                'Transaction or school receipt reference',
                TextFormField(
                  controller: _reference,
                  enabled: !_busy,
                  maxLength: 100,
                  style: WsText.body(context.adapt(WsColors.n900)),
                  decoration: _decoration(
                    helper:
                        'Do not enter account numbers, passwords, PINs or OTPs.',
                  ),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Enter a reference'
                      : null,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'The student must independently confirm receipt. A payment screenshot alone is not confirmation.',
                style: WsText.small(context.adapt(WsColors.n500)),
              ),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Semantics(
                  liveRegion: true,
                  child: Text(_error!, style: WsText.body(context.adapt(WsColors.red700))),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
