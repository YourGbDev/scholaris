// lib/admin/screens/disbursements_oversight_screen.dart
//
// Admin Console: Disbursements Oversight (Screen 7)
// Strictly real data: 100% wired to public.disbursements, public.profiles, and public.scholarships.
// Zero fabricated metrics, zero fake compliance stamps, honest empty states.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_format.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_tokens.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:scholaris/shared/theme/scholaris_colors.dart';

// =============================================================================
// 1. Domain Model: DisbursementRecord
// =============================================================================

class DisbursementRecord {
  const DisbursementRecord({
    required this.id,
    required this.applicationId,
    required this.scholarshipId,
    required this.recipientId,
    required this.amount,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.paymentMethod,
    this.referenceNumber,
    this.releasedAt,
    this.releasedBy,
    this.notes,
    this.recipientName,
    this.recipientEmail,
    this.releasedByName,
    this.scholarshipTitle,
    this.providerName,
  });

  final String id;
  final String applicationId;
  final String scholarshipId;
  final String recipientId;
  final double amount;
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? paymentMethod;
  final String? referenceNumber;
  final DateTime? releasedAt;
  final String? releasedBy;
  final String? notes;

  // Joined fields
  final String? recipientName;
  final String? recipientEmail;
  final String? releasedByName;
  final String? scholarshipTitle;
  final String? providerName;

  factory DisbursementRecord.fromMap(
    Map<String, dynamic> row, {
    Map<String, dynamic>? recipientProfile,
    Map<String, dynamic>? releasedByProfile,
  }) {
    final scholarshipMap = row['scholarships'] as Map<String, dynamic>?;

    final createdAtStr = row['created_at'] as String?;
    final createdAt = createdAtStr != null && createdAtStr.isNotEmpty
        ? DateTime.parse(createdAtStr)
        : DateTime.now();

    final updatedAtStr = row['updated_at'] as String?;
    final updatedAt = updatedAtStr != null && updatedAtStr.isNotEmpty
        ? DateTime.parse(updatedAtStr)
        : DateTime.now();

    final releasedAtStr = row['released_at'] as String?;
    final releasedAt = releasedAtStr != null && releasedAtStr.isNotEmpty
        ? DateTime.tryParse(releasedAtStr)
        : null;

    final amountNum = row['amount'] as num?;
    final amount = amountNum?.toDouble() ?? 0.0;

    return DisbursementRecord(
      id: row['id'] as String,
      applicationId: row['application_id'] as String,
      scholarshipId: row['scholarship_id'] as String,
      recipientId: row['recipient_id'] as String,
      amount: amount,
      status: (row['status'] as String? ?? 'pending').toLowerCase().trim(),
      createdAt: createdAt,
      updatedAt: updatedAt,
      paymentMethod: row['payment_method'] as String?,
      referenceNumber: row['reference_number'] as String?,
      releasedAt: releasedAt,
      releasedBy: row['released_by'] as String?,
      notes: row['notes'] as String?,
      recipientName: (recipientProfile?['full_name'] as String?)?.trim(),
      recipientEmail: (recipientProfile?['email'] as String?)?.trim(),
      releasedByName: (releasedByProfile?['full_name'] as String?)?.trim(),
      scholarshipTitle: (scholarshipMap?['title'] as String?)?.trim(),
      providerName: (scholarshipMap?['provider'] as String?)?.trim(),
    );
  }
}

// =============================================================================
// 2. Data Provider
// =============================================================================

final adminDisbursementsProvider =
    FutureProvider.autoDispose<List<DisbursementRecord>>((ref) async {
      final supabase = Supabase.instance.client;

      // Step 1: Fetch disbursements with embedded scholarships join
      final response = await supabase
          .from('disbursements')
          .select('*, scholarships:scholarship_id(id, title, provider)')
          .order('created_at', ascending: false);

      final rawList = response as List<dynamic>;
      if (rawList.isEmpty) return <DisbursementRecord>[];

      // Step 2: Two-step fetch for recipient profiles & released_by profiles
      final userIds = <String>{};
      for (final row in rawList) {
        final map = row as Map<String, dynamic>;
        final rId = map['recipient_id'] as String?;
        if (rId != null && rId.isNotEmpty) userIds.add(rId);
        final relBy = map['released_by'] as String?;
        if (relBy != null && relBy.isNotEmpty) userIds.add(relBy);
      }

      final profilesMap = <String, Map<String, dynamic>>{};
      if (userIds.isNotEmpty) {
        final profilesRes = await supabase
            .from('profiles')
            .select('id, full_name, email')
            .filter('id', 'in', userIds.toList());
        for (final p in (profilesRes as List<dynamic>)) {
          final pMap = p as Map<String, dynamic>;
          profilesMap[pMap['id'] as String] = pMap;
        }
      }

      return rawList.map((row) {
        final map = row as Map<String, dynamic>;
        final recipientId = map['recipient_id'] as String?;
        final releasedById = map['released_by'] as String?;
        return DisbursementRecord.fromMap(
          map,
          recipientProfile: recipientId != null
              ? profilesMap[recipientId]
              : null,
          releasedByProfile: releasedById != null
              ? profilesMap[releasedById]
              : null,
        );
      }).toList();
    });

