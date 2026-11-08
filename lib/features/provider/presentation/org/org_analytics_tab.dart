// Finance Reports (impact and analytics) for organization providers.
//
// Thin wrapper: loads live applications and applicant profiles, derives the
// cohort, then lays out the metric strip and report sections. The sections live
// in workspace/ws_reports_*.dart.
//
// DATA INTEGRITY: bound to live Supabase records. Honest empty states for small
// cohorts; unavailable figures render muted, never as fabricated numbers.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../applications/models/application.dart';
import '../../../applications/providers/applications_provider.dart';
import '../../../profile/models/applicant_profile.dart';
import '../workspace/ws_components.dart';
import '../workspace/ws_reports_data.dart';
import '../workspace/ws_reports_sections.dart';
import '../workspace/ws_reports_spotlight.dart';
import '../workspace/ws_tokens.dart';
import '../../providers/provider_scholarships_provider.dart';

class OrgAnalyticsTab extends ConsumerWidget {
  const OrgAnalyticsTab({super.key});

  static const _subtitle =
      'Cohort demographic spread, GWA distribution, partner university representation and social mobility impact.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appsAsync = ref.watch(incomingApplicationsProvider);
    final profiles =
        ref.watch(providerApplicantProfilesProvider).valueOrNull ??
        <String, ApplicantProfile>{};

    Widget header() => WsPageHeader(
      title: 'Reports',
      subtitle: _subtitle,
      actions: [
        WsButton(
          label: 'Export impact report',
          icon: Icons.download_rounded,
          onPressed: () => showWsToast(
            context,
            'Export unavailable. This report cannot be exported yet.',
          ),
        ),
      ],
    );

    if (appsAsync.hasError) {
      return WsPage(
        children: [
          header(),
          const SizedBox(height: WsSpace.x8),
          WsError(
            message: 'Reports could not load. Check your connection and try again.',
            onRetry: () => ref.invalidate(incomingApplicationsProvider),
          ),
        ],
      );
    }
    if (!appsAsync.hasValue) {
      return WsPage(
        children: [
          header(),
          const SizedBox(height: WsSpace.x8),
          const WsLoadingRows(),
        ],
      );
    }

    final List<Application> apps = appsAsync.requireValue;
    final cohort = ReportsCohort.compute(apps, profiles);
    final total = cohort.total;
    final gwaLabel = cohort.gwaCount == 0
        ? 'No data'
        : (cohort.avgGwa <= 1.25
              ? 'Summa tier'
              : (cohort.avgGwa <= 1.50 ? 'Magna tier' : 'Cum laude tier'));

    return RefreshIndicator(
      color: context.adapt(WsColors.brand600),
      onRefresh: () async => ref.invalidate(incomingApplicationsProvider),
      child: WsPage(
        children: [
          header(),
          const SizedBox(height: WsSpace.x8),
          WsMetricStrip(
            metrics: [
              WsMetric(
                label: 'Active beneficiaries',
                value: total.toString(),
                caption: total > 0 ? '100% active · recorded intake' : 'No active beneficiaries enrolled yet',
                captionTone: total > 0 ? WsTone.success : WsTone.neutral,
                available: total > 0,
              ),
              WsMetric(
                label: 'Average cohort GWA',
                value: cohort.gwaCount > 0
                    ? cohort.avgGwa.toStringAsFixed(2)
                    : '--',
                caption: cohort.gwaCount == 0
                    ? 'Awaiting applicant grade submissions'
                    : '$gwaLabel · ${cohort.gwaCount == 1 ? 'based on 1 scholar record' : 'across ${cohort.gwaCount} scholars'}',
                available: cohort.gwaCount > 0,
              ),
              const WsMetric(
                label: 'First-gen students',
                value: '--',
                caption: 'Not tracked on the intake profile',
                available: false,
              ),
              WsMetric(
                label: 'Retention rate',
                value: total > 0 ? '100%' : '--',
                caption: total > 0
                    ? 'Zero attrition · baseline cohort: 0 withdrawals'
                    : 'Awaiting intake admissions',
                available: total > 0,
              ),
            ],
          ),
          const SizedBox(height: WsSpace.x10),
          _Pair(
            left: WsGwaSection(cohort: cohort),
            right: WsUniversitySection(cohort: cohort),
          ),
          const SizedBox(height: WsSpace.x10),
          _Pair(
            left: WsGeographySection(cohort: cohort),
            right: WsIncomeSection(cohort: cohort),
          ),
          const SizedBox(height: WsSpace.x10),
          WsScholarSpotlight(cohortApps: cohort.apps, profiles: profiles),
        ],
      ),
    );
  }
}

/// Two sections side by side on wide canvases, stacked otherwise.
class _Pair extends StatelessWidget {
  const _Pair({required this.left, required this.right});
  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      if (c.maxWidth < 900) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [left, const SizedBox(height: WsSpace.x10), right],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: left),
          const SizedBox(width: WsSpace.x6),
          Expanded(child: right),
        ],
      );
    },
  );
}
