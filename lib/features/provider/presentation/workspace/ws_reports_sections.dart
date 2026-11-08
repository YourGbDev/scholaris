// Finance Reports sections: GWA distribution, university breakdown, geographic
// island groups and family income. Plain bordered panels with direct-labelled
// single-hue bars; no legends, gradients or animation.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';

import 'ws_components.dart';
import 'ws_reports_data.dart';
import 'ws_reports_widgets.dart';
import 'ws_tokens.dart';

class WsGwaSection extends StatefulWidget {
  const WsGwaSection({super.key, required this.cohort});
  final ReportsCohort cohort;

  @override
  State<WsGwaSection> createState() => _WsGwaSectionState();
}

class _WsGwaSectionState extends State<WsGwaSection> {
  bool _percentile = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.cohort;
    final n = c.gwaCount;
    String value(int count) =>
        _percentile ? wsPct(count, n) : scholarCount(count);
    double frac(int count) => n > 0 ? count / n : 0;

    final averageLabel = n == 0
        ? 'No cohort data'
        : '${c.avgGwa.toStringAsFixed(2)} (${gwaTierName(c.avgGwa)})';

    return WsReportSection(
      title: 'GWA distribution',
      meta: 'Academic merit',
      child: WsReportPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: WsSelect<bool>(
                label: 'View',
                width: 220,
                value: _percentile,
                options: const [(false, 'Cohort'), (true, 'Percentile')],
                onChanged: (v) => setState(() => _percentile = v),
              ),
            ),
            const SizedBox(height: 20),
            WsBarList(
              rows: [
                WsBarRow(
                  label: 'Summa cum laude',
                  sublabel: 'GWA 1.00 – 1.25',
                  value: value(c.summa),
                  fraction: frac(c.summa),
                ),
                WsBarRow(
                  label: 'Magna cum laude',
                  sublabel: 'GWA 1.26 – 1.50',
                  value: value(c.magna),
                  fraction: frac(c.magna),
                ),
                WsBarRow(
                  label: 'Cum laude',
                  sublabel: 'GWA 1.51 – 1.75',
                  value: value(c.cumLaude),
                  fraction: frac(c.cumLaude),
                ),
              ],
            ),
            WsPanelFooter(
              children: [
                WsKeyValue('Average GWA', averageLabel, available: n > 0),
                WsKeyValue(
                  'Standard deviation',
                  n <= 1 ? 'N/A (single applicant baseline)' : '±0.00 GWA',
                  available: false,
                ),
                WsKeyValue(
                  'In upper honor bands',
                  n > 0
                      ? '${((c.summa + c.magna) / n * 100).round()}% (${c.summa + c.magna}/$n)'
                      : '--',
                  available: n > 0,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class WsUniversitySection extends StatelessWidget {
  const WsUniversitySection({super.key, required this.cohort});
  final ReportsCohort cohort;

  @override
  Widget build(BuildContext context) {
    final total = cohort.total;
    final list = cohort.heiCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return WsReportSection(
      title: 'University breakdown',
      meta: '${list.length} ${list.length == 1 ? 'HEI partner' : 'HEI partners'}',
      child: WsReportPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'No partner university data available yet',
                  textAlign: TextAlign.center,
                  style: WsText.small(context.adapt(WsColors.n400)),
                ),
              )
            else
              WsBarList(
                rows: [
                  for (final e in list)
                    WsBarRow(
                      label: e.key,
                      value: '${wsPct(e.value, total)} · ${scholarCount(e.value)}',
                      fraction: total > 0 ? e.value / total : 0,
                    ),
                ],
              ),
            if (list.isNotEmpty && list.length < 2) ...[
              const SizedBox(height: 16),
              Text(
                'Single partner HEI active. Additional institution footprints appear as new scholars are admitted.',
                style: WsText.small(context.adapt(WsColors.n400)),
              ),
            ],
            WsPanelFooter(
              children: [
                WsKeyValue(
                  'STEM / engineering focus',
                  '${cohort.stemPct}% (${cohort.stemCount}/$total active)',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class WsGeographySection extends StatelessWidget {
  const WsGeographySection({super.key, required this.cohort});
  final ReportsCohort cohort;

  @override
  Widget build(BuildContext context) {
    final total = cohort.total;
    WsBarRow row(String name, int count, String where) => WsBarRow(
      label: name,
      value: '${wsPct(count, total)} · ${scholarCount(count)}',
      fraction: total > 0 ? count / total : 0,
      detail: count > 0
          ? '${scholarCount(count)} across $where'
          : 'No enrolled scholars yet',
    );
    return WsReportSection(
      title: 'Geographic island groups',
      meta: 'Nationwide reach',
      child: WsReportPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            WsBarList(
              rows: [
                row('Luzon', cohort.luzon, 'NCR / Luzon'),
                row('Visayas', cohort.visayas, 'Visayas'),
                row('Mindanao', cohort.mindanao, 'Mindanao'),
              ],
            ),
            if (total <= 1) ...[
              const SizedBox(height: 16),
              Text(
                'Single-scholar intake baseline: geographic distribution updates as regional cohorts enroll.',
                style: WsText.small(context.adapt(WsColors.n400)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class WsIncomeSection extends StatelessWidget {
  const WsIncomeSection({super.key, required this.cohort});
  final ReportsCohort cohort;

  @override
  Widget build(BuildContext context) {
    final total = cohort.total;
    final low = cohort.lowIncome;
    final mid = cohort.midIncome;
    return WsReportSection(
      title: 'Family income',
      meta: 'Targeted equity',
      child: WsReportPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            WsBarList(
              rows: [
                WsBarRow(
                  label: 'Low-income / 4Ps beneficiaries',
                  value: '${wsPct(low, total)} · ${scholarCount(low)}',
                  fraction: total > 0 ? low / total : 0,
                  detail: 'Annual household income below PHP 300,000',
                ),
                WsBarRow(
                  label: 'Lower-middle income',
                  value: '${wsPct(mid, total)} · ${scholarCount(mid)}',
                  fraction: total > 0 ? mid / total : 0,
                  color: context.adapt(WsColors.n300),
                  detail: 'Annual household income PHP 300,000 – 840,000',
                ),
              ],
            ),
            WsPanelFooter(
              children: [
                WsKeyValue(
                  'Stipend reliability',
                  total > 0 ? '100%' : '--',
                  available: total > 0,
                ),
                const WsKeyValue('Social ROI', 'In assessment', available: false),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
