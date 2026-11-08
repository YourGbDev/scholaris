// Super-admin Applications screen: header, status segments with counts,
// program/provider filters, search, and a sortable table that opens the
// detail panel.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scholaris/features/admin/presentation/admin_scholarships_provider.dart';
import 'package:scholaris/features/admin/presentation/widgets/admin_table_kit.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_format.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_tokens.dart';

import 'application_panel.dart';
import 'application_record.dart';
import 'application_status.dart';
import 'applications_table.dart';

class ApplicationsView extends ConsumerStatefulWidget {
  const ApplicationsView({super.key, this.initialInspectApproved = false});

  final bool initialInspectApproved;

  @override
  ConsumerState<ApplicationsView> createState() => _ApplicationsViewState();
}

class _ApplicationsViewState extends ConsumerState<ApplicationsView> {
  static const _statusKeys = [
    ('draft', 'Draft'),
    ('submitted', 'Submitted'),
    ('under_review', 'Under review'),
    ('shortlisted', 'Shortlisted'),
    ('approved', 'Approved'),
    ('awarded', 'Awarded'),
    ('rejected', 'Rejected'),
    ('withdrawn', 'Withdrawn'),
  ];

  final _search = TextEditingController();
  bool _isDetailOpen = false;
  String _program = 'all';
  String _provider = 'all';
  ApplicationSortKey? _sortKey;
  bool _ascending = true;

