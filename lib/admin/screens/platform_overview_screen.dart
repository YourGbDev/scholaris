// Super-admin Overview: date + greeting, platform totals, queues that need the
// owner's attention and recent recorded activity.
//
// Strictly real data: live Supabase counts across core tables, the existing
// provider-verification and safety-report queues, and the audit log. Nothing
// here is simulated, scored or inferred.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:scholaris/shared/theme/scholaris_colors.dart';

import '../../features/admin/presentation/admin_home_screen.dart';
import '../../features/provider/presentation/workspace/ws_components.dart';
import '../../features/provider/presentation/workspace/ws_format.dart';
import '../../features/provider/presentation/workspace/ws_tokens.dart';
import '../../features/provider/providers/provider_verification_provider.dart';
import '../../features/provider/repositories/support_concern_repository.dart';
import '../../features/safety/data/safety_report_repository.dart';
import 'audit_trail_screen.dart';

// =============================================================================
// 1. Domain Model: PlatformOverviewData
// =============================================================================

class PlatformOverviewData {
  const PlatformOverviewData({
    required this.registeredUsers,
    required this.activeScholarships,
    required this.totalScholarshipValue,
    required this.applications,
    required this.providerVerifications,
    required this.auditEvents,
    required this.loginAttempts,
    required this.bookmarks,
  });

  final int registeredUsers;
  final int activeScholarships;
  final double totalScholarshipValue;
  final int applications;
  final int providerVerifications;
  final int auditEvents;
  final int loginAttempts;
  final int bookmarks;
}

// =============================================================================
// 2. Data Providers
// =============================================================================

final platformOverviewDataProvider = FutureProvider<PlatformOverviewData>((
  ref,
) async {
  final supabase = Supabase.instance.client;

  Future<int> fetchCount(String table) async {
    try {
      final res = await supabase
          .from(table)
          .select('id')
          .count(CountOption.exact);
      return res.count;
    } catch (_) {
      final res = await supabase.from(table).select('id');
      return (res as List).length;
    }
  }

  final results = await Future.wait<dynamic>([
    fetchCount('profiles'),
    supabase.from('scholarships').select('id, amount, is_active'),
    fetchCount('applications'),
    fetchCount('provider_verifications'),
    fetchCount('audit_logs'),
    fetchCount('login_attempts'),
    fetchCount('bookmarks'),
  ]);

  final scholarshipsList = results[1] as List;
  double sumValue = 0;
  for (final row in scholarshipsList) {
    final amt = (row['amount'] as num?)?.toDouble() ?? 0;
    sumValue += amt;
  }

  return PlatformOverviewData(
    registeredUsers: results[0] as int,
    activeScholarships:
        scholarshipsList.where((row) => row['is_active'] == true).length,
    totalScholarshipValue: sumValue,
    applications: results[2] as int,
    providerVerifications: results[3] as int,
    auditEvents: results[4] as int,
    loginAttempts: results[5] as int,
    bookmarks: results[6] as int,
  );
});

/// Latest recorded audit events (read-only, newest first).
final platformRecentActivityProvider = FutureProvider<List<AuditLogEntry>>((
  ref,
) async {
  final rows = await Supabase.instance.client
      .from('audit_logs')
      .select('*')
      .order('created_at', ascending: false)
      .limit(6);
  return List<Map<String, dynamic>>.from(rows)
      .map(AuditLogEntry.fromMap)
      .toList();
});

// =============================================================================
// 3. UI: PlatformOverviewScreen
// =============================================================================

class PlatformOverviewScreen extends ConsumerWidget {
  const PlatformOverviewScreen({super.key, this.onProviders, this.onReports});
  final VoidCallback? onProviders;
  final VoidCallback? onReports;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overviewAsync = ref.watch(platformOverviewDataProvider);
    final providers = ref.watch(adminProviderVerificationsProvider);
    final concerns = ref.watch(supportConcernsProvider(null));
    final safety = ref.watch(adminSafetyReportsProvider);
    final now = DateTime.now();

    final goProviders = onProviders ?? () {};
    final goReports = onReports ?? () {};

    final attention = <Widget>[
      _providerRow(providers, ref, goProviders),
      _safetyRow(concerns, safety, ref, goReports),
    ];

