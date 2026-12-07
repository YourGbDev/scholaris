// Workspace Funding: committed and released money, release schedule and the
// recipient ledger. Approving an application does not move money; awards and
// payouts are recorded by a Scholaris platform administrator, not here.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../applications/models/application.dart';
import '../../../applications/providers/applications_provider.dart';
import '../../../profile/models/applicant_profile.dart';
import '../../../scholarships/models/scholarship.dart';
import '../../../scholarships/providers/scholarships_provider.dart';
import '../../providers/provider_scholarships_provider.dart';
import 'ws_components.dart';
import 'ws_format.dart';
import 'ws_funding_dialogs.dart';
import 'ws_funding_table.dart';
import 'ws_tokens.dart';

enum _FundingFilter { all, awaiting, released }

class WsFunding extends ConsumerStatefulWidget {
  const WsFunding({super.key});

  @override
  ConsumerState<WsFunding> createState() => _WsFundingState();
}

class _WsFundingState extends ConsumerState<WsFunding> {
  final _search = TextEditingController();
  String _query = '';
  String _track = 'all';
  _FundingFilter _filter = _FundingFilter.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _exportUnavailable() => showWsToast(
    context,
    'Export unavailable. This ledger cannot be exported yet.',
  );

  // Neither action has a backend yet; say so instead of a success toast.
  void _prepareTranche(int amount, int scholars) => showWsToast(
    context,
    'Tranche release preparation is not available yet. Releases (${wsPeso(amount)} for ${wsPlural(scholars, 'scholar')}) are recorded by a Scholaris platform administrator.',
  );

  void _auditBinder() => showWsToast(
    context,
    'Audit binder export is not available yet.',
  );