  @override
  void didUpdateWidget(ApplicationsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialInspectApproved) {
      _checkAndAutoOpen();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Map<String, Map<String, dynamic>> get _providersMap =>
      ref.read(adminScholarshipProvidersMapProvider).valueOrNull ??
      <String, Map<String, dynamic>>{};

  String _providerName(ApplicationRecord r, [Map<String, Map<String, dynamic>>? map]) {
    final info = r.scholarshipCreatedBy != null
        ? (map ?? _providersMap)[r.scholarshipCreatedBy]
        : null;
    String? clean(dynamic v) {
      final s = v?.toString().trim();
      return (s == null || s.isEmpty) ? null : s;
    }

    return clean(info?['organization']) ??
        clean(info?['full_name']) ??
        r.scholarshipProvider ??
        kApplicationNotRecorded;
  }

  void _open(ApplicationRecord r) {
    showApplicationPanel(context, r, providerName: _providerName(r));
  }

  void _checkAndAutoOpen([List<ApplicationRecord>? appsList]) {
    if (_isDetailOpen) return;
    final apps = appsList ?? ref.read(adminApplicationsProvider).valueOrNull;
    if (apps == null) return;
    final approved = apps.cast<ApplicationRecord?>().firstWhere(
      (a) => a?.status.toLowerCase().trim() == 'approved',
      orElse: () => null,
    );
    if (approved == null) return;
    _isDetailOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showApplicationPanel(
        context,
        approved,
        providerName: _providerName(approved),
      ).then((_) => _isDetailOpen = false);
    });
  }

  void _sortBy(ApplicationSortKey key) => setState(() {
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

  void _clearFilters() {
    _search.clear();
    ref.read(adminApplicationSearchQueryProvider.notifier).state = '';
    ref.read(adminApplicationStatusFilterProvider.notifier).state = 'all';
    setState(() {
      _program = 'all';
      _provider = 'all';
    });
  }

  Widget _header(int? total) => WsPageHeader(
    title: 'Applications',
    subtitle: total == null
        ? 'Student applications across all programs.'
        : '${wsPlural(total, 'student application')} across all programs.',
  );

  @override
  Widget build(BuildContext context) {
    final appsAsync = ref.watch(adminApplicationsProvider);
    final providersMap =
        ref.watch(adminScholarshipProvidersMapProvider).valueOrNull ??
        <String, Map<String, dynamic>>{};
    final query = ref.watch(adminApplicationSearchQueryProvider);
    final status = ref.watch(adminApplicationStatusFilterProvider);

    return appsAsync.when(
      loading: () => WsPage(
        children: [
          _header(null),
          const SizedBox(height: WsSpace.x8),
          const WsLoadingRows(count: 6),
        ],
      ),
      error: (err, _) => WsPage(
        children: [
          _header(null),
          const SizedBox(height: WsSpace.x8),
          WsError(
            message: 'The applications list could not be loaded. Check your connection and try again.',
            onRetry: () => ref.invalidate(adminApplicationsProvider),
          ),
        ],
      ),
      data: (all) {
        if (!_isDetailOpen &&
            (widget.initialInspectApproved ||
                Uri.base.queryParameters['inspect'] == 'approved')) {
          _checkAndAutoOpen(all);
        }
        return _loaded(context, all, providersMap, query, status);
      },
    );
  }

  Widget _loaded(
    BuildContext context,
    List<ApplicationRecord> all,
    Map<String, Map<String, dynamic>> providersMap,
    String query,
    String status,
  ) {
    final rows = [
      for (final r in all) ApplicationRow(r, _providerName(r, providersMap)),
    ];

    final counts = <String, int>{for (final k in _statusKeys) k.$1: 0};
    for (final r in rows) {
      final k = applicationStatusKey(r.record.status);
      counts[k] = (counts[k] ?? 0) + 1;
    }

    final programs = ({
      for (final r in rows)
        if (r.record.scholarshipTitle != null) r.record.scholarshipTitle!,
    }.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())));
    final providers = ({
      for (final r in rows)
        if (r.providerName != kApplicationNotRecorded) r.providerName,
    }.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())));
    final hasUnrecordedProvider = rows.any(
      (r) => r.providerName == kApplicationNotRecorded,
    );

    // Selected filters that no longer exist in the data fall back to "all".
    final program = programs.contains(_program) ? _program : 'all';
    final provider = (providers.contains(_provider) ||
            (_provider == kApplicationNotRecorded && hasUnrecordedProvider))
        ? _provider
        : 'all';

    var filtered = rows.where((r) {
      if (status != 'all' && applicationStatusKey(r.record.status) != status) {
        return false;
      }
      if (program != 'all' && r.record.scholarshipTitle != program) return false;
      if (provider != 'all' && r.providerName != provider) return false;
      if (query.isNotEmpty) {
        final hay =
            '${r.record.applicantName ?? ''} ${r.record.scholarshipTitle ?? ''} '
                    '${r.record.school ?? ''} ${r.providerName}'
                .toLowerCase();
        if (!hay.contains(query)) return false;
      }
      return true;
    }).toList();
    if (_sortKey != null) {
      filtered.sort(
        (a, b) => _ascending
            ? compareApplications(a, b, _sortKey!)
            : compareApplications(b, a, _sortKey!),
      );
    }

    final filtersActive =
        query.isNotEmpty || status != 'all' || program != 'all' || provider != 'all';

    return WsPage(
      children: [
        _header(all.length),
        const SizedBox(height: WsSpace.x8),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            WsSegmented<String>(
              value: status,
              onChanged: (v) =>
                  ref.read(adminApplicationStatusFilterProvider.notifier).state = v,
              segments: [
                WsSegment('all', 'All', count: rows.length),
                for (final k in _statusKeys)
                  WsSegment(k.$1, k.$2, count: counts[k.$1] ?? 0),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                AdminFilterMenu<String>(
                  label: 'Program',
                  value: program,
                  options: [
                    const AdminMenuOption('all', 'All programs'),
                    for (final p in programs) AdminMenuOption(p, p),
                  ],
                  onChanged: (v) => setState(() => _program = v),
                ),
                AdminFilterMenu<String>(
                  label: 'Provider',
                  value: provider,
                  options: [
                    const AdminMenuOption('all', 'All providers'),
                    for (final p in providers) AdminMenuOption(p, p),
                    if (hasUnrecordedProvider)
                      const AdminMenuOption(
                        kApplicationNotRecorded,
                        kApplicationNotRecorded,
                      ),
                  ],
                  onChanged: (v) => setState(() => _provider = v),
                ),
                WsSearchField(
                  controller: _search,
                  hint: 'Search applicant, school or program',
                  width: 280,
                  onChanged: (v) =>
                      ref.read(adminApplicationSearchQueryProvider.notifier).state =
                          v.trim().toLowerCase(),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: WsSpace.x4),
        if (filtered.isEmpty)
          Container(
            decoration: wsPanel(context: context),
            child: WsEmpty(
              icon: Icons.assignment_outlined,
              title: rows.isEmpty ? 'No applications yet' : 'No applications found',
              message: rows.isEmpty
                  ? 'Student applications will appear here once they are started.'
                  : (query.isNotEmpty
                        ? 'No applications match "$query".'
                        : 'Nothing matches the selected filters.'),
              action: filtersActive
                  ? WsButton(label: 'Clear filters', small: true, onPressed: _clearFilters)
                  : null,
            ),
          )
        else ...[
          LayoutBuilder(
            builder: (context, c) => c.maxWidth >= kApplicationsTableWidth
                ? ApplicationsTable(
                    rows: filtered,
                    sortKey: _sortKey,
                    ascending: _ascending,
                    onSort: _sortBy,
                    onOpen: (r) => _open(r.record),
                  )
                : ApplicationsStackedList(
                    rows: filtered,
                    onOpen: (r) => _open(r.record),
                  ),
          ),
          const SizedBox(height: WsSpace.x3),
          Text(
            filtered.length == rows.length
                ? wsPlural(rows.length, 'application')
                : '${filtered.length} of ${wsPlural(rows.length, 'application')}',
            style: WsText.tabular(WsText.small(context.adapt(WsColors.n400))),
          ),
        ],
      ],
    );
  }
}
