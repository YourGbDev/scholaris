// lib/features/provider/presentation/org/org_incoming_applications_tab.dart
//
// Organization Applications list: queue filter, search, compact extra filters
// and a sortable table of applicants. Every row opens the shared three-pane
// applicant review through openApplicantReview.
import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../applications/models/application.dart';
import '../../../applications/providers/applications_provider.dart';
import '../../../auth/controllers/auth_controller.dart';
import '../../../profile/models/applicant_profile.dart';
import '../../../scholarships/models/scholarship.dart';
import '../../intelligence/applicant_view.dart';
import '../../providers/organization_team_provider.dart';
import '../../providers/provider_scholarships_provider.dart';
import '../../providers/provider_sub_role_provider.dart';
import '../widgets/masterlist_export_sheet.dart';
import '../workspace/ws_components.dart';
import '../workspace/ws_format.dart';
import '../workspace/ws_review_launcher.dart';
import '../workspace/ws_review_page.dart' show wsStatusBadge;
import '../workspace/ws_tokens.dart';

enum _Sort { date, name }

class OrgIncomingApplicationsTab extends ConsumerStatefulWidget {
  const OrgIncomingApplicationsTab({
    super.key,
    this.isDecisioningMode = false,
    this.initialScholarshipId,
    this.initialView,
  });
  final bool isDecisioningMode;
  final String? initialScholarshipId;

  /// Status, order and program asked for in the Intelligence tab.
  final ApplicantView? initialView;
  @override
  ConsumerState<OrgIncomingApplicationsTab> createState() =>
      _OrgIncomingApplicationsTabState();
}

