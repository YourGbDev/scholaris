import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../applications/models/application.dart';
import '../../../applications/providers/applications_provider.dart';
import '../../../scholarships/models/scholarship.dart';
import '../../providers/provider_scholarships_provider.dart';
import '../workspace/ws_components.dart';
import '../workspace/ws_format.dart';
import '../workspace/ws_reports_widgets.dart';
import '../workspace/ws_tokens.dart';
import '../workspace/ws_trend_chart.dart';

/// Submission cohorts, rather than a historical funnel inferred from current status.
List<Application> reviewCohort(
  List<Application> apps, {
  required DateTime now,
  int? days,
  String? scholarshipId,
}) => apps.where((a) {
  if (a.status == ApplicationStatus.draft) return false;
  if (scholarshipId != null && a.scholarshipId != scholarshipId) return false;
  if (days == null) return true;
  final date = a.appliedAt;
  return date != null &&
      !date.isBefore(now.subtract(Duration(days: days))) &&
      !date.isAfter(now);
}).toList();

double? averageDecisionDays(List<Application> apps) {
  final durations = apps
      .where(
        (a) =>
            [
              ApplicationStatus.approved,
              ApplicationStatus.rejected,
              ApplicationStatus.awarded,
            ].contains(a.status) &&
            a.appliedAt != null &&
            a.decidedAt != null &&
            !a.decidedAt!.isBefore(a.appliedAt!),
      )
      .map((a) => a.decidedAt!.difference(a.appliedAt!).inMinutes / 1440)
      .toList();
  return durations.isEmpty
      ? null
      : durations.reduce((a, b) => a + b) / durations.length;
}

class OrgReviewAnalyticsTab extends ConsumerWidget {
  const OrgReviewAnalyticsTab({super.key});

  static const _title = 'Reports';
  static const _subtitle =
      'Monitor application status, compare programs, and track review progress.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final apps = ref.watch(incomingApplicationsProvider);
    final programs = ref.watch(providerScholarshipsProvider);
    if (apps.isLoading || programs.isLoading) {
      return const WsPage(
        children: [
          WsPageHeader(title: _title, subtitle: _subtitle),
          SizedBox(height: WsSpace.x8),
          WsLoadingRows(),
        ],
      );
    }
    if (apps.hasError || programs.hasError) {
      return WsPage(
        children: [
          const WsPageHeader(title: _title, subtitle: _subtitle),
          const SizedBox(height: WsSpace.x8),
          WsError(
            message: 'Reports could not load. Check your connection.',
            onRetry: () {
              ref.invalidate(incomingApplicationsProvider);
              ref.invalidate(providerScholarshipsProvider);
            },
          ),
        ],
      );
    }
    return ReviewAnalyticsPanel(
      applications: apps.valueOrNull ?? [],
      scholarships: programs.valueOrNull ?? [],
    );
  }
}

class ReviewAnalyticsPanel extends StatefulWidget {
  const ReviewAnalyticsPanel({
    super.key,
    required this.applications,
    required this.scholarships,
  });
  final List<Application> applications;
  final List<Scholarship> scholarships;
  @override
  State<ReviewAnalyticsPanel> createState() => _ReviewAnalyticsPanelState();
}

class _ReviewAnalyticsPanelState extends State<ReviewAnalyticsPanel> {
  int _days = 0;
  String? _program;
  static const labels = {
    ApplicationStatus.submitted: 'Submitted',
    ApplicationStatus.underReview: 'Under review',
    ApplicationStatus.approved: 'Approved',
    ApplicationStatus.awarded: 'Awarded',
    ApplicationStatus.rejected: 'Not selected',
    ApplicationStatus.withdrawn: 'Withdrawn',
  };