    return WsPage(
      maxWidth: 1180,
      children: [
        Text(wsLongDate(now), style: WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 13)),
        const SizedBox(height: 4),
        WsPageHeader(
          greeting: true,
          title: wsGreeting(now),
          subtitle:
              'Provider approvals, student safety and platform oversight.',
        ),
        const SizedBox(height: 32),
        ...overviewAsync.when(
          skipLoadingOnRefresh: false,
          loading: () => [
            const WsSectionHeader(title: 'Platform totals'),
            const WsMetricStrip(metrics: _loadingTotals),
            const SizedBox(height: 40),
            const WsSectionHeader(title: 'Recorded activity'),
            const WsMetricStrip(metrics: _loadingActivity),
          ],
          error: (_, _) => [
            const WsSectionHeader(title: 'Platform totals'),
            WsError(
              message: 'Platform statistics are unavailable. Your review queues below still work.',
              onRetry: () => ref.invalidate(platformOverviewDataProvider),
            ),
          ],
          data: (d) => [
            const WsSectionHeader(title: 'Platform totals'),
            WsMetricStrip(
              metrics: [
                WsMetric(
                  label: 'Registered users',
                  value: _n(d.registeredUsers),
                  caption: 'Platform accounts',
                ),
                WsMetric(
                  label: 'Listed scholarships',
                  value: _n(d.activeScholarships),
                  caption: 'Active listings only',
                ),
                WsMetric(
                  label: 'Applications',
                  value: _n(d.applications),
                  caption: 'Across all programs',
                ),
                WsMetric(
                  label: 'Provider verifications',
                  value: _n(d.providerVerifications),
                  caption: 'All statuses',
                ),
              ],
            ),
            const SizedBox(height: 40),
            const WsSectionHeader(title: 'Recorded activity'),
            WsMetricStrip(
              metrics: [
                WsMetric(
                  label: 'Listed award value',
                  value: wsPeso(d.totalScholarshipValue),
                  caption: 'Sum of listed amounts',
                ),
                WsMetric(
                  label: 'Audit events',
                  value: _n(d.auditEvents),
                  caption: 'Recorded actions',
                ),
                WsMetric(
                  label: 'Login attempts',
                  value: _n(d.loginAttempts),
                  caption: 'Successful or not',
                ),
                WsMetric(
                  label: 'Bookmarks',
                  value: _n(d.bookmarks),
                  caption: 'Saved by students',
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'What these numbers are not: listed award value is the sum of program amounts, not funding held or money sent. '
              'Counts reflect the current platform state; historical trends will appear as the platform grows.',
              style: WsText.small(context.adapt(WsColors.n500)),
            ),
          ],
        ),
        const SizedBox(height: 40),
        const WsSectionHeader(title: 'Needs attention'),
        WsList(children: attention),
        const SizedBox(height: 8),
        Text(
          'Existing queues only. Reports are not findings of wrongdoing.',
          style: WsText.small(context.adapt(WsColors.n500)),
        ),
        const SizedBox(height: 40),
        WsSectionHeader(
          title: 'Recent activity',
          actionLabel: 'Open audit log',
          onAction: () => ref.read(adminTabIndexProvider.notifier).selectTab(7),
        ),
        const _RecentActivity(),
      ],
    );
  }

  static String _n(int v) => v.toString().replaceAllMapped(
    RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
    (m) => '${m[1]},',
  );

  static const _loadingTotals = [
    WsMetric(label: 'Registered users', value: '—', available: false),
    WsMetric(label: 'Listed scholarships', value: '—', available: false),
    WsMetric(label: 'Applications', value: '—', available: false),
    WsMetric(label: 'Provider verifications', value: '—', available: false),
  ];
  static const _loadingActivity = [
    WsMetric(label: 'Listed award value', value: '—', available: false),
    WsMetric(label: 'Audit events', value: '—', available: false),
    WsMetric(label: 'Login attempts', value: '—', available: false),
    WsMetric(label: 'Bookmarks', value: '—', available: false),
  ];

  Widget _providerRow(
    AsyncValue<List<dynamic>> providers,
    WidgetRef ref,
    VoidCallback onTap,
  ) {
    return providers.when(
      skipLoadingOnRefresh: false,
      loading: () => const _AttentionRow(
        icon: Icons.hourglass_top_rounded,
        tone: WsTone.neutral,
        title: 'Loading provider applications…',
        body: 'Organization and individual submissions',
      ),
      error: (_, _) => _AttentionRow(
        icon: Icons.warning_amber_rounded,
        tone: WsTone.danger,
        title: 'Provider applications unavailable',
        body: 'Open the queue or try loading it again.',
        action: 'Retry',
        onTap: () => ref.invalidate(adminProviderVerificationsProvider),
      ),
      data: (rows) {
        final pending = rows.where((r) => r.isPending).toList();
        final orgs = pending
            .where((r) => r.providerType == 'organization')
            .length;
        final individuals = pending.length - orgs;
        return _AttentionRow(
          icon: Icons.verified_user_outlined,
          tone: pending.isEmpty ? WsTone.neutral : WsTone.warning,
          title: pending.isEmpty
              ? 'No pending provider applications'
              : '${pending.length} pending provider applications',
          body:
              '${wsPlural(orgs, 'organization')} · ${wsPlural(individuals, 'individual')}',
          action: 'Review providers',
          onTap: onTap,
        );
      },
    );
  }