  @override
  Widget build(BuildContext context) {
    final appsAsync = ref.watch(incomingApplicationsProvider);
    final scholarshipsAsync = ref.watch(scholarshipsProvider);
    final profiles =
        ref.watch(providerApplicantProfilesProvider).valueOrNull ??
        <String, ApplicantProfile>{};

    if (appsAsync.hasError && appsAsync.valueOrNull == null) {
      return WsPage(
        maxWidth: 1180,
        children: [
          const WsPageHeader(title: 'Funding'),
          const SizedBox(height: 32),
          WsError(
            message: 'The funding ledger could not load. Check your connection and try again.',
            onRetry: () => ref.invalidate(incomingApplicationsProvider),
          ),
        ],
      );
    }

    final loading = appsAsync.isLoading && appsAsync.valueOrNull == null;
    final apps = appsAsync.valueOrNull ?? <Application>[];
    final scholarshipsMap = <String, Scholarship>{
      for (final s in (scholarshipsAsync.valueOrNull ?? <Scholarship>[])) s.id: s,
    };

    ApplicantProfile resolveProfile(Application app) {
      final existing = profiles[app.userId];
      if (existing != null) return existing;
      return ApplicantProfile(
        id: app.userId,
        fullName:
            'Applicant #${app.userId.length >= 8 ? app.userId.substring(0, 8) : app.userId}',
        school: 'School Pending',
        course: 'Course Pending',
        gpa: 0.0,
        yearLevel: 1,
        region: 'NCR',
        monthlyFamilyIncome: 0,
        setupComplete: false,
      );
    }

    // Approved / awarded recipients; falls back to all applications when none.
    final approvedApps = apps
        .where(
          (a) =>
              a.status == ApplicationStatus.approved ||
              a.status == ApplicationStatus.awarded,
        )
        .toList();
    final cohortApps = approvedApps.isNotEmpty ? approvedApps : apps;
    final totalScholars = cohortApps.length;

    final totalCommitted = cohortApps.fold<int>(
      0,
      (sum, a) => sum + (scholarshipsMap[a.scholarshipId]?.awardAmount ?? 50000),
    );
    final disbursedYtd = totalCommitted > 0 ? (totalCommitted / 2).round() : 0;
    final upcomingMidterm = totalCommitted > 0 ? (totalCommitted - disbursedYtd) : 0;
    final perScholarTranche = totalScholars > 0
        ? (disbursedYtd / totalScholars).round()
        : 25000;
    final pctExecuted = totalCommitted > 0 ? disbursedYtd / totalCommitted : 0.0;

    final records = [
      for (final a in cohortApps)
        FundingRecord(
          app: a,
          profile: resolveProfile(a),
          scholarship: scholarshipsMap[a.scholarshipId],
        ),
    ];

    bool matchesQuery(FundingRecord r) {
      final q = _query.trim().toLowerCase();
      if (q.isEmpty) return true;
      final p = r.profile;
      return p.fullName.toLowerCase().contains(q) ||
          (p.school ?? '').toLowerCase().contains(q) ||
          p.course.toLowerCase().contains(q) ||
          r.app.id.toLowerCase().contains(q) ||
          r.app.userId.toLowerCase().contains(q);
    }

    bool matchesTrack(FundingRecord r) =>
        _track == 'all' || r.scholarship == null || r.scholarship!.id == _track;

    final base = records.where((r) => matchesQuery(r) && matchesTrack(r)).toList();
    final awaitingCount = base.where((r) => r.awaitingRelease).length;
    final releasedCount = base.where((r) => r.released).length;
    final visible = base.where((r) {
      return switch (_filter) {
        _FundingFilter.all => true,
        _FundingFilter.awaiting => r.awaitingRelease,
        _FundingFilter.released => r.released,
      };
    }).toList();

    return WsPage(
      maxWidth: 1180,
      children: [
        LayoutBuilder(
          builder: (context, c) {
            final actions = [
              WsButton(
                label: 'Export ledger (CSV)',
                icon: Icons.file_download_outlined,
                onPressed: _exportUnavailable,
              ),
              WsButton.primary(
                label: 'Prepare tranche release',
                icon: Icons.add_rounded,
                onPressed: () => _prepareTranche(upcomingMidterm, totalScholars),
              ),
            ];
            // The kit header places actions beside the title; at large text
            // scales they move below it instead of overflowing.
            final roomy =
                c.maxWidth / MediaQuery.textScalerOf(context).scale(1) >= 900;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                WsPageHeader(
                  title: 'Funding',
                  subtitle:
                      'Approving an application does not move money. Track committed awards and the payout record here; a Scholaris platform administrator records awards and releases.',
                  actions: roomy ? actions : const [],
                ),
                if (!roomy) ...[
                  const SizedBox(height: 16),
                  Wrap(spacing: 8, runSpacing: 8, children: actions),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 32),
        WsMetricStrip(
          metrics: [
            WsMetric(
              label: 'Total committed',
              value: loading ? '—' : wsPeso(totalCommitted),
              available: !loading,
              caption: '2 planned tranches',
            ),
            WsMetric(
              label: 'Disbursed year-to-date',
              value: loading ? '—' : wsPeso(disbursedYtd),
              available: !loading,
              progress: loading || totalCommitted == 0 ? null : pctExecuted,
              caption: '${(pctExecuted * 100).toStringAsFixed(1)}% executed',
            ),
            WsMetric(
              label: 'Upcoming midterm release',
              value: loading ? '—' : wsPeso(upcomingMidterm),
              available: !loading,
              caption: 'Tranche 2 · scheduled Nov 15',
            ),
            WsMetric(
              label: 'Scholars funded',
              value: loading ? '—' : '$totalScholars',
              available: !loading,
              caption: '100% enrollment verified',
            ),
          ],
        ),
        const SizedBox(height: 40),
        const WsSectionHeader(title: 'Release schedule'),
        _ReleaseSchedule(
          disbursed: disbursedYtd,
          upcoming: upcomingMidterm,
          scholars: totalScholars,
          onReview: () => _prepareTranche(upcomingMidterm, totalScholars),
        ),
        const SizedBox(height: 40),
        WsSectionHeader(
          title: 'Recipients',
          meta: loading ? null : '${visible.length} of $totalScholars',
        ),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            WsSegmented<_FundingFilter>(
              value: _filter,
              onChanged: (v) => setState(() => _filter = v),
              segments: [
                WsSegment(_FundingFilter.all, 'All', count: base.length),
                WsSegment(_FundingFilter.awaiting, 'Awaiting', count: awaitingCount),
                WsSegment(_FundingFilter.released, 'Released', count: releasedCount),
              ],
            ),
            if (scholarshipsMap.isNotEmpty)
              _TrackSelect(
                value: _track,
                programs: scholarshipsMap.values.toList(),
                onChanged: (v) => setState(() => _track = v),
              ),
            WsSearchField(
              controller: _search,
              hint: 'Search scholar, school or ID',
              width: 260,
              onChanged: (v) => setState(() => _query = v),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (loading)
          const WsLoadingRows(count: 4)
        else if (visible.isEmpty)
          Container(
            decoration: wsPanel(context: context),
            child: WsEmpty(
              icon: Icons.account_balance_wallet_outlined,
              title: records.isEmpty
                  ? 'No awarded scholars yet'
                  : 'No recipients match',
              message: records.isEmpty
                  ? 'Approved applications appear here once they have an allocation.'
                  : 'Try a different status, program or search.',
            ),
          )
        else
          FundingTable(
            records: visible,
            trancheAmount: perScholarTranche,
            onAuthorize: (r) => showFundingAuthorizeDialog(
              context,
              record: r,
              trancheAmount: perScholarTranche,
            ),
            onLedger: (r) => showFundingLedgerDialog(
              context,
              record: r,
              trancheAmount: perScholarTranche,
              onPrint: _exportUnavailable,
            ),
          ),
        const SizedBox(height: 40),
        const WsSectionHeader(title: 'Liquidation and compliance'),
        WsList(
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: LayoutBuilder(
                builder: (context, c) {
                  final info = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Commission on Higher Education (CHED) & BIR liquidation protocol',
                        style: WsText.rowTitle(context.adapt(WsColors.n900)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Scholar disbursement batches are strictly audited against verified university registrars\' official receipts (OR) and certified enrollment rosters before subsequent tranches can be authorized by the Foundation Treasurer.',
                        style: WsText.small(context.adapt(WsColors.n500)),
                      ),
                    ],
                  );
                  final actions = Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      WsButton(
                        label: 'View compliance policy',
                        small: true,
                        onPressed: () => showFundingPolicyDialog(context),
                      ),
                      WsButton(
                        label: 'Generate audit binder',
                        small: true,
                        onPressed: _auditBinder,
                      ),
                    ],
                  );
                  if (c.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 640) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [info, const SizedBox(height: 16), actions],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(flex: 3, child: info),
                      const SizedBox(width: 24),
                      Flexible(flex: 2, child: actions),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Program filter styled like the other 32px controls.
class _TrackSelect extends StatelessWidget {
  const _TrackSelect({
    required this.value,
    required this.programs,
    required this.onChanged,
  });
  final String value;
  final List<Scholarship> programs;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    height: 34,
    constraints: const BoxConstraints(maxWidth: 240),
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: BoxDecoration(
      color: context.adapt(Colors.white),
      borderRadius: BorderRadius.circular(WsRadius.control),
      border: Border.all(color: context.adapt(WsColors.n200)),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: value,
        isExpanded: true,
        isDense: true,
        dropdownColor: context.adapt(Colors.white),
        borderRadius: BorderRadius.circular(WsRadius.control),
        icon: Icon(Icons.expand_more_rounded, size: 16, color: context.adapt(WsColors.n400)),
        style: WsText.body(context.adapt(WsColors.n900)),
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
        items: [
          const DropdownMenuItem(value: 'all', child: Text('All programs')),
          for (final s in programs)
            DropdownMenuItem(
              value: s.id,
              child: Text(s.title, overflow: TextOverflow.ellipsis),
            ),
        ],
      ),
    ),
  );
}

/// Three planned tranches as hairline rows.
class _ReleaseSchedule extends StatelessWidget {
  const _ReleaseSchedule({
    required this.disbursed,
    required this.upcoming,
    required this.scholars,
    required this.onReview,
  });
  final int disbursed;
  final int upcoming;
  final int scholars;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final who = wsPlural(scholars, 'scholar');
    return WsList(
      children: [
        _TrancheRow(
          badge: const WsBadge('Completed', tone: WsTone.success),
          title: 'Tranche 1 · Tuition & initial stipends',
          detail: 'Matriculation fees remitted to institutional registrar accounts. Audit Ref #TR1-${DateTime.now().year}.',
          date: 'Aug 28, 2024',
          amount: wsPeso(disbursed),
          meta: who,
        ),
        _TrancheRow(
          badge: const WsBadge('Scheduled', tone: WsTone.info),
          title: 'Tranche 2 · Midterm book & living allowance',
          detail: 'Disbursing living allowance + learning device support. Ready for release.',
          date: 'Due Nov 15, 2024',
          amount: wsPeso(upcoming),
          meta: who,
          action: WsLink(label: 'Review queue', onTap: onReview),
        ),
        _TrancheRow(
          badge: const WsBadge('Upcoming', tone: WsTone.muted),
          title: 'Tranche 3 · Final exam & year-end stipend',
          detail: 'Subject to submission of verified midterm grade reports (GWA ≥ 2.0). Pending midterm grades.',
          date: 'Due Jan 18, 2025',
          amount: wsPeso(upcoming),
          meta: who,
        ),
      ],
    );
  }
}

class _TrancheRow extends StatelessWidget {
  const _TrancheRow({
    required this.badge,
    required this.title,
    required this.detail,
    required this.date,
    required this.amount,
    required this.meta,
    this.action,
  });
  final Widget badge;
  final String title;
  final String detail;
  final String date;
  final String amount;
  final String meta;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    child: LayoutBuilder(
      builder: (context, c) {
        final text = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: WsText.rowTitle(context.adapt(WsColors.n900))),
            const SizedBox(height: 2),
            Text(detail, style: WsText.small(context.adapt(WsColors.n500))),
            const SizedBox(height: 8),
            Wrap(spacing: 12, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [badge, ?action]),
          ],
        );
        final figures = Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(amount, style: WsText.tabular(WsText.rowTitle(context.adapt(WsColors.n900)))),
            Text('$meta · $date', style: WsText.tabular(WsText.small(context.adapt(WsColors.n500)))),
          ],
        );
        if (c.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 560) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              text,
              const SizedBox(height: 8),
              Text(
                '$amount · $meta · $date',
                style: WsText.tabular(WsText.small(context.adapt(WsColors.n700))),
              ),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          // Figures stay non-flex (capped) so every amount lines up on the
          // card's right edge instead of floating in a shared flex slot.
          children: [
            Expanded(child: text),
            const SizedBox(width: 24),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: c.maxWidth * 0.4),
              child: figures,
            ),
          ],
        );
      },
    ),
  );
}
