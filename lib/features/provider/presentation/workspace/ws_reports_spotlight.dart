// Finance Reports: scholar spotlight table and dossier dialog.

import 'package:scholaris/features/profile/models/academic_level.dart';
import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';

import '../../../applications/models/application.dart';
import '../../../profile/models/applicant_profile.dart';
import 'ws_components.dart';
import 'ws_reports_data.dart';
import 'ws_reports_widgets.dart';
import 'ws_tokens.dart';

class _Scholar {
  _Scholar(this.app, this.profile);
  final Application app;
  final ApplicantProfile? profile;

  String get name {
    final p = profile;
    if (p != null && p.fullName.trim().isNotEmpty) return p.fullName.trim();
    final id = app.userId;
    return 'Applicant #${id.length >= 8 ? id.substring(0, 8) : id}';
  }

  String get course => (profile?.course.trim().isNotEmpty == true)
      ? profile!.course.trim()
      : 'Course Pending';

  String get year {
    final p = profile;
    if (p == null || p.yearLevel <= 0) return 'Undergraduate';
    return switch (p.yearLevel) {
      kGrade11 || kGrade12 => yearLevelLabel(p.yearLevel),
      1 => 'Freshman',
      2 => 'Sophomore',
      3 => 'Junior',
      _ => 'Senior',
    };
  }

  String get hei => (profile?.school != null && profile!.school!.trim().isNotEmpty)
      ? profile!.school!.trim()
      : 'School Pending';

  double get gwa => (profile != null && profile!.gpa > 0) ? profile!.gpa : 0.0;

  String get gwaLabel => gwa > 0
      ? '${gwa.toStringAsFixed(2)} · ${gwaTierName(gwa)}'
      : 'Pending review';

  WsTone get gwaTone => gwa <= 0
      ? WsTone.muted
      : (gwa <= 1.25 ? WsTone.success : WsTone.info);
}

class WsScholarSpotlight extends StatefulWidget {
  const WsScholarSpotlight({
    super.key,
    required this.cohortApps,
    required this.profiles,
  });
  final List<Application> cohortApps;
  final Map<String, ApplicantProfile> profiles;

  @override
  State<WsScholarSpotlight> createState() => _WsScholarSpotlightState();
}