final adminDisbursementFilterProvider = StateProvider.autoDispose<String>(
  (ref) => 'all',
);

// =============================================================================
// 3. Screen Widget
// =============================================================================

enum _SortKey { date, amount }

String _method(String? pm) {
  if (pm == null || pm.trim().isEmpty) return 'Not recorded';
  switch (pm.toLowerCase().trim()) {
    case 'gcash':
      return 'GCash';
    case 'bank_transfer':
      return 'Bank transfer';
    case 'cash':
      return 'Cash';
    case 'check':
      return 'Check';
    default:
      final words = pm.replaceAll('_', ' ').trim();
      if (words.isEmpty) return 'Not specified';
      return '${words[0].toUpperCase()}${words.substring(1)}';
  }
}

(String, WsTone) _statusBadge(String status) => switch (status) {
  'released' => ('Released', WsTone.success),
  'pending' => ('Pending', WsTone.warning),
  'failed' => ('Failed', WsTone.danger),
  'cancelled' => ('Cancelled', WsTone.muted),
  _ when status.trim().isEmpty => ('Unknown', WsTone.neutral),
  _ => (
    '${status.trim()[0].toUpperCase()}${status.trim().substring(1)}',
    WsTone.neutral,
  ),
};

class DisbursementsOversightScreen extends ConsumerStatefulWidget {
  const DisbursementsOversightScreen({super.key});

  @override
  ConsumerState<DisbursementsOversightScreen> createState() =>
      _DisbursementsOversightScreenState();
}