class _OrgIncomingApplicationsTabState
    extends ConsumerState<OrgIncomingApplicationsTab> {
  final _searchController = TextEditingController();

  // 0: All, 1: Awaiting endorsement, 2: Awaiting decision, 3: Approved,
  // 4: Not selected
  int _selectedSegment = 0;
  String _searchQuery = '';
  String? _selectedScholarshipId;
  String? _selectedHei;
  String _selectedGwaRange = 'All';
  bool _assignedToMe = false;
  _Sort _sort = _Sort.date;
  bool _ascending = false;

  @override
  void initState() {
    super.initState();
    _selectedScholarshipId = widget.initialScholarshipId;
    if (widget.isDecisioningMode) _selectedSegment = 2;
    final view = widget.initialView;
    if (view != null) {
      _selectedSegment = switch (view.status) {
        ApplicantStatusView.all => 0,
        ApplicantStatusView.waiting => 1,
        ApplicantStatusView.decision => 2,
        ApplicantStatusView.approved => 3,
        ApplicantStatusView.notSelected => 4,
      };
      _sort = view.byName ? _Sort.name : _Sort.date;
      _ascending = view.ascending;
      _selectedScholarshipId = view.scholarshipId ?? _selectedScholarshipId;
    }
  }

  @override
  void didUpdateWidget(OrgIncomingApplicationsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialScholarshipId != widget.initialScholarshipId) {
      _selectedScholarshipId = widget.initialScholarshipId;
    }
    if (widget.isDecisioningMode != oldWidget.isDecisioningMode &&
        widget.isDecisioningMode) {
      _selectedSegment = 2;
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
  static bool _isNotSelected(Application a) =>
      a.status == ApplicationStatus.rejected ||
      a.status == ApplicationStatus.withdrawn;

  static String _name(Application app, ApplicantProfile? p) =>
      p != null && p.fullName.trim().isNotEmpty
      ? p.fullName.trim()
      : 'Applicant #${app.userId}';

  static DateTime? _date(Application a) => a.appliedAt ?? a.updatedAt;

  void _resetFilters() => setState(() {
    _searchController.clear();
    _searchQuery = '';
    _selectedScholarshipId = null;
    _selectedHei = null;
    _selectedGwaRange = 'All';
    _assignedToMe = false;
  });

  void _toggleSort(_Sort s) => setState(() {
    if (_sort == s) {
      _ascending = !_ascending;
    } else {
      _sort = s;
      _ascending = s == _Sort.name;
    }
  });

  @override
  Widget build(BuildContext context) {
    final incomingAppsAsync = ref.watch(incomingApplicationsProvider);
    // The org's own programs, including closed/inactive ones, so applicants of
    // closed programs still resolve (and reach the masterlist export).
    final scholarshipsAsync = ref.watch(providerScholarshipsProvider);
    final identity = ref.watch(providerSubRoleProvider);
    final canExport = identity.isOrgAdmin || identity.isIndividualBenefactor;

    if (incomingAppsAsync.hasError && incomingAppsAsync.valueOrNull == null) {
      return WsPage(
        children: [
          const WsPageHeader(
            title: 'Applications',
            subtitle: 'Review, endorse and decide on student applications.',
          ),
          const SizedBox(height: 32),
          WsError(
            message:
                'Incoming applications could not load. ${incomingAppsAsync.error}',
            onRetry: () => ref.invalidate(incomingApplicationsProvider),
          ),
        ],
      );
    }
    final isLoading =
        incomingAppsAsync.isLoading && incomingAppsAsync.valueOrNull == null;
    if (isLoading) {
      return const WsPage(
        children: [
          WsPageHeader(
            title: 'Applications',
            subtitle: 'Review, endorse and decide on student applications.',
          ),
          SizedBox(height: 32),
          WsLoadingRows(count: 6),
        ],
      );
    }

    final apps = incomingAppsAsync.valueOrNull ?? <Application>[];
    final profiles =
        ref.watch(providerApplicantProfilesProvider).valueOrNull ??
        <String, ApplicantProfile>{};
    final scholarships = scholarshipsAsync.valueOrNull ?? <Scholarship>[];
    final scholarshipsMap = {for (final s in scholarships) s.id: s};

    final awaitingEndorsement = apps.where(wsAwaitingEndorsement).toList();
    final awaitingDecision = apps.where(wsAwaitingDecision).toList();
    final approvedApps = apps.where(_isApproved).toList();
    final notSelectedApps = apps.where(_isNotSelected).toList();

    // Listing values are estimates, not immutable commitments or payments.
    final missingAwardValues = approvedApps
        .where((a) => !scholarshipsMap.containsKey(a.scholarshipId))
        .length;
    final allocatedCapital = approvedApps.fold<int>(
      0,
      (sum, a) => sum + (scholarshipsMap[a.scholarshipId]?.awardAmount ?? 0),
    );

    final segmentApps = switch (_selectedSegment) {
      1 => awaitingEndorsement,
      2 => awaitingDecision,
      3 => approvedApps,
      4 => notSelectedApps,
      _ => apps,
    };

    final currentUserId = ref.watch(currentUserIdProvider);
    final assignedScholarshipIds = <String>{};
    if (_assignedToMe && currentUserId != null) {
      for (final s in scholarships) {
        final assignments =
            ref
                .watch(scholarshipReviewerAssignmentsProvider(s.id))
                .valueOrNull ??
            [];
        if (assignments.any((a) => a.reviewerId == currentUserId)) {
          assignedScholarshipIds.add(s.id);
        }
      }
    }

    final displayApps = segmentApps.where((app) {
      final prof = profiles[app.userId];
      final sch = scholarshipsMap[app.scholarshipId];
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final hit =
            (prof?.fullName.toLowerCase().contains(q) ?? false) ||
            (prof?.school?.toLowerCase().contains(q) ?? false) ||
            (prof?.course.toLowerCase().contains(q) ?? false) ||
            (sch?.title.toLowerCase().contains(q) ?? false);
        if (!hit) return false;
      }
      if (_selectedScholarshipId != null &&
          app.scholarshipId != _selectedScholarshipId) {
        return false;
      }
      if (_selectedHei != null && _selectedHei != 'All') {
        if (prof?.school != _selectedHei) return false;
      }
      if (_selectedGwaRange != 'All') {
        final gwa = prof?.gpa;
        if (gwa == null || gwa <= 0) return false;
        if (_selectedGwaRange == '1.00 - 1.50' && (gwa < 1.00 || gwa > 1.50)) {
          return false;
        }
        if (_selectedGwaRange == '1.51 - 2.00' && (gwa <= 1.50 || gwa > 2.00)) {
          return false;
        }
        if (_selectedGwaRange == '2.01 - 3.00' && (gwa <= 2.00 || gwa > 3.00)) {
          return false;
        }
      }
      if (_assignedToMe && currentUserId != null) {
        if (!assignedScholarshipIds.contains(app.scholarshipId)) return false;
      }
      return true;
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

    final schools = profiles.values
        .map((p) => p.school)
        .whereType<String>()
        .where((s) => s.trim().isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final activeFilters =
        (_selectedScholarshipId != null ? 1 : 0) +
        (_selectedHei != null && _selectedHei != 'All' ? 1 : 0) +
        (_selectedGwaRange != 'All' ? 1 : 0) +
        (_assignedToMe ? 1 : 0);

    final programTitle = _selectedScholarshipId == null
        ? null
        : scholarshipsMap[_selectedScholarshipId]?.title ?? 'Selected program';
    final subtitle =
        '${wsPlural(apps.length, 'application')} received · '
        '${awaitingDecision.length} awaiting decision';

    final awardNote = approvedApps.isEmpty
        ? ''
        : ' · ${approvedApps.length} approved or awarded · '
              '${wsPeso(allocatedCapital)} known award estimate · '
              '${missingAwardValues > 0 ? '${wsPlural(missingAwardValues, 'award value')} unavailable' : 'Not a payment total'}';

    return WsPage(
      children: [
        WsPageHeader(
          title: programTitle ?? 'Applications',
          subtitle: programTitle == null
              ? subtitle
              : 'Applications for this program · $subtitle',
          actions: [
            if (programTitle != null)
              WsButton(
                label: 'All programs',
                icon: Icons.close_rounded,
                small: true,
                onPressed: () => setState(() => _selectedScholarshipId = null),
              ),
            if (canExport)
              WsButton(
                label: 'Export masterlist',
                icon: Icons.ios_share_rounded,
                small: true,
                onPressed: () => showMasterlistExportSheet(
                  context,
                  scholarships: scholarships,
                  applications: apps,
                  profiles: profiles,
                ),
              ),
            WsButton(
              label: 'Refresh',
              icon: Icons.refresh_rounded,
              small: true,
              onPressed: () => ref.invalidate(incomingApplicationsProvider),
            ),
          ],
        ),
        const SizedBox(height: 24),
        _scrollIfNarrow(
          WsSegmented<int>(
            value: _selectedSegment,
            onChanged: (v) => setState(() => _selectedSegment = v),
            segments: [
              WsSegment(0, 'All', count: apps.length),
              WsSegment(
                1,
                'Awaiting endorsement',
                count: awaitingEndorsement.length,
              ),
              WsSegment(2, 'Awaiting decision', count: awaitingDecision.length),
              WsSegment(3, 'Approved', count: approvedApps.length),
              WsSegment(4, 'Not selected', count: notSelectedApps.length),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _toolbar(
          scholarships: scholarships,
          schools: schools,
          activeFilters: activeFilters,
        ),
        const SizedBox(height: 16),
        if (displayApps.isEmpty)
          Container(
            decoration: wsPanel(context: context),
            child: WsEmpty(
              title: 'No applications in this view',
              message:
                  'No applications match the selected filters. Try adjusting or resetting them.',
              action: activeFilters > 0 || _searchQuery.isNotEmpty
                  ? WsButton(
                      label: 'Reset filters',
                      small: true,
                      onPressed: _resetFilters,
                    )
                  : null,
            ),
          )
        else
          _table(displayApps, profiles, scholarshipsMap),
        const SizedBox(height: 12),
        Text(
          'Showing ${wsCount(displayApps.length)} of ${wsCount(apps.length)} applications$awardNote',
          style: WsText.tabular(WsText.small(context.adapt(WsColors.n400))),
        ),
      ],
    );
  }

  /// Keeps the segmented filter on one scrollable line when the viewport is
  /// narrow or text is enlarged, instead of overflowing its fixed-height tabs.
  Widget _scrollIfNarrow(Widget child) => LayoutBuilder(
    builder: (context, box) {
      final scaled = MediaQuery.textScalerOf(context).scale(14) > 17;
      if (box.maxWidth >= 640 && !scaled) {
        return Align(alignment: Alignment.centerLeft, child: child);
      }
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: child,
      );
    },
  );

  // ---------------------------------------------------------------------------
  // Toolbar
  // ---------------------------------------------------------------------------
  Widget _toolbar({
    required List<Scholarship> scholarships,
    required List<String> schools,
    required int activeFilters,
  }) {
    return LayoutBuilder(
      builder: (context, box) {
        final search = WsSearchField(
          controller: _searchController,
          hint: 'Search applicants or programs',
          width: box.maxWidth < 420 ? box.maxWidth : 300,
          onChanged: (v) => setState(() => _searchQuery = v.trim()),
        );
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            search,
            _FilterMenu(
              label: 'Program',
              valueText: _selectedScholarshipId == null
                  ? 'All'
                  : scholarships
                            .where((s) => s.id == _selectedScholarshipId)
                            .map((s) => s.title)
                            .firstOrNull ??
                        'Selected',
              entries: [
                const ('', 'All programs'),
                for (final s in scholarships) (s.id, s.title),
              ],
              onSelected: (v) =>
                  setState(() => _selectedScholarshipId = v.isEmpty ? null : v),
            ),
            _FilterMenu(
              label: 'School',
              valueText: _selectedHei ?? 'All',
              entries: [
                const ('All', 'All schools'),
                for (final s in schools) (s, s),
              ],
              onSelected: (v) => setState(() => _selectedHei = v),
            ),
            _FilterMenu(
              label: 'GWA',
              valueText: _selectedGwaRange,
              entries: [
                for (final r in [
                  'All',
                  '1.00 - 1.50',
                  '1.51 - 2.00',
                  '2.01 - 3.00',
                ])
                  (r, r),
              ],
              onSelected: (v) => setState(() => _selectedGwaRange = v),
            ),
            WsButton(
              label: 'Assigned to me',
              icon: _assignedToMe ? Icons.check_rounded : null,
              small: true,
              variant: _assignedToMe
                  ? WsButtonVariant.primary
                  : WsButtonVariant.secondary,
              onPressed: () => setState(() => _assignedToMe = !_assignedToMe),
            ),
            if (activeFilters > 0 || _searchQuery.isNotEmpty)
              WsButton(
                label: 'Reset filters',
                variant: WsButtonVariant.ghost,
                small: true,
                onPressed: _resetFilters,
              ),
          ],
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Table
  // ---------------------------------------------------------------------------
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
                          // Table rows keep a steady two-line rhythm: school,
                          // then course · GWA. Stacked (phone) rows wrap freely.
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
                  child: _WrappingStatus(wsStatusBadge(app)),
                );
                final review = WsButton(
                  label: 'Review',
                  small: true,
                  tooltip: 'Review application',
                  onPressed: () => open(app),
                );
                return WsRow(
                  onTap: () => open(app),
                  semanticLabel: 'Review application from $name',
                  child: columns
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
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
            borderRadius: BorderRadius.circular(6),
            hoverColor: context.adapt(WsColors.n50),
            focusColor: context.adapt(WsColors.n100),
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
                          child: sortHead('Applicant', _Sort.name),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(flex: 3, child: head('Program')),
                      const SizedBox(width: 16),
                      SizedBox(
                        width: 96,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: sortHead('Submitted', _Sort.date),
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
                      sortHead('Submitted', _Sort.date),
                    ],
                  ),
                ),
          children: rows,
        );
      },
    );
  }
}

/// Compact dropdown filter: "Label: value" with a chevron.
class _FilterMenu extends StatelessWidget {
  const _FilterMenu({
    required this.label,
    required this.valueText,
    required this.entries,
    required this.onSelected,
  });

  final String label;
  final String valueText;
  final List<(String, String)> entries;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: 'Filter by $label',
    color: context.adapt(Colors.white),
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(WsRadius.control),
      side: BorderSide(color: context.adapt(WsColors.n200)),
    ),
    onSelected: onSelected,
    itemBuilder: (_) => [
      for (final (value, text) in entries)
        PopupMenuItem<String>(
          value: value,
          height: 36,
          child: Text(text, style: WsText.body(context.adapt(WsColors.n900))),
        ),
    ],
    child: Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: context.adapt(Colors.white),
        borderRadius: BorderRadius.circular(WsRadius.control),
        border: Border.all(color: context.adapt(WsColors.n200)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$label: ', style: WsText.label(context.adapt(WsColors.n500))),
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 140),
              child: Text(
                valueText,
                style: WsText.label(context.adapt(WsColors.n900)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          const SizedBox(width: 4),
          Icon(
            Icons.expand_more_rounded,
            size: 16,
            color: context.adapt(WsColors.n400),
          ),
        ],
      ),
    ),
  );
}

/// Status pill for stacked rows: same wording and tone as [wsStatusBadge], but
/// the label may wrap so it never overflows at enlarged text sizes.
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
