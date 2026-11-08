// Super-admin Programs screen: header, metric strip, filters, table, and the
// catalog breakdown. All Supabase access stays in admin_scholarships_provider.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scholaris/features/provider/models/provider_verification.dart';
import 'package:scholaris/features/provider/providers/provider_verification_provider.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_format.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_tokens.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';

import '../admin_scholarships_provider.dart';
import '../widgets/admin_table_kit.dart';
import 'programs_dialogs.dart';
import 'programs_insights.dart';
import 'programs_model.dart';
import 'programs_table.dart';

class AdminProgramsView extends ConsumerStatefulWidget {
  const AdminProgramsView({super.key});

  @override
  ConsumerState<AdminProgramsView> createState() => _AdminProgramsViewState();
}

class _AdminProgramsViewState extends ConsumerState<AdminProgramsView> {
  final _search = TextEditingController();
  String _scope = 'all';
  String _providerType = 'all';
  ProgramSortKey? _sortKey;
  bool _ascending = true;
  final Set<String> _busyIds = {};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  // --- Actions ---------------------------------------------------------------

  void _exportCsv(List<ProgramRow> rows) {
    Clipboard.setData(ClipboardData(text: programsCsv(rows)));
    showWsToast(
      context,
      'CSV copied to clipboard (${wsPlural(rows.length, 'program')}).',
    );
  }

  Future<void> _toggleActive(ProgramRow row) async {
    final s = row.scholarship;
    if (_busyIds.contains(s.id)) return;
    final makeActive = !s.isActive;
    final ok = await showWsConfirm(
      context,
      title: makeActive ? 'Activate "${s.title}"?' : 'Pause "${s.title}"?',
      message: makeActive
          ? 'The program will be open for live intake again.'
          : 'Students will no longer see this program as open for applications until it is activated again.',
      confirmLabel: makeActive ? 'Activate program' : 'Pause program',
      danger: !makeActive,
    );
    if (!ok || !mounted) return;
    setState(() => _busyIds.add(s.id));
    try {
      await ref
          .read(adminScholarshipsControllerProvider)
          .toggleActive(s, makeActive);
      if (mounted) {
        showWsToast(
          context,
          makeActive ? 'Program activated.' : 'Program paused.',
        );
      }
    } catch (_) {
      if (mounted) {
        showWsToast(
          context,
          'Could not update the program. Please try again.',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busyIds.remove(s.id));
    }
  }

  Future<void> _flag(ProgramRow row) async {
    final saved = await showFlagProgramDialog(
      context,
      row: row,
      onSubmit: (reason) => ref
          .read(adminScholarshipsControllerProvider)
          .flagScholarship(scholarship: row.scholarship, reason: reason),
    );
    if (saved && mounted) {
      showWsToast(context, 'Program flagged for review.');
    }
  }

  Future<void> _handle(ProgramRow row, ProgramAction action) async {
    switch (action) {
      case ProgramAction.toggle:
        return _toggleActive(row);
      case ProgramAction.flag:
        return _flag(row);
      case ProgramAction.inspect:
        final next = await showProgramDetails(context, row);
        if (!mounted || next == null) return;
        return _handle(row, next);
    }
  }

  void _sortBy(ProgramSortKey key) => setState(() {
    if (_sortKey == key) {
      if (_ascending) {
        _ascending = false;
      } else {
        _sortKey = null;
        _ascending = true;
      }
    } else {
      _sortKey = key;
      _ascending = true;
    }
  });

  // --- Build -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final scholarshipsAsync = ref.watch(adminScholarshipsProvider);
    final demand =
        ref.watch(adminScholarshipDemandProvider).valueOrNull ??
        <String, int>{};
    final providersMap =
        ref.watch(adminScholarshipProvidersMapProvider).valueOrNull ??
        <String, Map<String, dynamic>>{};
    final verifMap = <String, ProviderVerification>{
      for (final v
          in ref.watch(adminProviderVerificationsProvider).valueOrNull ??
              <ProviderVerification>[])
        v.userId: v,
    };
    final query = ref.watch(adminScholarshipSearchQueryProvider);
    final status = ref.watch(adminScholarshipFilterProvider);

    return scholarshipsAsync.when(
      loading: () => WsPage(
        children: [
          _header(const []),
          const SizedBox(height: WsSpace.x8),
          const WsLoadingRows(count: 5),
        ],
      ),
      error: (err, _) => WsPage(
        children: [
          _header(const []),
          const SizedBox(height: WsSpace.x8),
          WsError(
            message: 'The programs list could not be loaded. Check your connection and try again.',
            onRetry: () {
              ref.invalidate(adminScholarshipsProvider);
              ref.invalidate(adminScholarshipDemandProvider);
            },
          ),
        ],
      ),
      data: (all) {
        final rows = [
          for (final s in all)
            ProgramRow(
              scholarship: s,
              providerName: adminProgramProviderName(s, providersMap),
              demand: demand[s.id] ?? 0,
              verified:
                  s.createdBy != null && verifMap[s.createdBy]?.status == 'approved',
            ),
        ];
        return _loaded(context, rows, all, verifMap, query, status);
      },
    );
  }

  Widget _header(List<ProgramRow> rows) => WsPageHeader(
    title: 'Programs',
    subtitle: 'Every scholarship program on the platform, across all providers.',
    actions: [
      WsButton(
        label: 'Export CSV',
        icon: Icons.ios_share_rounded,
        onPressed: rows.isEmpty ? null : () => _exportCsv(rows),
      ),
    ],
  );