  Future<void> _copyCsv({
    required String? selected,
    required List<Application> cohort,
    required Map<ApplicationStatus, int> counts,
    required double? decisionDays,
  }) async {
    final rows = [
      'Metric,Count',
      'Program id,${selected ?? 'All programs'}',
      'Submission window,${_days == 0 ? 'All time' : 'Last $_days days'}',
      'Applications,${cohort.length}',
      ...labels.entries.map((e) => '${e.value},${counts[e.key]}'),
      'Average decision days,${decisionDays?.toStringAsFixed(1) ?? 'Not available'}',
    ];
    await Clipboard.setData(ClipboardData(text: rows.join('\r\n')));
    if (mounted) {
      showWsToast(
        context,
        'Summary copied as CSV. Paste it into your spreadsheet.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.scholarships.any((s) => s.id == _program)
        ? _program
        : null;
    final cohort = reviewCohort(
      widget.applications,
      now: DateTime.now(),
      days: _days == 0 ? null : _days,
      scholarshipId: selected,
    );
    final counts = {
      for (final status in labels.keys)
        status: cohort.where((a) => a.status == status).length,
    };
    final decisionDays = averageDecisionDays(cohort);
    final programs = widget.scholarships
        .where((s) => selected == null || s.id == selected)
        .toList();
    final awaiting =
        counts[ApplicationStatus.submitted]! +
        counts[ApplicationStatus.underReview]!;
    final decided =
        counts[ApplicationStatus.approved]! +
        counts[ApplicationStatus.awarded]!;
    // The trend follows both filters: Program picks the applications, and
    // the Submitted window picks how many complete weeks to plot.
    final trendWeeks = _days == 30 ? 4 : 12;
    final trend = wsWeeklySeries(
      [
        for (final a in reviewCohort(
          widget.applications,
          now: DateTime.now(),
          scholarshipId: selected,
        ))
          ?a.appliedAt,
      ],
      weeks: trendWeeks,
    );

    return WsPage(
      children: [
        WsPageHeader(
          title: 'Reports',
          subtitle: 'Monitor application status, compare programs, and track review progress.',
          actions: [
            WsButton(
              label: 'Copy report (CSV)',
              icon: Icons.copy_outlined,
              onPressed: () => _copyCsv(
                selected: selected,
                cohort: cohort,
                counts: counts,
                decisionDays: decisionDays,
              ),
            ),
          ],
        ),
        const SizedBox(height: WsSpace.x6),
        LayoutBuilder(
          builder: (context, c) => Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              WsSelect<int>(
                label: 'Submitted',
                width: c.maxWidth < 520 ? c.maxWidth : 220,
                value: _days,
                options: const [
                  (0, 'All time'),
                  (30, 'Last 30 days'),
                  (90, 'Last 90 days'),
                ],
                onChanged: (v) => setState(() => _days = v),
              ),
              WsSelect<String>(
                label: 'Program',
                width: c.maxWidth < 520 ? c.maxWidth : 320,
                value: selected ?? '',
                options: [
                  ('', 'All programs'),
                  for (final s in widget.scholarships) (s.id, s.title),
                ],
                onChanged: (v) =>
                    setState(() => _program = v.isEmpty ? null : v),
              ),
            ],
          ),
        ),
        const SizedBox(height: WsSpace.x6),
        WsMetricStrip(
          metrics: [
            WsMetric(label: 'Applications', value: '${cohort.length}'),
            WsMetric(label: 'Awaiting review', value: '$awaiting'),
            WsMetric(label: 'Approved / awarded', value: '$decided'),
            WsMetric(
              label: 'Average decision time',
              value: decisionDays == null
                  ? '—'
                  : '${decisionDays.toStringAsFixed(1)} days',
              caption: decisionDays == null
                  ? 'Needs a submitted application with a recorded decision'
                  : null,
              available: decisionDays != null,
            ),
          ],
        ),
        const SizedBox(height: WsSpace.x10),
        WsReportSection(
          title: 'Trends',
          meta: 'Weekly · last $trendWeeks complete weeks',
          child: WsTrendCard(
            title: 'Applications submitted',
            series: trend,
            unit: 'application',
            unitPlural: 'applications',
          ),
        ),
        const SizedBox(height: WsSpace.x10),
        WsReportSection(
          title: 'Where applications stand',
          meta: wsPlural(cohort.length, 'application'),
          child: WsReportPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  cohort.isEmpty
                      ? 'No submitted applications in this selection.'
                      : 'Current status of ${cohort.length} ${cohort.length == 1 ? 'application' : 'applications'} in this submission cohort.',
                  style: WsText.small(context.adapt(WsColors.n500)),
                ),
                const SizedBox(height: 20),
                WsBarList(
                  rows: [
                    for (final e in labels.entries)
                      WsBarRow(
                        label: e.value,
                        value: '${counts[e.key]}',
                        fraction: cohort.isEmpty
                            ? 0
                            : counts[e.key]! / cohort.length,
                        color:
                            e.key == ApplicationStatus.rejected ||
                                e.key == ApplicationStatus.withdrawn
                            ? context.adapt(WsColors.n300)
                            : context.adapt(WsColors.brand500),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: WsSpace.x10),
        WsReportSection(
          title: 'Program comparison',
          child: programs.isEmpty
              ? Container(
                  decoration: wsPanel(context: context),
                  child: const WsEmpty(
                    icon: Icons.school_outlined,
                    title: 'No programs yet',
                    message: 'Create a scholarship program to start comparing intake.',
                  ),
                )
              : LayoutBuilder(
                  builder: (context, c) {
                    final wide = c.maxWidth >= 760;
                    return WsList(
                      header: wide ? const _ProgramHeader() : null,
                      children: [
                        for (final s in programs)
                          _ProgramRow(
                            program: s,
                            wide: wide,
                            applications: cohort
                                .where((a) => a.scholarshipId == s.id)
                                .toList(),
                          ),
                      ],
                    );
                  },
                ),
        ),
        const SizedBox(height: WsSpace.x6),
        Text(
          'Drafts are excluded. Date filters use submission time; undated applications appear only in All time. Decision time uses recorded submission and decision timestamps. Scholarship values describe offered support, not money disbursed.',
          style: WsText.small(context.adapt(WsColors.n400)),
        ),
      ],
    );
  }
}

class _ProgramHeader extends StatelessWidget {
  const _ProgramHeader();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
    child: Row(
      children: [
        // Right padding keeps long headers from running into the next column.
        for (final (flex, label) in const [
          (5, 'Program'),
          (2, 'Applications'),
          (2, 'Approved / awarded'),
          (2, 'Total slots'),
          (3, 'Offered support'),
        ])
          Expanded(
            flex: flex,
            child: Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Text(label, style: WsText.label(context.adapt(WsColors.n500))),
            ),
          ),
      ],
    ),
  );
}

