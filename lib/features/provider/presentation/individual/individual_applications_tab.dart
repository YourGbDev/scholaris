// lib/features/provider/presentation/individual/individual_applications_tab.dart
//
// Applications for individual sponsors: students who applied to your programs.
// An individual decides directly (no endorsement step), so the segments are
// All / Waiting for you / Approved / Declined. Every row opens the shared
// three-pane applicant review through openApplicantReview.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/mascot_pose_view.dart';
import '../../../applications/models/application.dart';
import '../../../applications/providers/applications_provider.dart';
import '../../../profile/models/applicant_profile.dart';
import '../../../scholarships/models/scholarship.dart';
import '../../intelligence/applicant_view.dart';
import '../../models/support_ledger.dart';
import '../../providers/provider_scholarships_provider.dart';
import '../../repositories/support_repository.dart';
import '../widgets/masterlist_export_sheet.dart';
import '../workspace/ws_components.dart';
import '../workspace/ws_format.dart';
import '../workspace/ws_review_launcher.dart';
import '../workspace/ws_review_page.dart' show wsStatusBadge;
import '../workspace/ws_tokens.dart';

enum _Segment { all, waiting, approved, declined }

enum _Sort { date, name }

class IndividualApplicationsTab extends ConsumerStatefulWidget {
  const IndividualApplicationsTab({
    super.key,
    this.initialAwaitingReview = false,
    this.initialView,
  });
  final bool initialAwaitingReview;

  /// Status, order and program asked for in the Intelligence tab. A program
  /// fills the search box, which matches program titles.
  final ApplicantView? initialView;

  @override
  ConsumerState<IndividualApplicationsTab> createState() =>
      _IndividualApplicationsTabState();
}

