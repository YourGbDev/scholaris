// lib/admin/screens/reports_analytics_screen.dart
//
// Admin Console: Reports & Platform Analytics (Screen 6 Rebuild)
// Strictly real data: 100% wired to live Supabase queries across core tables.
// Zero fabricated metrics, zero fake compliance stamps, zero fake report sections.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scholaris/features/admin/presentation/admin_home_screen.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_format.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_reports_widgets.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_tokens.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_trend_chart.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'audit_trail_screen.dart';

// =============================================================================
// 1. Domain Model: ReportsAnalyticsData
// =============================================================================

class ReportsAnalyticsData {
  const ReportsAnalyticsData({
    required this.applicationStatusCounts,
    required this.profileRoleCounts,
    required this.totalScholarshipValue,
    required this.scholarshipCount,
    required this.recentAuditLogs,
    this.applicationDates = const [],
    this.accountDates = const [],
  });

  final Map<String, int> applicationStatusCounts;
  final Map<String, int> profileRoleCounts;
  final double totalScholarshipValue;
  final int scholarshipCount;
  final List<AuditLogEntry> recentAuditLogs;

  /// When each non-draft application was submitted (for the weekly trend).
  final List<DateTime> applicationDates;

  /// When each account was created (for the weekly trend).
  final List<DateTime> accountDates;
}

// =============================================================================
// 2. Data Provider
// =============================================================================

final reportsAnalyticsDataProvider = FutureProvider<ReportsAnalyticsData>((
  ref,
) async {
  final supabase = Supabase.instance.client;

  // Run all 4 queries concurrently in parallel
  final results = await Future.wait([
    // The dates feed the weekly trends; both columns already exist.
    supabase.from('applications').select('status, applied_at'),
    supabase.from('profiles').select('role, created_at'),
    supabase.from('scholarships').select('amount'),
    supabase
        .from('audit_logs')
        .select('*')
        .order('created_at', ascending: false)
        .limit(5),
  ]);

  final appsResponse = results[0] as List;
  final profilesResponse = results[1] as List;
  final scholarshipsResponse = results[2] as List;
  final auditResponse = results[3] as List;

  // 1. Applications by status
  final appStatusMap = <String, int>{
    'draft': 0,
    'submitted': 0,
    'under_review': 0,
    'shortlisted': 0,
    'approved': 0,
    'awarded': 0,
    'rejected': 0,
    'withdrawn': 0,
  };
  DateTime? dateOf(Object? raw) =>
      raw is String && raw.isNotEmpty ? DateTime.tryParse(raw) : null;

  final applicationDates = <DateTime>[];
  for (final row in appsResponse) {
    final s = row['status'] as String? ?? 'unknown';
    appStatusMap[s] = (appStatusMap[s] ?? 0) + 1;
    // Drafts were never submitted, so they do not count toward the trend.
    final submitted = s == 'draft' ? null : dateOf(row['applied_at']);
    if (submitted != null) applicationDates.add(submitted);
  }

  // 2. Profiles by role
  final profileRoleMap = <String, int>{};
  final accountDates = <DateTime>[];
  for (final row in profilesResponse) {
    final r = row['role'] as String? ?? 'unknown';
    profileRoleMap[r] = (profileRoleMap[r] ?? 0) + 1;
    final created = dateOf(row['created_at']);
    if (created != null) accountDates.add(created);
  }

  // 3. Scholarship coverage sum
  double sumValue = 0;
  for (final row in scholarshipsResponse) {
    final amt = (row['amount'] as num?)?.toDouble() ?? 0;
    sumValue += amt;
  }

  // 4. Recent audit logs (last 5)
  final auditList = List<Map<String, dynamic>>.from(auditResponse)
      .map(AuditLogEntry.fromMap)
      .toList();

  return ReportsAnalyticsData(
    applicationStatusCounts: appStatusMap,
    profileRoleCounts: profileRoleMap,
    totalScholarshipValue: sumValue,
    scholarshipCount: scholarshipsResponse.length,
    recentAuditLogs: auditList,
    applicationDates: applicationDates,
    accountDates: accountDates,
  );
});