  Widget _loaded(
    BuildContext context,
    List<ProgramRow> rows,
    List<Scholarship> all,
    Map<String, ProviderVerification> verifMap,
    String query,
    String status,
  ) {
    final active = rows.where((r) => r.isActive).length;
    final paused = rows.length - active;
    final needsReview = rows.where((r) => programNeedsReview(r.scholarship)).length;
    final totalValue = rows.fold<double>(0, (a, r) => a + r.scholarship.amount);
    final totalSlots = rows.fold<int>(0, (a, r) => a + (r.scholarship.slots ?? 0));
    final totalApps = rows.fold<int>(0, (a, r) => a + r.demand);

    var filtered = rows.where((r) {
      final s = r.scholarship;
      if (status == 'active' && !r.isActive) return false;
      if (status == 'inactive' && r.isActive) return false;
      if (status == 'flagged' && !programNeedsReview(s)) return false;
      if (!programMatchesScope(s, _scope)) return false;
      if (!programMatchesProviderType(s, _providerType, verifMap)) return false;
      return programMatchesSearch(r, query);
    }).toList();
    filtered = sortPrograms(filtered, _sortKey, _ascending);

    final filtersActive =
        query.isNotEmpty || status != 'all' || _scope != 'all' || _providerType != 'all';

    return WsPage(
      children: [
        _header(rows),
        const SizedBox(height: WsSpace.x8),
        WsMetricStrip(
          metrics: [
            WsMetric(
              label: 'Programs',
              value: '${rows.length}',
              caption: '$active active, $paused paused',
            ),
            WsMetric(
              label: 'Listed value',
              value: wsPeso(totalValue),
              caption: 'Stated amounts, not funds paid',
            ),
            WsMetric(
              label: 'Slots',
              value: '$totalSlots',
              caption: '${wsPlural(totalApps, 'application')} recorded',
            ),
            WsMetric(
              label: 'Needs review',
              value: '$needsReview',
              caption: 'Closed or no slots declared',
              captionTone: needsReview > 0 ? WsTone.warning : WsTone.neutral,
            ),
          ],
        ),
        const SizedBox(height: WsSpace.x8),
        _filters(rows.length, active, paused, needsReview, status),
        const SizedBox(height: WsSpace.x4),
        if (filtered.isEmpty)
          Container(
            decoration: wsPanel(context: context),
            child: WsEmpty(
              icon: Icons.school_outlined,
              title: rows.isEmpty
                  ? 'No programs yet'
                  : 'No matching programs',
              message: rows.isEmpty
                  ? 'Programs created by providers will appear here.'
                  : 'Try a different search, status, or filter.',
              action: filtersActive
                  ? WsButton(label: 'Clear filters', small: true, onPressed: _clearFilters)
                  : null,
            ),
          )
        else ...[
          LayoutBuilder(
            builder: (context, c) => c.maxWidth >= kProgramsTableWidth
                ? ProgramsTable(
                    rows: filtered,
                    sortKey: _sortKey,
                    ascending: _ascending,
                    onSort: _sortBy,
                    onAction: _handle,
                    busyIds: _busyIds,
                  )
                : ProgramsStackedList(
                    rows: filtered,
                    onAction: _handle,
                    busyIds: _busyIds,
                  ),
          ),
          const SizedBox(height: WsSpace.x3),
          Text(
            filtered.length == rows.length
                ? wsPlural(rows.length, 'program')
                : '${filtered.length} of ${wsPlural(rows.length, 'program')}',
            style: WsText.tabular(WsText.small(context.adapt(WsColors.n400))),
          ),
        ],
        if (rows.isNotEmpty) ...[
          const SizedBox(height: WsSpace.x10),
          ProgramsInsights(scholarships: all),
        ],
      ],
    );
  }

  void _clearFilters() {
    _search.clear();
    ref.read(adminScholarshipSearchQueryProvider.notifier).state = '';
    ref.read(adminScholarshipFilterProvider.notifier).state = 'all';
    setState(() {
      _scope = 'all';
      _providerType = 'all';
    });
  }

  Widget _filters(int total, int active, int paused, int review, String status) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        WsSegmented<String>(
          value: status,
          onChanged: (v) =>
              ref.read(adminScholarshipFilterProvider.notifier).state = v,
          segments: [
            WsSegment('all', 'All', count: total),
            WsSegment('active', 'Active', count: active),
            WsSegment('inactive', 'Paused', count: paused),
            WsSegment('flagged', 'Needs review', count: review),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AdminFilterMenu<String>(
              label: 'Provider',
              value: _providerType,
              options: const [
                AdminMenuOption('all', 'All providers'),
                AdminMenuOption('org', 'Organizations'),
                AdminMenuOption('individual', 'Individuals'),
              ],
              onChanged: (v) => setState(() => _providerType = v),
            ),
            AdminFilterMenu<String>(
              label: 'Scope',
              value: _scope,
              options: const [
                AdminMenuOption('all', 'All'),
                AdminMenuOption('nationwide', 'Nationwide'),
                AdminMenuOption('ncr', 'NCR'),
                AdminMenuOption('regional', 'Regional'),
              ],
              onChanged: (v) => setState(() => _scope = v),
            ),
            WsSearchField(
              controller: _search,
              hint: 'Search programs or providers',
              width: 260,
              onChanged: (v) =>
                  ref.read(adminScholarshipSearchQueryProvider.notifier).state =
                      v.trim().toLowerCase(),
            ),
          ],
        ),
      ],
    );
  }
}