class _WsScholarSpotlightState extends State<WsScholarSpotlight> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _openDossier(ApplicantProfile p, Application a) {
    showDialog<void>(
      context: context,
      builder: (ctx) => WsDialog(
        title: p.fullName.isNotEmpty ? p.fullName : 'Scholar applicant',
        subtitle: '${p.course} • Year ${p.yearLevel}',
        footer: [
          WsButton(label: 'Close', onPressed: () => Navigator.of(ctx).pop()),
        ],
        child: Column(
          children: [
            WsKeyValue('Institution', p.school ?? 'Unspecified University'),
            WsKeyValue(
              'Cumulative GWA',
              '${p.gpa.toStringAsFixed(2)} (Summa Tier)',
            ),
            WsKeyValue(
              'Geographic region',
              p.region.isNotEmpty ? p.region : 'NCR',
            ),
            WsKeyValue(
              'Family income',
              p.monthlyFamilyIncome != null
                  ? '₱${p.monthlyFamilyIncome!.toStringAsFixed(0)}/mo (4Ps Tier 1)'
                  : 'Not disclosed',
            ),
            WsKeyValue('Intake application status', a.status.name),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.cohortApps.length;
    final all = [
      for (final a in widget.cohortApps)
        _Scholar(a, widget.profiles[a.userId]),
    ];
    // Best GWA first; applicants without a recorded GWA last.
    all.sort((a, b) {
      if (a.gwa <= 0 && b.gwa <= 0) return 0;
      if (a.gwa <= 0) return 1;
      if (b.gwa <= 0) return -1;
      return a.gwa.compareTo(b.gwa);
    });
    final q = _query.trim().toLowerCase();
    final shown = q.isEmpty
        ? all
        : all
              .where(
                (s) =>
                    s.name.toLowerCase().contains(q) ||
                    s.hei.toLowerCase().contains(q) ||
                    s.course.toLowerCase().contains(q),
              )
              .toList();

    return WsReportSection(
      title: 'Scholar spotlight',
      meta: 'Showing ${shown.length} of $total active ${total == 1 ? 'scholar' : 'scholars'} · highest GWA first',
      note:
          'Exemplary scholars leading breakthrough research, social innovations, and university leadership.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (total > 0) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: WsSearchField(
                controller: _search,
                hint: 'Search scholars',
                width: 280,
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (total == 0)
            Container(
              decoration: wsPanel(context: context),
              child: const WsEmpty(
                icon: Icons.school_outlined,
                title: 'No active scholars to spotlight yet',
                message:
                    'Approved scholars will appear here once applications are decided.',
              ),
            )
          else if (shown.isEmpty)
            Container(
              decoration: wsPanel(context: context),
              child: const WsEmpty(
                icon: Icons.search_off_rounded,
                title: 'No scholars match your search',
              ),
            )
          else
            LayoutBuilder(
              builder: (context, c) {
                final wide = c.maxWidth >= 760;
                return WsList(
                  header: wide ? const _SpotlightHeader() : null,
                  children: [
                    for (final s in shown)
                      wide
                          ? _wideRow(s)
                          : _stackedRow(s),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _dossierButton(_Scholar s) => WsIconButton(
    icon: Icons.open_in_new_rounded,
    tooltip: 'Open dossier',
    onPressed: s.profile == null ? null : () => _openDossier(s.profile!, s.app),
  );

  Widget _identity(_Scholar s) => Row(
    children: [
      WsAvatar(name: s.name, size: 32),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.name, style: WsText.rowTitle(context.adapt(WsColors.n900)), maxLines: 2, overflow: TextOverflow.ellipsis),
            Text(
              '${s.course} • ${s.year}',
              style: WsText.small(context.adapt(WsColors.n500)),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    ],
  );

  Widget _wideRow(_Scholar s) => WsRow(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(flex: 4, child: _identity(s)),
        const SizedBox(width: 16),
        Expanded(
          flex: 3,
          child: Text(s.hei, style: WsText.body(context.adapt(WsColors.n700)), maxLines: 2, overflow: TextOverflow.ellipsis),
        ),
        const SizedBox(width: 16),
        Expanded(
          flex: 3,
          child: Align(
            alignment: Alignment.centerLeft,
            child: _GwaChip(label: s.gwaLabel, tone: s.gwaTone),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          flex: 4,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Academic distinction honoree', style: WsText.rowTitle(context.adapt(WsColors.n900))),
              Text(
                'Intake cohort • Capstone pending faculty assignment',
                style: WsText.small(context.adapt(WsColors.n500)),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        _dossierButton(s),
      ],
    ),
  );

  Widget _stackedRow(_Scholar s) => WsRow(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _identity(s)),
            _dossierButton(s),
          ],
        ),
        const SizedBox(height: 8),
        Text(s.hei, style: WsText.body(context.adapt(WsColors.n700))),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: _GwaChip(label: s.gwaLabel, tone: s.gwaTone),
        ),
        const SizedBox(height: 8),
        Text(
          'Academic distinction honoree. Intake cohort • Capstone pending faculty assignment',
          style: WsText.small(context.adapt(WsColors.n500)),
        ),
      ],
    ),
  );
}

class _SpotlightHeader extends StatelessWidget {
  const _SpotlightHeader();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
    child: Row(
      children: [
        Expanded(flex: 4, child: Text('Scholar & program', style: WsText.label(context.adapt(WsColors.n500)))),
        const SizedBox(width: 16),
        Expanded(flex: 3, child: Text('Partner HEI', style: WsText.label(context.adapt(WsColors.n500)))),
        const SizedBox(width: 16),
        Expanded(flex: 3, child: Text('Cumulative GWA', style: WsText.label(context.adapt(WsColors.n500)))),
        const SizedBox(width: 16),
        Expanded(
          flex: 4,
          child: Text('Capstones & community impact', style: WsText.label(context.adapt(WsColors.n500))),
        ),
        const SizedBox(width: 8),
        const SizedBox(width: 28),
      ],
    ),
  );
}

/// Wrapping status chip (the kit badge does not wrap at large text sizes).
class _GwaChip extends StatelessWidget {
  const _GwaChip({required this.label, required this.tone});
  final String label;
  final WsTone tone;

  @override
  Widget build(BuildContext context) {
    final (bg, ink, edge) = switch (tone) {
      WsTone.success => (context.adapt(WsColors.brand50), context.adapt(WsColors.brand700), context.adapt(WsColors.brand200)),
      WsTone.muted => (context.adapt(Colors.white), context.adapt(WsColors.n500), context.adapt(WsColors.n200)),
      _ => (context.adapt(WsColors.n100), context.adapt(WsColors.n700), context.adapt(WsColors.n200)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: edge),
      ),
      child: Text(label, style: WsText.tabular(WsText.label(ink))),
    );
  }
}