// =============================================================================
// 3. UI: ReportsAnalyticsScreen
// =============================================================================

class ReportsAnalyticsScreen extends ConsumerStatefulWidget {
  const ReportsAnalyticsScreen({super.key});

  @override
  ConsumerState<ReportsAnalyticsScreen> createState() =>
      _ReportsAnalyticsScreenState();
}

class _ReportsAnalyticsScreenState
    extends ConsumerState<ReportsAnalyticsScreen> {
  bool _share = false;

  static const _statuses = <(String, String)>[
    ('submitted', 'Submitted'),
    ('under_review', 'Under review'),
    ('shortlisted', 'Shortlisted'),
    ('approved', 'Approved'),
    ('awarded', 'Awarded'),
    ('rejected', 'Rejected'),
    ('withdrawn', 'Withdrawn'),
    ('draft', 'Draft'),
  ];

  static String _n(int v) => v.toString().replaceAllMapped(
    RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
    (m) => '${m[1]},',
  );

  static String _roleName(String role) {
    switch (role.toLowerCase()) {
      case 'admin':
        return 'Administrators';
      case 'provider':
        return 'Grant providers';
      case 'student':
        return 'Students';
      default:
        return role.isEmpty ? role : role[0].toUpperCase() + role.substring(1);
    }
  }

  String _value(int count, int total) =>
      _share ? wsPct(count, total) : _n(count);

  @override
  Widget build(BuildContext context) {
    final reportsAsync = ref.watch(reportsAnalyticsDataProvider);

    return reportsAsync.when(
      loading: () => WsPage(
        children: [
          _header(refreshing: true),
          const SizedBox(height: 32),
          const WsLoadingRows(count: 4),
        ],
      ),
      error: (_, _) => WsPage(
        children: [
          _header(),
          const SizedBox(height: 32),
          WsError(
            message: 'Analytics summaries could not load. Check your connection and try again.',
            onRetry: () => ref.invalidate(reportsAnalyticsDataProvider),
          ),
        ],
      ),
      data: (data) {
        final appTotal = data.applicationStatusCounts.values.fold<int>(
          0,
          (a, b) => a + b,
        );
        final profileTotal = data.profileRoleCounts.values.fold<int>(
          0,
          (a, b) => a + b,
        );
        final roles = data.profileRoleCounts.keys.toList()..sort();

        final statusPanel = WsReportSection(
          title: 'Applications by status',
          meta: '${_n(appTotal)} total',
          child: WsReportPanel(
            child: WsBarList(
              rows: [
                for (final s in _statuses)
                  WsBarRow(
                    label: s.$2,
                    value: _value(
                      data.applicationStatusCounts[s.$1] ?? 0,
                      appTotal,
                    ),
                    fraction: appTotal > 0
                        ? (data.applicationStatusCounts[s.$1] ?? 0) / appTotal
                        : 0,
                  ),
              ],
            ),
          ),
        );
        final rolePanel = WsReportSection(
          title: 'Profiles by role',
          meta: '${_n(profileTotal)} registered',
          child: WsReportPanel(
            child: roles.isEmpty
                ? Text('No profiles recorded yet.', style: WsText.small(context.adapt(WsColors.n500)))
                : WsBarList(
                    rows: [
                      for (final r in roles)
                        WsBarRow(
                          label: _roleName(r),
                          value: _value(
                            data.profileRoleCounts[r] ?? 0,
                            profileTotal,
                          ),
                          fraction: profileTotal > 0
                              ? (data.profileRoleCounts[r] ?? 0) / profileTotal
                              : 0,
                        ),
                    ],
                  ),
          ),
        );

        return WsPage(
          children: [
            _header(),
            const SizedBox(height: 24),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                WsSelect<bool>(
                  label: 'Show',
                  width: 220,
                  value: _share,
                  options: const [(false, 'Counts'), (true, 'Share of total')],
                  onChanged: (v) => setState(() => _share = v),
                ),
                Text('Live data, all time', style: WsText.small(context.adapt(WsColors.n500))),
              ],
            ),
            const SizedBox(height: 24),
            WsMetricStrip(
              metrics: [
                WsMetric(
                  label: 'Applications',
                  value: _n(appTotal),
                  caption: 'All statuses',
                ),
                WsMetric(
                  label: 'Registered profiles',
                  value: _n(profileTotal),
                  caption: 'All roles',
                ),
                WsMetric(
                  label: 'Listed scholarships',
                  value: _n(data.scholarshipCount),
                  caption: 'Includes closed listings',
                ),
                WsMetric(
                  label: 'Declared award value',
                  value: wsPeso(data.totalScholarshipValue),
                  caption: 'Sum of listed amounts',
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Declared value is the sum of program amounts, not funding held or money sent.',
              style: WsText.small(context.adapt(WsColors.n500)),
            ),
            const SizedBox(height: 40),
            // Change over time: two charts on one shared week axis, each on
            // its own scale (never one chart with two y-axes).
            const WsSectionHeader(
              title: 'Trends',
              meta: 'Weekly · last 12 complete weeks',
            ),
            LayoutBuilder(
              builder: (context, c) {
                final applications = WsTrendCard(
                  title: 'Applications submitted',
                  series: wsWeeklySeries(data.applicationDates),
                  unit: 'application',
                  unitPlural: 'applications',
                );
                final accounts = WsTrendCard(
                  title: 'New accounts',
                  series: wsWeeklySeries(data.accountDates),
                  unit: 'account',
                  unitPlural: 'accounts',
                );
                return c.maxWidth >= 900
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: applications),
                          const SizedBox(width: 24),
                          Expanded(child: accounts),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          applications,
                          const SizedBox(height: 16),
                          accounts,
                        ],
                      );
              },
            ),
            const SizedBox(height: 40),
            LayoutBuilder(
              builder: (context, c) => c.maxWidth >= 900
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: statusPanel),
                        const SizedBox(width: 24),
                        Expanded(child: rolePanel),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        statusPanel,
                        const SizedBox(height: 40),
                        rolePanel,
                      ],
                    ),
            ),
            const SizedBox(height: 40),
            WsSectionHeader(
              title: 'Recent activity',
              actionLabel: 'View full audit log',
              onAction: () =>
                  ref.read(adminTabIndexProvider.notifier).selectTab(7),
            ),
            if (data.recentAuditLogs.isEmpty)
              Container(
                decoration: wsPanel(context: context),
                child: const WsEmpty(
                  icon: Icons.history_rounded,
                  title: 'No activity recorded yet',
                ),
              )
            else
              WsList(
                children: [
                  for (final e in data.recentAuditLogs) _RecentRow(entry: e),
                ],
              ),
          ],
        );
      },
    );
  }

  Widget _header({bool refreshing = false}) => WsPageHeader(
    title: 'Analytics',
    subtitle:
        'Live platform summaries across applications, profiles and listings.',
    actions: [
      WsButton(
        label: 'Refresh',
        icon: Icons.refresh_rounded,
        busy: refreshing,
        onPressed: () => ref.invalidate(reportsAnalyticsDataProvider),
      ),
    ],
  );
}

class _RecentRow extends StatelessWidget {
  const _RecentRow({required this.entry});
  final AuditLogEntry entry;

  @override
  Widget build(BuildContext context) => WsRow(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                formatAuditActionLabel(entry.action),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: WsText.rowTitle(context.adapt(WsColors.n900)),
              ),
              const SizedBox(height: 2),
              Text(
                '${entry.actorEmail ?? 'System'} · ${entry.targetType}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: WsText.small(context.adapt(WsColors.n500)),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Text(
          wsRelative(entry.createdAt),
          style: WsText.tabular(WsText.small(context.adapt(WsColors.n400))),
        ),
      ],
    ),
  );
}