class _DisbursementsOversightScreenState
    extends ConsumerState<DisbursementsOversightScreen> {
  final _searchCtl = TextEditingController();
  String _query = '';
  _SortKey _sort = _SortKey.date;
  bool _ascending = false;

  @override
  void dispose() {
    _searchCtl.dispose();
    super.dispose();
  }

  void _toggleSort(_SortKey key) => setState(() {
    if (_sort == key) {
      _ascending = !_ascending;
    } else {
      _sort = key;
      _ascending = false;
    }
  });

  @override
  Widget build(BuildContext context) {
    final disbsAsync = ref.watch(adminDisbursementsProvider);
    final activeTab = ref.watch(adminDisbursementFilterProvider);

    return WsPage(
      children: [
        WsPageHeader(
          title: 'Payments',
          subtitle:
              'Approval is a provider decision on an application. Money counts '
              'as released only once a payment here is recorded as released.',
          // Labeled like every other workspace page header's refresh.
          actions: [
            WsButton(
              label: 'Refresh',
              icon: Icons.refresh_rounded,
              busy: disbsAsync.isRefreshing,
              onPressed: () => ref.invalidate(adminDisbursementsProvider),
            ),
          ],
        ),
        const SizedBox(height: WsSpace.x8),
        disbsAsync.when(
          loading: () => const WsLoadingRows(),
          error: (err, stack) => WsError(
            message:
                'Payments could not be loaded. Check your connection and try again.',
            onRetry: () => ref.invalidate(adminDisbursementsProvider),
          ),
          data: (all) => _content(context, all, activeTab),
        ),
      ],
    );
  }

  Widget _content(
    BuildContext context,
    List<DisbursementRecord> all,
    String activeTab,
  ) {
    int count(String s) => all.where((d) => d.status == s).length;
    double sum(String s) =>
        all.where((d) => d.status == s).fold(0.0, (a, d) => a + d.amount);

    final query = _query.trim().toLowerCase();
    final filtered =
        all.where((d) {
          if (activeTab != 'all' && d.status != activeTab) return false;
          if (query.isEmpty) return true;
          final hay =
              '${d.recipientName ?? ''} ${d.scholarshipTitle ?? ''} '
                      '${d.providerName ?? ''} ${d.referenceNumber ?? ''}'
                  .toLowerCase();
          return hay.contains(query);
        }).toList()..sort((a, b) {
          final c = _sort == _SortKey.amount
              ? a.amount.compareTo(b.amount)
              : a.createdAt.compareTo(b.createdAt);
          return _ascending ? c : -c;
        });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WsMetricStrip(
          metrics: [
            WsMetric(
              label: 'Released',
              value: wsPeso(sum('released')),
              caption: wsPlural(count('released'), 'payment'),
            ),
            WsMetric(
              label: 'Pending release',
              value: wsPeso(sum('pending')),
              caption: wsPlural(count('pending'), 'payment'),
            ),
            WsMetric(
              label: 'Failed',
              value: '${count('failed')}',
              caption: wsPeso(sum('failed')),
              captionTone: count('failed') > 0
                  ? WsTone.danger
                  : WsTone.neutral,
            ),
            WsMetric(
              label: 'Cancelled',
              value: '${count('cancelled')}',
              caption: wsPeso(sum('cancelled')),
            ),
          ],
        ),
        const SizedBox(height: WsSpace.x8),
        Wrap(
          spacing: WsSpace.x3,
          runSpacing: WsSpace.x3,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            WsSegmented<String>(
              segments: [
                WsSegment('all', 'All', count: all.length),
                WsSegment('pending', 'Pending', count: count('pending')),
                WsSegment('released', 'Released', count: count('released')),
                WsSegment('failed', 'Failed', count: count('failed')),
                WsSegment('cancelled', 'Cancelled', count: count('cancelled')),
              ],
              value: activeTab,
              onChanged: (v) =>
                  ref.read(adminDisbursementFilterProvider.notifier).state = v,
            ),
            WsSearchField(
              controller: _searchCtl,
              hint: 'Search recipient, program or reference',
              width: 300,
              onChanged: (v) => setState(() => _query = v),
            ),
          ],
        ),
        const SizedBox(height: WsSpace.x4),
        if (filtered.isEmpty)
          Container(
            decoration: wsPanel(context: context),
            child: WsEmpty(
              icon: Icons.account_balance_wallet_outlined,
              title: all.isEmpty
                  ? 'No disbursements yet'
                  : 'No payments match these filters',
              message: all.isEmpty
                  ? 'Disbursements appear here once authorized and created '
                        'from an approved scholarship application.'
                  : 'Try clearing your search or choosing a different status.',
            ),
          )
        else
          LayoutBuilder(
            builder: (context, c) {
              final scale = MediaQuery.textScalerOf(context).scale(1);
              final wide = c.maxWidth / scale >= 880;
              return WsList(
                header: wide
                    ? _HeaderRow(
                        sort: _sort,
                        ascending: _ascending,
                        onSort: _toggleSort,
                      )
                    : null,
                children: [
                  for (final r in filtered)
                    wide
                        ? _WideRow(record: r, onTap: () => _detail(r))
                        : _StackedRow(record: r, onTap: () => _detail(r)),
                ],
              );
            },
          ),
        const SizedBox(height: WsSpace.x4),
        Text(
          '${wsPlural(filtered.length, 'payment')} shown of ${all.length}.',
          style: WsText.small(context.adapt(WsColors.n500)),
        ),
      ],
    );
  }

  void _detail(DisbursementRecord r) {
    final (statusLabel, tone) = _statusBadge(r.status);
    final hasNotes = r.notes != null && r.notes!.trim().isNotEmpty;
    showDialog<void>(
      context: context,
      barrierColor: const Color(0x40171717),
      builder: (ctx) => WsDialog(
        title: 'Disbursement details',
        width: 560,
        footer: [WsButton(label: 'Close', onPressed: () => Navigator.pop(ctx))],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            WsBadge(statusLabel, tone: tone),
            const SizedBox(height: WsSpace.x4),
            _Fact('Recipient', r.recipientName ?? 'Name not set'),
            if (r.recipientEmail != null) _Fact('Email', r.recipientEmail!),
            _Fact('Scholarship', r.scholarshipTitle ?? 'General bursary'),
            _Fact('Provider', r.providerName ?? 'Not recorded'),
            _Fact('Amount', wsPeso(r.amount), tabular: true),
            _Fact('Payment method', _method(r.paymentMethod)),
            _Fact('Reference number', r.referenceNumber ?? 'Not recorded'),
            _Fact('Created', wsShortDate(r.createdAt), tabular: true),
            _Fact(
              'Released',
              r.releasedAt != null
                  ? wsShortDate(r.releasedAt!)
                  : 'Not yet released',
              tabular: true,
            ),
            _Fact('Released by', r.releasedByName ?? 'Not recorded'),
            _Fact('Disbursement ID', r.id),
            _Fact('Application ID', r.applicationId),
            const SizedBox(height: WsSpace.x3),
            Text('Internal notes', style: WsText.label(context.adapt(WsColors.n500))),
            const SizedBox(height: WsSpace.x2),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(WsSpace.x3),
              decoration: BoxDecoration(
                color: context.adapt(WsColors.n50),
                borderRadius: BorderRadius.circular(WsRadius.control),
                border: Border.all(color: context.adapt(WsColors.n200)),
              ),
              child: Text(
                hasNotes ? r.notes! : 'No notes',
                style: WsText.body(hasNotes ? context.adapt(WsColors.n900) : context.adapt(WsColors.n400)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value, {this.tabular = false});
  final String label, value;
  final bool tabular;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: WsSpace.x1 + 2),
    child: Wrap(
      children: [
        SizedBox(width: 140, child: Text(label, style: WsText.small(context.adapt(WsColors.n500)))),
        SelectableText(
          value,
          style: tabular
              ? WsText.tabular(WsText.body(context.adapt(WsColors.n900)))
              : WsText.body(context.adapt(WsColors.n900)),
        ),
      ],
    ),
  );
}

// Column flex weights, shared by header and rows.
const _fRecipient = 26, _fProgram = 22, _fProvider = 18, _fAmount = 12;
const _fStatus = 12, _fDate = 12;

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({
    required this.sort,
    required this.ascending,
    required this.onSort,
  });
  final _SortKey sort;
  final bool ascending;
  final ValueChanged<_SortKey> onSort;

  Widget _h(BuildContext context, String t, int flex) =>
      Expanded(flex: flex, child: Text(t, style: WsText.label(context.adapt(WsColors.n500))));

  Widget _sortable(BuildContext context, String t, int flex, _SortKey key, {bool end = false}) {
    final active = sort == key;
    return Expanded(
      flex: flex,
      child: Align(
        alignment: end ? Alignment.centerRight : Alignment.centerLeft,
        child: InkWell(
          onTap: () => onSort(key),
          borderRadius: BorderRadius.circular(4),
          hoverColor: context.adapt(WsColors.n100),
          mouseCursor: SystemMouseCursors.click,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                t,
                style: WsText.label(active ? context.adapt(WsColors.n900) : context.adapt(WsColors.n500)),
              ),
              if (active)
                Icon(
                  ascending
                      ? Icons.arrow_upward_rounded
                      : Icons.arrow_downward_rounded,
                  size: 12,
                  color: context.adapt(WsColors.n700),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
    child: Row(
      children: [
        _h(context, 'Recipient', _fRecipient),
        const SizedBox(width: 16),
        _h(context, 'Program', _fProgram),
        const SizedBox(width: 16),
        _h(context, 'Provider', _fProvider),
        const SizedBox(width: 16),
        _sortable(context, 'Amount', _fAmount, _SortKey.amount, end: true),
        const SizedBox(width: 16),
        _h(context, 'Status', _fStatus),
        const SizedBox(width: 16),
        _sortable(context, 'Date', _fDate, _SortKey.date),
      ],
    ),
  );
}

class _WideRow extends StatelessWidget {
  const _WideRow({required this.record, required this.onTap});
  final DisbursementRecord record;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = record;
    final (label, tone) = _statusBadge(r.status);
    final name = r.recipientName ?? 'Name not set';
    return WsRow(
      onTap: onTap,
      semanticLabel: 'Payment to $name',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: _fRecipient,
            child: Row(
              children: [
                WsAvatar(name: name, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: WsText.rowTitle(context.adapt(WsColors.n900)),
                      ),
                      Text(
                        _method(r.paymentMethod),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: WsText.small(context.adapt(WsColors.n500)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            flex: _fProgram,
            child: Text(
              r.scholarshipTitle ?? 'General bursary',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: WsText.body(context.adapt(WsColors.n700)),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            flex: _fProvider,
            child: Text(
              r.providerName ?? 'Not recorded',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: WsText.body(context.adapt(WsColors.n700)),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            flex: _fAmount,
            child: Text(
              wsPeso(r.amount),
              textAlign: TextAlign.end,
              style: WsText.tabular(WsText.rowTitle(context.adapt(WsColors.n900))),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            flex: _fStatus,
            child: Align(
              alignment: Alignment.centerLeft,
              child: WsBadge(label, tone: tone),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            flex: _fDate,
            child: Text(
              wsShortDate(r.createdAt),
              style: WsText.tabular(WsText.small(context.adapt(WsColors.n500))),
            ),
          ),
        ],
      ),
    );
  }
}

class _StackedRow extends StatelessWidget {
  const _StackedRow({required this.record, required this.onTap});
  final DisbursementRecord record;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = record;
    final (label, tone) = _statusBadge(r.status);
    final name = r.recipientName ?? 'Name not set';
    return WsRow(
      onTap: onTap,
      semanticLabel: 'Payment to $name',
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text(name, style: WsText.rowTitle(context.adapt(WsColors.n900)))),
              const SizedBox(width: 8),
              WsBadge(label, tone: tone),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '${r.scholarshipTitle ?? 'General bursary'} · '
            '${r.providerName ?? 'Provider not recorded'}',
            style: WsText.small(context.adapt(WsColors.n500)),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                wsPeso(r.amount),
                style: WsText.tabular(WsText.rowTitle(context.adapt(WsColors.n900))),
              ),
              Text(
                '${_method(r.paymentMethod)} · ${wsShortDate(r.createdAt)}',
                style: WsText.tabular(WsText.small(context.adapt(WsColors.n500))),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