class _ProgramRow extends StatelessWidget {
  const _ProgramRow({
    required this.program,
    required this.applications,
    required this.wide,
  });
  final Scholarship program;
  final List<Application> applications;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final s = program;
    final approved = applications
        .where(
          (a) =>
              a.status == ApplicationStatus.approved ||
              a.status == ApplicationStatus.awarded,
        )
        .length;
    final slots = s.slots?.toString() ?? 'Unspecified';
    final support = '${s.formattedAmount} · ${s.frequency}';
    final figure = WsText.tabular(WsText.body(context.adapt(WsColors.n900)));

    if (wide) {
      return WsRow(
        child: Row(
          children: [
            Expanded(
              flex: 5,
              child: Text(
                s.title,
                style: WsText.rowTitle(context.adapt(WsColors.n900)),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Expanded(
              flex: 2,
              child: Text('${applications.length}', style: figure),
            ),
            Expanded(flex: 2, child: Text('$approved', style: figure)),
            Expanded(
              flex: 2,
              child: Text(
                slots,
                style: s.slots == null
                    ? WsText.tabular(WsText.body(context.adapt(WsColors.n400)))
                    : figure,
              ),
            ),
            Expanded(flex: 3, child: Text(support, style: WsText.body(context.adapt(WsColors.n700)))),
          ],
        ),
      );
    }
    return WsRow(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.title, style: WsText.rowTitle(context.adapt(WsColors.n900))),
          const SizedBox(height: 8),
          WsKeyValue('Applications', '${applications.length}'),
          WsKeyValue('Approved / awarded', '$approved'),
          WsKeyValue('Total slots', slots, available: s.slots != null),
          WsKeyValue('Offered support', support),
        ],
      ),
    );
  }
}