  Widget _safetyRow(
    AsyncValue<List<Map<String, dynamic>>> concerns,
    AsyncValue<List<dynamic>> safety,
    WidgetRef ref,
    VoidCallback onTap,
  ) {
    if (concerns.isLoading || safety.isLoading) {
      return const _AttentionRow(
        icon: Icons.hourglass_top_rounded,
        tone: WsTone.neutral,
        title: 'Loading safety reports…',
        body: 'Private student reports',
      );
    }
    if (concerns.hasError || safety.hasError) {
      return _AttentionRow(
        icon: Icons.warning_amber_rounded,
        tone: WsTone.danger,
        title: 'Safety reports unavailable',
        body: 'The queue could not be loaded. Please retry.',
        action: 'Retry',
        onTap: () {
          ref.invalidate(supportConcernsProvider(null));
          ref.invalidate(adminSafetyReportsProvider);
        },
      );
    }
    final legacy = concerns.value ?? const [];
    final openLegacy = legacy
        .where(
          (r) =>
              r['category'] != 'payment_record_correction' &&
              ['open', 'under_review'].contains(r['status']),
        )
        .toList();
    final legacyUrgent = openLegacy
        .where(
          (r) => [
            'unsafe_request',
            'unsafe_meetup',
            'harassment',
            'threat',
          ].contains(r['category']),
        )
        .length;
    final openNew = (safety.value ?? const [])
        .where((r) => r.isOpen || r.isUnderReview)
        .toList();
    final newUrgent = openNew.where((r) => r.isUrgentCategory).length;
    final totalOpen = openLegacy.length + openNew.length;
    final totalUrgent = legacyUrgent + newUrgent;

    return _AttentionRow(
      icon: totalUrgent > 0 ? Icons.flag_rounded : Icons.shield_outlined,
      tone: totalUrgent > 0 ? WsTone.danger : WsTone.neutral,
      title: totalUrgent > 0
          ? '${wsPlural(totalUrgent, 'urgent report')} ${totalUrgent == 1 ? 'needs' : 'need'} review'
          : totalOpen == 0
          ? 'No unresolved student reports'
          : '${wsPlural(totalOpen, 'student report')} awaiting review',
      body: totalUrgent > 0 && totalOpen > totalUrgent
          ? '$totalOpen unresolved in total. Review concerns carefully.'
          : 'Review concerns carefully. Reports are not findings of wrongdoing.',
      action: 'Review safety reports',
      onTap: onTap,
    );
  }
}

class _AttentionRow extends StatelessWidget {
  const _AttentionRow({
    required this.icon,
    required this.tone,
    required this.title,
    required this.body,
    this.action,
    this.onTap,
  });
  final IconData icon;
  final WsTone tone;
  final String title;
  final String body;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      WsTone.warning => (context.adapt(WsColors.amber50), context.adapt(WsColors.amber700)),
      WsTone.danger => (context.adapt(WsColors.red50), context.adapt(WsColors.red700)),
      WsTone.success => (context.adapt(WsColors.brand50), context.adapt(WsColors.brand700)),
      _ => (context.adapt(WsColors.n100), context.adapt(WsColors.n700)),
    };
    final iconBox = Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, size: 16, color: fg),
    );
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: WsText.rowTitle(context.adapt(WsColors.n900)).copyWith(fontSize: 14)),
        const SizedBox(height: 2),
        Text(body, style: WsText.small(context.adapt(WsColors.n500)).copyWith(fontSize: 13, height: 1.5)),
      ],
    );
    final button = action == null
        ? null
        : WsButton(label: action!, small: true, onPressed: onTap);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: LayoutBuilder(
        builder: (context, c) {
          final stacked =
              c.maxWidth < 520 ||
              MediaQuery.textScalerOf(context).scale(1) >= 1.5;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              iconBox,
              const SizedBox(width: 16),
              Expanded(
                child: stacked && button != null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [copy, const SizedBox(height: 12), button],
                      )
                    : copy,
              ),
              if (!stacked && button != null) ...[
                const SizedBox(width: 16),
                button,
              ],
            ],
          );
        },
      ),
    );
  }
}

class _RecentActivity extends ConsumerWidget {
  const _RecentActivity();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logs = ref.watch(platformRecentActivityProvider);
    return logs.when(
      loading: () => const WsLoadingRows(count: 3),
      error: (_, _) => WsError(
        message: 'Recent activity could not load.',
        onRetry: () => ref.invalidate(platformRecentActivityProvider),
      ),
      data: (rows) {
        if (rows.isEmpty) {
          return Container(
            decoration: wsPanel(context: context),
            child: const WsEmpty(
              icon: Icons.history_rounded,
              title: 'No activity recorded yet',
              message: 'Audited actions will appear here as they happen.',
            ),
          );
        }
        return WsList(
          children: [
            for (final e in rows)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    WsAvatar(name: e.actorEmail ?? 'System', size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.action.replaceAll('_', ' '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: WsText.rowTitle(context.adapt(WsColors.n900)),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${e.actorEmail ?? 'System'} · ${e.targetType}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: WsText.small(context.adapt(WsColors.n500)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      wsRelative(e.createdAt),
                      style: WsText.tabular(WsText.small(context.adapt(WsColors.n400))),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