class _IndividualApplicationsTabState
    extends ConsumerState<IndividualApplicationsTab> {
  final _searchController = TextEditingController();
  late _Segment _segment;
  String _query = '';
  _Sort _sort = _Sort.date;
  bool _ascending = false;

  @override
  void initState() {
    super.initState();
    _segment = widget.initialAwaitingReview ? _Segment.waiting : _Segment.all;
    final view = widget.initialView;
    if (view != null) {
      _segment = switch (view.status) {
        ApplicantStatusView.all => _Segment.all,
        ApplicantStatusView.waiting ||
        ApplicantStatusView.decision => _Segment.waiting,
        ApplicantStatusView.approved => _Segment.approved,
        ApplicantStatusView.notSelected => _Segment.declined,
      };
      _sort = view.byName ? _Sort.name : _Sort.date;
      _ascending = view.ascending;
      final program = view.programTitle;
      if (program != null) {
        _searchController.text = program;
        _query = program;
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  static bool _isApproved(Application a) =>
      a.status == ApplicationStatus.approved ||
      a.status == ApplicationStatus.awarded;
  static bool _isWaiting(Application a) =>
      a.status == ApplicationStatus.submitted ||
      a.status == ApplicationStatus.underReview;
  static bool _isDeclined(Application a) =>
      a.status == ApplicationStatus.rejected ||
      a.status == ApplicationStatus.withdrawn;

  static String _name(Application app, ApplicantProfile? p) =>
      p != null && p.fullName.trim().isNotEmpty
      ? p.fullName.trim()
      : 'Applicant #${app.id.substring(0, app.id.length.clamp(0, 5)).toUpperCase()}';

  static DateTime? _date(Application a) => a.appliedAt ?? a.updatedAt;

  void _toggleSort(_Sort s) => setState(() {
    if (_sort == s) {
      _ascending = !_ascending;
    } else {
      _sort = s;
      _ascending = s == _Sort.name;
    }
  });

  void _resetSearch() => setState(() {
    _searchController.clear();
    _query = '';
  });

  @override
  Widget build(BuildContext context) {
    final incomingAppsAsync = ref.watch(incomingApplicationsProvider);
    final scholarshipsAsync = ref.watch(providerScholarshipsProvider);
    final supportAsync = ref.watch(supportLedgerProvider);

    if (incomingAppsAsync.hasError && incomingAppsAsync.valueOrNull == null) {
      return WsPage(
        children: [
          const WsPageHeader(title: 'Applications'),
          const SizedBox(height: 32),
          WsError(
            message:
                'Your applications could not load. Check your connection and try again.',
            onRetry: () => ref.invalidate(incomingApplicationsProvider),
          ),
        ],
      );
    }
    if (incomingAppsAsync.isLoading && incomingAppsAsync.valueOrNull == null) {
      return const WsPage(
        children: [
          WsPageHeader(title: 'Applications'),
          SizedBox(height: 32),
          WsLoadingRows(count: 5),
        ],
      );
    }

    final apps = incomingAppsAsync.valueOrNull ?? <Application>[];
    final profiles =
        ref.watch(providerApplicantProfilesProvider).valueOrNull ??
        <String, ApplicantProfile>{};
    final scholarshipsMap = {
      for (final Scholarship s
          in (scholarshipsAsync.valueOrNull ?? <Scholarship>[]))
        s.id: s,
    };

    final waiting = apps.where(_isWaiting).toList();
    final approvedApps = apps.where(_isApproved).toList();
    final declined = apps.where(_isDeclined).toList();

    final segmentApps = switch (_segment) {
      _Segment.all => apps,
      _Segment.waiting => waiting,
      _Segment.approved => approvedApps,
      _Segment.declined => declined,
    };
    final q = _query.trim().toLowerCase();
    final displayApps = segmentApps.where((app) {
      if (q.isEmpty) return true;
      final prof = profiles[app.userId];
      final sch = scholarshipsMap[app.scholarshipId];
      return (prof?.fullName.toLowerCase().contains(q) ?? false) ||
          (prof?.school?.toLowerCase().contains(q) ?? false) ||
          (prof?.course.toLowerCase().contains(q) ?? false) ||
          (sch?.title.toLowerCase().contains(q) ?? false);
    }).toList();
    displayApps.sort((a, b) {
      int c;
      if (_sort == _Sort.name) {
        c = _name(a, profiles[a.userId]).toLowerCase().compareTo(
          _name(b, profiles[b.userId]).toLowerCase(),
        );
      } else {
        final da = _date(a);
        final db = _date(b);
        if (da == null && db == null) {
          c = 0;
        } else if (da == null) {
          return 1;
        } else if (db == null) {
          return -1;
        } else {
          c = da.compareTo(db);
        }
      }
      return _ascending ? c : -c;
    });

    final subtitle = apps.isEmpty
        ? 'Students who apply to your programs will show up here.'
        : '${wsPlural(apps.length, 'student')} applied · '
              '${waiting.isEmpty ? 'nobody waiting on you' : '${waiting.length} waiting for you'}';

    return WsPage(
      children: [
        WsPageHeader(
          title: 'Applications',
          subtitle: subtitle,
          actions: [
            WsButton(
              label: 'Export masterlist',
              icon: Icons.ios_share_rounded,
              small: true,
              onPressed: () => showMasterlistExportSheet(
                context,
                scholarships: scholarshipsMap.values.toList(),
                applications: apps,
                profiles: profiles,
              ),
            ),
            WsButton(
              label: 'Refresh',
              icon: Icons.refresh_rounded,
              small: true,
              onPressed: () {
                ref.invalidate(incomingApplicationsProvider);
                ref.invalidate(supportLedgerProvider);
              },
            ),
          ],
        ),
        const SizedBox(height: 24),
        _supportStrip(supportAsync, approvedApps),
        const SizedBox(height: 32),
        _scrollIfNarrow(
          WsSegmented<_Segment>(
            value: _segment,
            onChanged: (v) => setState(() => _segment = v),
            segments: [
              WsSegment(_Segment.all, 'All', count: apps.length),
              WsSegment(_Segment.waiting, 'Waiting for you', count: waiting.length),
              WsSegment(_Segment.approved, 'Approved', count: approvedApps.length),
              WsSegment(_Segment.declined, 'Declined', count: declined.length),
            ],
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) => Align(
            alignment: Alignment.centerLeft,
            child: WsSearchField(
              controller: _searchController,
              hint: 'Search students or programs',
              width: box.maxWidth < 420 ? box.maxWidth : 300,
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (displayApps.isEmpty)
          Container(
            decoration: wsPanel(context: context),
            child: _emptyState(apps.isEmpty, q.isNotEmpty),
          )
        else
          _table(displayApps, profiles, scholarshipsMap),
        const SizedBox(height: 12),
        Text(
          'Showing ${wsCount(displayApps.length)} of ${wsCount(apps.length)} applications',
          style: WsText.tabular(WsText.small(context.adapt(WsColors.n400))),
        ),
      ],
    );
  }

  /// Gentle moment: the companion keeps the empty state friendly.
  Widget _emptyState(bool noApplications, bool searching) {
    final String title;
    final String message;
    if (searching) {
      title = 'No students match your search';
      message = 'Try a different name, school or program.';
    } else if (noApplications) {
      title = 'No applications yet';
      message =
          'When students apply to your programs, you will see them here and can decide on each one.';
    } else {
      title = 'Nothing in this view';
      message = switch (_segment) {
        _Segment.waiting =>
          'You are all caught up. No one is waiting on a decision.',
        _Segment.approved => 'Students you approve will appear here.',
        _Segment.declined =>
          'Students who were not selected or withdrew will appear here.',
        _Segment.all => 'There are no applications to show.',
      };
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ExcludeSemantics(
            child: MascotPoseView(pose: MascotPose.searching, height: 104),
          ),
          const SizedBox(height: 12),
          Text(title, style: WsText.rowTitle(context.adapt(WsColors.n900)), textAlign: TextAlign.center),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Text(
              message,
              style: WsText.small(context.adapt(WsColors.n500)),
              textAlign: TextAlign.center,
            ),
          ),
          if (searching) ...[
            const SizedBox(height: 16),
            WsButton(
              label: 'Clear search',
              small: true,
              onPressed: _resetSearch,
            ),
          ],
        ],
      ),
    );
  }

  /// "Your support" summary: recorded commitments (never a payment total).
  Widget _supportStrip(
    AsyncValue<SupportLedger> supportAsync,
    List<Application> approvedApps,
  ) {
    final commitments = [
      for (final app in approvedApps)
        supportAsync.valueOrNull?.commitment(app.id),
    ];
    final committedCents = commitments.fold<int>(
      0,
      (total, record) =>
          total + ((record?['amount_cents'] as num?)?.toInt() ?? 0),
    );
    final missing = commitments.where((r) => r == null).length;
    final loaded =
        supportAsync.hasValue &&
        !supportAsync.isLoading &&
        !supportAsync.hasError;
    final String committedValue;
    if (supportAsync.hasError) {
      committedValue = 'Unavailable';
    } else if (supportAsync.isLoading && !supportAsync.hasValue) {
      committedValue = '…';
    } else {
      committedValue = supportMoney(committedCents);
    }
    final String caption;
    if (supportAsync.hasError) {
      caption = 'Support totals unavailable';
    } else if (!loaded) {
      caption = 'Checking support totals…';
    } else if (missing > 0) {
      caption =
          '$missing approved ${missing == 1 ? 'student has' : 'students have'} no recorded amount yet';
    } else {
      caption = 'Agreed amounts only. Approving does not send money.';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WsMetricStrip(
          metrics: [
            WsMetric(
              label: 'Students you have approved',
              value: '${approvedApps.length}',
              caption: approvedApps.isEmpty
                  ? 'None yet'
                  : 'Thank you for backing them',
            ),
            WsMetric(
              label: 'Support you have recorded',
              value: committedValue,
              available: loaded,
              caption: caption,
              captionTone: missing > 0 && loaded
                  ? WsTone.warning
                  : WsTone.neutral,
            ),
          ],
        ),
        if (supportAsync.hasError) ...[
          const SizedBox(height: 8),
          WsButton(
            label: 'Retry support totals',
            small: true,
            onPressed: () => ref.invalidate(supportLedgerProvider),
          ),
        ],
      ],
    );
  }

  Widget _scrollIfNarrow(Widget child) => LayoutBuilder(
    builder: (context, box) {
      final scaled = MediaQuery.textScalerOf(context).scale(14) > 17;
      if (box.maxWidth >= 560 && !scaled) {
        return Align(alignment: Alignment.centerLeft, child: child);
      }
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: child,
      );
    },
  );

  Widget _table(
    List<Application> apps,
    Map<String, ApplicantProfile> profiles,
    Map<String, Scholarship> scholarshipsMap,
  ) {
    return LayoutBuilder(
      builder: (context, box) {
        final columns =
            box.maxWidth >= 760 &&
            MediaQuery.textScalerOf(context).scale(14) <= 20;
        void open(Application app) =>
            openApplicantReview(context, ref, app, queue: apps);

        final rows = <Widget>[
          for (final app in apps)
            Builder(
              builder: (context) {
                final profile = profiles[app.userId];
                final scholarship = scholarshipsMap[app.scholarshipId];
                final name = _name(app, profile);
                final date = _date(app);
                final detailParts = <String>[
                  for (final s in [profile?.school, profile?.course])
                    if (s != null && s.isNotEmpty) s,
                  if (profile != null && profile.gpa > 0)
                    'GWA ${profile.gpa.toStringAsFixed(2)}',
                ];
                final applicant = Row(
                  children: [
                    WsAvatar(name: name, size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: WsText.rowTitle(context.adapt(WsColors.n900)),
                            maxLines: columns ? 1 : null,
                            overflow: columns ? TextOverflow.ellipsis : null,
                          ),
                          // Same two-line table rhythm as the org list.
                          if (columns) ...[
                            for (final line in [
                              detailParts.isEmpty ? null : detailParts.first,
                              detailParts.length > 1
                                  ? detailParts.skip(1).join(' · ')
                                  : null,
                            ])
                              if (line != null)
                                Text(
                                  line,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: WsText.small(context.adapt(WsColors.n500)),
                                ),
                          ] else if (detailParts.isNotEmpty)
                            Text(
                              detailParts.join(' · '),
                              style: WsText.small(context.adapt(WsColors.n500)),
                            ),
                        ],
                      ),
                    ),
                  ],
                );
                final program = Row(
                  children: [
                    WsDot(color: context.adapt(WsColors.n400)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        scholarship?.title ?? 'Program unavailable',
                        style: WsText.body(context.adapt(WsColors.n700)),
                      ),
                    ),
                  ],
                );
                final submitted = Text(
                  date == null ? 'Date unavailable' : wsShortDate(date),
                  style: WsText.tabular(WsText.body(context.adapt(WsColors.n700))),
                );
                final status = Align(
                  alignment: Alignment.centerLeft,
                  child: _WrappingStatus(wsStatusBadge(app, individual: true)),
                );
                final waitingForYou = _isWaiting(app);
                final review = WsButton(
                  label: waitingForYou ? 'Review' : 'View',
                  small: true,
                  variant: waitingForYou
                      ? WsButtonVariant.primary
                      : WsButtonVariant.secondary,
                  tooltip: 'Open application',
                  onPressed: () => open(app),
                );
                return WsRow(
                  onTap: () => open(app),
                  semanticLabel: 'Review application from $name',
                  child: columns
                      ? Row(
                          children: [
                            Expanded(flex: 4, child: applicant),
                            const SizedBox(width: 16),
                            Expanded(flex: 3, child: program),
                            const SizedBox(width: 16),
                            SizedBox(width: 96, child: submitted),
                            const SizedBox(width: 16),
                            SizedBox(width: 196, child: status),
                            const SizedBox(width: 16),
                            SizedBox(width: 72, child: review),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            applicant,
                            const SizedBox(height: 8),
                            program,
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 12,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [submitted, status],
                            ),
                            const SizedBox(height: 12),
                            review,
                          ],
                        ),
                );
              },
            ),
        ];

        Widget head(String text) => Text(text, style: WsText.label(context.adapt(WsColors.n500)));
        Widget sortHead(String text, _Sort s) => Semantics(
          button: true,
          label: 'Sort by $text',
          child: InkWell(
            onTap: () => _toggleSort(s),
            mouseCursor: SystemMouseCursors.click,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    text,
                    style: WsText.label(
                      _sort == s ? context.adapt(WsColors.n900) : context.adapt(WsColors.n500),
                    ),
                  ),
                ),
                if (_sort == s) ...[
                  const SizedBox(width: 4),
                  Icon(
                    _ascending
                        ? Icons.arrow_upward_rounded
                        : Icons.arrow_downward_rounded,
                    size: 12,
                    color: context.adapt(WsColors.n700),
                  ),
                ],
              ],
            ),
          ),
        );

        const headPad = EdgeInsets.symmetric(horizontal: 20, vertical: 10);
        return WsList(
          header: columns
              ? Padding(
                  padding: headPad,
                  child: Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: sortHead('Student', _Sort.name),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(flex: 3, child: head('Program')),
                      const SizedBox(width: 16),
                      SizedBox(
                        width: 96,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: sortHead('Applied', _Sort.date),
                        ),
                      ),
                      const SizedBox(width: 16),
                      SizedBox(width: 196, child: head('Status')),
                      const SizedBox(width: 16),
                      const SizedBox(width: 72),
                    ],
                  ),
                )
              : Padding(
                  padding: headPad,
                  child: Wrap(
                    spacing: 16,
                    runSpacing: 4,
                    children: [
                      Text('Sort', style: WsText.label(context.adapt(WsColors.n500))),
                      sortHead('Name', _Sort.name),
                      sortHead('Applied', _Sort.date),
                    ],
                  ),
                ),
          children: rows,
        );
      },
    );
  }
}

/// Status pill whose label may wrap so it never overflows at large text sizes.
class _WrappingStatus extends StatelessWidget {
  const _WrappingStatus(this.badge);
  final WsBadge badge;

  @override
  Widget build(BuildContext context) {
    final (bg, border, fg, dot) = switch (badge.tone) {
      WsTone.success => (
        context.adapt(WsColors.brand50),
        context.adapt(WsColors.brand200),
        context.adapt(WsColors.brand700),
        context.adapt(WsColors.brand500),
      ),
      WsTone.warning => (
        context.adapt(Colors.white),
        context.adapt(WsColors.n200),
        context.adapt(WsColors.n700),
        context.adapt(WsColors.amber500),
      ),
      WsTone.info => (
        context.adapt(Colors.white),
        context.adapt(WsColors.n200),
        context.adapt(WsColors.n700),
        context.adapt(WsColors.sky500),
      ),
      WsTone.danger => (
        context.adapt(WsColors.red50),
        context.adapt(WsColors.red200),
        context.adapt(WsColors.red700),
        context.adapt(WsColors.red600),
      ),
      WsTone.muted => (
        context.adapt(Colors.white),
        context.adapt(WsColors.n200),
        context.adapt(WsColors.n400),
        context.adapt(WsColors.n300),
      ),
      WsTone.neutral => (
        context.adapt(Colors.white),
        context.adapt(WsColors.n200),
        context.adapt(WsColors.n700),
        context.adapt(WsColors.n400),
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(WsRadius.control),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (badge.dot) ...[WsDot(color: dot), const SizedBox(width: 6)],
          Flexible(
            child: Text(
              badge.label,
              style: WsText.label(fg).copyWith(height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
