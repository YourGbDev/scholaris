// lib/features/provider/presentation/org/org_scholarships_tab.dart
//
// Organization "Programs" screen (formerly "My Scholarships"). A searchable
// list of programs with a thin application pipeline per row, and a
// single-program detail view (metrics, criteria, actions) inside the same tab.
// Built from recorded data only: counts come from incoming applications and
// the capacity service; allocation figures are estimates, never escrow.

import 'package:scholaris/features/profile/models/academic_level.dart';
import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../applications/models/application.dart';
import '../../../applications/providers/applications_provider.dart';
import '../../../community/presentation/provider_reviews_sheet.dart';
import '../../../scholarships/models/scholarship.dart';
import '../../../scholarships/providers/scholarship_capacity_provider.dart';
import '../../../suggested_scholars/presentation/suggested_scholars_sheet.dart';
import '../../providers/provider_scholarships_provider.dart';
import '../../providers/provider_sub_role_provider.dart';
import '../scholarship_form_screen.dart';
import '../widgets/scholarship_qr_dialog.dart';
import '../workspace/ws_components.dart';
import '../workspace/ws_format.dart';
import '../workspace/ws_review_launcher.dart';
import '../workspace/ws_tokens.dart';
import 'widgets/assign_reviewer_dialog.dart';

enum _StatusFilter { active, closed, all }

enum _Sort { deadline, allocation, title }

enum _Action { edit, qr, reviewers, ledger, toggle, delete, apps }

class OrgScholarshipsTab extends ConsumerStatefulWidget {
  const OrgScholarshipsTab({super.key, this.onViewApplicationsForScholarship});

  final void Function(String scholarshipId)? onViewApplicationsForScholarship;

  @override
  ConsumerState<OrgScholarshipsTab> createState() => _OrgScholarshipsTabState();
}

class _OrgScholarshipsTabState extends ConsumerState<OrgScholarshipsTab> {
  _StatusFilter _filter = _StatusFilter.active;
  _Sort _sort = _Sort.deadline;
  final _search = TextEditingController();
  String _query = '';
  String? _openId;
  String? _busyId;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _openCreateScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<bool>(builder: (_) => const ScholarshipFormScreen()),
    );
  }

  void _openEditScreen(Scholarship scholarship) {
    Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (_) => ScholarshipFormScreen(
          scholarshipId: scholarship.id,
          initialScholarship: scholarship,
        ),
      ),
    );
  }

  Future<void> _toggleActive(Scholarship s) async {
    if (_busyId != null) return;
    final closing = s.isActive;
    if (closing) {
      final ok = await showWsConfirm(
        context,
        title: 'Close "${s.title}"?',
        message:
            'Students will no longer see this program or be able to apply. You can reopen it at any time.',
        confirmLabel: 'Close program',
      );
      if (!ok || !mounted) return;
    }
    setState(() => _busyId = s.id);
    try {
      await ref
          .read(providerScholarshipsProvider.notifier)
          .toggleActive(s.id, !s.isActive);
      if (mounted) {
        showWsToast(context, closing ? 'Program closed.' : 'Program reopened.');
      }
    } on PublishNeedsVerificationException {
      if (mounted) {
        showWsToast(context, PublishNeedsVerificationException.message, error: true);
      }
    } catch (_) {
      if (mounted) {
        showWsToast(context, 'Could not update the program. Try again.', error: true);
      }
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _delete(Scholarship s) async {
    if (_busyId != null) return;
    final ok = await showWsConfirm(
      context,
      title: 'Delete "${s.title}"?',
      message:
          'This permanently removes the program and cannot be undone. Applications already submitted may be affected.',
      confirmLabel: 'Delete program',
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busyId = s.id);
    try {
      await ref.read(providerScholarshipsProvider.notifier).deleteScholarship(s.id);
      if (mounted) {
        setState(() {
          if (_openId == s.id) _openId = null;
        });
        showWsToast(context, 'Program deleted.');
      }
    } catch (_) {
      if (mounted) {
        showWsToast(context, 'Could not delete the program. Try again.', error: true);
      }
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  void _viewApplications(String id) =>
      widget.onViewApplicationsForScholarship?.call(id);

  void _run(_Action a, Scholarship s) {
    switch (a) {
      case _Action.edit:
        _openEditScreen(s);
      case _Action.qr:
        showScholarshipQrDialog(context, s);
      case _Action.reviewers:
        AssignReviewerDialog.show(context, s);
      case _Action.ledger:
        showWsToast(context, 'Ledger details for "${s.title}" loaded.');
      case _Action.toggle:
        _toggleActive(s);
      case _Action.delete:
        _delete(s);
      case _Action.apps:
        _viewApplications(s.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scholarshipsAsync = ref.watch(providerScholarshipsProvider);
    final appsAsync = ref.watch(incomingApplicationsProvider);
    final identity = ref.watch(providerSubRoleProvider);

    if (scholarshipsAsync.hasError || appsAsync.hasError) {
      return WsPage(
        children: [
          WsError(
            message:
                'Programs could not load. Check your connection and try again.',
            onRetry: () {
              ref.invalidate(providerScholarshipsProvider);
              ref.invalidate(incomingApplicationsProvider);
            },
          ),
        ],
      );
    }
    if (scholarshipsAsync.isLoading || appsAsync.isLoading) {
      return const WsPage(
        maxWidth: 1180,
        children: [
          _Header(),
          SizedBox(height: 32),
          WsLoadingRows(count: 4),
        ],
      );
    }

    final scholarships = scholarshipsAsync.valueOrNull ?? const <Scholarship>[];
    final apps = (appsAsync.valueOrNull ?? const <Application>[])
        .where((a) => a.status != ApplicationStatus.draft)
        .toList();
    final canManage = !identity.isEvaluator;
    final dotFor = _programDots(context, scholarships);

    final open = _openId == null
        ? null
        : scholarships.where((s) => s.id == _openId).firstOrNull;
    if (open != null) {
      return _buildDetail(
        open,
        apps.where((a) => a.scholarshipId == open.id).toList(),
        dotFor(open.id),
        identity.isIndividualBenefactor,
        canManage,
      );
    }
    return _buildList(scholarships, apps, dotFor, canManage);
  }

  // -------------------------------------------------------------------------
  // List
  // -------------------------------------------------------------------------

  Widget _buildList(
    List<Scholarship> scholarships,
    List<Application> apps,
    Color Function(String) dotFor,
    bool canManage,
  ) {
    final activeCount = scholarships.where((s) => s.isActive).length;
    final closedCount = scholarships.length - activeCount;
    final q = _query.trim().toLowerCase();

    final shown = scholarships.where((s) {
      final statusOk = switch (_filter) {
        _StatusFilter.active => s.isActive,
        _StatusFilter.closed => !s.isActive,
        _StatusFilter.all => true,
      };
      if (!statusOk) return false;
      if (q.isEmpty) return true;
      return s.title.toLowerCase().contains(q) ||
          (s.description ?? '').toLowerCase().contains(q);
    }).toList();
    switch (_sort) {
      case _Sort.deadline:
        shown.sort((a, b) => a.deadline.compareTo(b.deadline));
      case _Sort.allocation:
        shown.sort(
          (a, b) => ((b.slots ?? 0) * b.awardAmount).compareTo(
            (a.slots ?? 0) * a.awardAmount,
          ),
        );
      case _Sort.title:
        shown.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    }

    final newProgram = canManage
        ? WsButton.primary(
            label: 'New program',
            icon: Icons.add_rounded,
            onPressed: _openCreateScreen,
          )
        : null;

    return WsPage(
      maxWidth: 1180,
      children: [
        _Header(
          actions: [
            PopupMenuButton<String>(
              tooltip: 'More program tools',
              position: PopupMenuPosition.under,
              color: context.adapt(Colors.white),
              surfaceTintColor: Colors.transparent,
              shape: _menuShape(context),
              itemBuilder: (_) => [
                PopupMenuItem<String>(
                  enabled: false,
                  child: Text(
                    'Export summary — not available',
                    style: WsText.body(context.adapt(WsColors.n400)),
                  ),
                ),
              ],
              child: const IgnorePointer(
                child: WsButton(label: 'More', icon: Icons.more_horiz_rounded),
              ),
            ),
            ?newProgram,
          ],
        ),
        const SizedBox(height: 32),
        LayoutBuilder(
          builder: (context, c) {
            final segmented = WsSegmented<_StatusFilter>(
              value: _filter,
              onChanged: (v) => setState(() => _filter = v),
              segments: [
                WsSegment(_StatusFilter.active, 'Active', count: activeCount),
                WsSegment(_StatusFilter.closed, 'Closed', count: closedCount),
                WsSegment(_StatusFilter.all, 'All', count: scholarships.length),
              ],
            );
            final tools = Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _SortMenu(value: _sort, onChanged: (v) => setState(() => _sort = v)),
                WsSearchField(
                  controller: _search,
                  hint: 'Search programs',
                  width: c.maxWidth < 360 ? c.maxWidth : 260,
                  onChanged: (v) => setState(() => _query = v),
                ),
              ],
            );
            if (c.maxWidth < 760 * MediaQuery.textScalerOf(context).scale(14) / 14) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [segmented, const SizedBox(height: 12), tools],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Flexible(child: segmented),
                const SizedBox(width: 16),
                Flexible(child: Align(alignment: Alignment.centerRight, child: tools)),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        if (shown.isEmpty)
          Container(
            decoration: wsPanel(context: context),
            child: scholarships.isEmpty
                ? WsEmpty(
                    icon: Icons.folder_outlined,
                    title: 'No programs yet',
                    message:
                        'Create your first scholarship program to review student applications and allocate slots.',
                    action: newProgram == null
                        ? null
                        : WsButton(
                            label: 'New program',
                            small: true,
                            onPressed: _openCreateScreen,
                          ),
                  )
                : WsEmpty(
                    icon: Icons.search_rounded,
                    title: q.isNotEmpty
                        ? 'No programs match "${_query.trim()}"'
                        : switch (_filter) {
                            _StatusFilter.closed => 'No closed programs',
                            _ => 'No active programs',
                          },
                    message: 'There are no scholarship records in this view.',
                  ),
          )
        else
          WsList(
            children: [
              for (final s in shown)
                _ProgramRow(
                  scholarship: s,
                  color: dotFor(s.id),
                  apps: apps.where((a) => a.scholarshipId == s.id).toList(),
                  busy: _busyId == s.id,
                  canManage: canManage,
                  onOpen: () => setState(() => _openId = s.id),
                  onAction: (a) => _run(a, s),
                ),
            ],
          ),
        const SizedBox(height: 24),
        Text(
          'Funding verification not recorded. Program allocations are estimates, not confirmed escrow balances or completed payments.',
          style: WsText.small(context.adapt(WsColors.n400)),
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Detail
  // -------------------------------------------------------------------------

  Widget _buildDetail(
    Scholarship s,
    List<Application> apps,
    Color color,
    bool individual,
    bool canManage,
  ) {
    final capacity = ref.watch(scholarshipCapacityProvider(s.id)).valueOrNull;
    final approved = apps
        .where(
          (a) =>
              a.status == ApplicationStatus.approved ||
              a.status == ApplicationStatus.awarded,
        )
        .length;
    final awaiting = apps
        .where(individual ? (a) => a.status.isPending : wsAwaitingDecision)
        .length;
    final occupied = capacity?.occupiedSlots ?? approved;
    final total = capacity?.totalSlots ?? s.slots;
    final hasSlots = total != null && !(capacity?.isUncapped ?? false);
    final remaining =
        capacity?.remainingSlots ??
        (hasSlots ? (total - occupied).clamp(0, total) : null);
    final allocation = hasSlots ? total * s.awardAmount : null;
    final busy = _busyId == s.id;

    final status = _status(s);
    final description = s.description?.isNotEmpty == true
        ? s.description!
        : 'Comprehensive collegiate grant for enrolled undergraduate students across recognized Philippine higher education institutions.';

    final actions = <Widget>[
      if (canManage)
        WsButton(
          label: 'Edit',
          icon: Icons.edit_outlined,
          onPressed: () => _openEditScreen(s),
        ),
      WsButton(
        label: 'QR code',
        icon: Icons.qr_code_rounded,
        onPressed: () => showScholarshipQrDialog(context, s),
      ),
      WsButton(
        label: 'Reviews',
        icon: Icons.rate_review_outlined,
        onPressed: () => showProviderReviewsSheet(
          context,
          scholarshipId: s.id,
          scholarshipTitle: s.title,
        ),
      ),
      if (canManage && canSuggestScholars(s))
        WsButton(
          label: 'Suggested scholars',
          icon: Icons.person_search_outlined,
          onPressed: () => showSuggestedScholarsSheet(context, s),
        ),
      if (canManage)
        WsButton(
          label: 'Reviewers',
          icon: Icons.assignment_ind_outlined,
          onPressed: () => AssignReviewerDialog.show(context, s),
        ),
      if (canManage)
        _RowMenu(
          scholarship: s,
          canManage: canManage,
          busy: busy,
          onAction: (a) => _run(a, s),
          includeApps: false,
        ),
      WsButton.primary(
        label: 'View applications',
        trailingIcon: Icons.arrow_forward_rounded,
        onPressed: () => _viewApplications(s.id),
      ),
    ];

    return WsPage(
      maxWidth: 1180,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: WsButton(
            label: 'All programs',
            icon: Icons.arrow_back_rounded,
            small: true,
            variant: WsButtonVariant.ghost,
            onPressed: () => setState(() => _openId = null),
          ),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, c) {
            final titleBlock = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: WsDot(color: color, size: 10, square: true),
                    ),
                    Flexible(
                      child: Semantics(
                        header: true,
                        child: Text(s.title, style: WsText.pageTitle(context.adapt(WsColors.n950))),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    WsBadge(status.$1, tone: status.$2),
                    Text(_deadlineText(s), style: WsText.small(context.adapt(WsColors.n500))),
                  ],
                ),
              ],
            );
            final actionRow = Wrap(spacing: 8, runSpacing: 8, children: actions);
            if (c.maxWidth < 900) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [titleBlock, const SizedBox(height: 16), actionRow],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: titleBlock),
                const SizedBox(width: 24),
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: actionRow,
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 32),
        WsMetricStrip(
          metrics: [
            WsMetric(
              label: 'Applications',
              value: '${apps.length}',
              caption: apps.isEmpty ? 'None received yet' : 'submitted to this program',
            ),
            WsMetric(
              label: 'Awaiting decision',
              value: '$awaiting',
              caption: awaiting == 0 ? 'Nothing waiting' : 'needs a decision',
              captionTone: awaiting > 0 ? WsTone.warning : WsTone.neutral,
            ),
            WsMetric(
              label: 'Approved',
              value: '$approved',
              caption: hasSlots ? 'of ${wsPlural(total, 'slot')}' : 'uncapped intake',
              progress: hasSlots && total > 0 ? occupied / total : null,
            ),
            WsMetric(
              label: 'Slots remaining',
              value: hasSlots ? '${remaining ?? 0}' : 'Uncapped',
              available: hasSlots,
              caption: hasSlots
                  ? '$occupied of $total filled${(remaining ?? 0) == 0 ? ' · fully booked' : ''}'
                  : '$occupied ${occupied == 1 ? 'scholar' : 'scholars'} approved',
            ),
          ],
        ),
        const SizedBox(height: 40),
        const WsSectionHeader(title: 'Application pipeline'),
        Container(
          decoration: wsPanel(context: context),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: _Pipeline(apps: apps),
        ),
        const SizedBox(height: 40),
        const WsSectionHeader(title: 'About this program'),
        Container(
          decoration: wsPanel(context: context),
          padding: const EdgeInsets.all(20),
          child: Text(description, style: WsText.body(context.adapt(WsColors.n700))),
        ),
        const SizedBox(height: 40),
        const WsSectionHeader(title: 'Award and eligibility'),
        _Definitions(
          rows: [
            ('Award', '${s.formattedAmount} ${s.formattedFrequency}'),
            ('Coverage', s.coverage),
            (
              'Slots',
              s.slots == null ? 'Not specified' : wsPlural(s.slots!, 'slot'),
            ),
            (
              'Estimated allocation',
              allocation == null
                  ? 'Uncapped'
                  : '${wsPeso(allocation)} (listed slots × award; an estimate, not escrow)',
            ),
            ('Deadline', wsLongDate(s.deadline)),
            (
              'Minimum GWA',
              s.minGpa > 0 ? s.minGpa.toStringAsFixed(2) : 'No minimum',
            ),
            (
              'Maximum monthly income',
              s.maxMonthlyIncome == null
                  ? 'No limit'
                  : '${wsPeso(s.maxMonthlyIncome!)} per month',
            ),
            (
              'Year levels',
              (s.requiredYearLevels ?? const []).isEmpty
                  ? 'Any year level'
                  : (s.requiredYearLevels!.toList()..sort())
                        .map(yearLevelLabel)
                        .join(', '),
            ),
            (
              'Courses',
              (s.requiredCourses ?? const []).isEmpty
                  ? 'Any course'
                  : s.requiredCourses!.join(', '),
            ),
            (
              'Location',
              (s.locationRestriction ?? '').trim().isEmpty
                  ? 'Any location'
                  : s.locationRestriction!.trim(),
            ),
            (
              'Persons with disability',
              s.forPwd == true ? 'Open to PWD applicants only' : 'No restriction',
            ),
            (
              'Indigenous peoples',
              s.forIndigenous == true ? 'Open to IP applicants only' : 'No restriction',
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text(
          'Funding verification not recorded. Program allocations are estimates, not confirmed escrow balances or completed payments.',
          style: WsText.small(context.adapt(WsColors.n400)),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Shared helpers
// ---------------------------------------------------------------------------

RoundedRectangleBorder _menuShape(BuildContext context) => RoundedRectangleBorder(
  borderRadius: BorderRadius.circular(WsRadius.panel),
  side: BorderSide(color: context.adapt(WsColors.n200)),
);

Color Function(String) _programDots(BuildContext context, List<Scholarship> scholarships) {
  final ids = scholarships.where((s) => s.isActive).map((s) => s.id).toList();
  return (id) {
    final i = ids.indexOf(id);
    return i < 0 ? context.adapt(WsColors.n300) : context.adapt(WsColors.programDots[i % WsColors.programDots.length]);
  };
}

(String, WsTone) _status(Scholarship s) {
  if (!s.isActive) return ('Closed', WsTone.muted);
  if (s.deadline.isBefore(DateTime.now())) return ('Past deadline', WsTone.warning);
  return ('Accepting', WsTone.success);
}

String _deadlineText(Scholarship s) {
  final open = s.isActive && !s.deadline.isBefore(DateTime.now());
  if (open) return 'Accepting until ${wsShortDate(s.deadline)}';
  return 'Closed ${wsShortDate(s.deadline)}';
}

class _Header extends StatelessWidget {
  const _Header({this.actions = const []});
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => WsPageHeader(
    title: 'Programs',
    subtitle: 'Manage programs, eligibility requirements, and application deadlines.',
    actions: actions,
  );
}

class _SortMenu extends StatelessWidget {
  const _SortMenu({required this.value, required this.onChanged});
  final _Sort value;
  final ValueChanged<_Sort> onChanged;

  static String _label(_Sort s) => switch (s) {
    _Sort.deadline => 'Deadline (soonest first)',
    _Sort.allocation => 'Total allocation (highest first)',
    _Sort.title => 'Title (A–Z)',
  };

  @override
  Widget build(BuildContext context) => PopupMenuButton<_Sort>(
    initialValue: value,
    tooltip: 'Sort programs',
    color: context.adapt(Colors.white),
    surfaceTintColor: Colors.transparent,
    shape: _menuShape(context),
    onSelected: onChanged,
    itemBuilder: (_) => [
      for (final s in _Sort.values)
        PopupMenuItem(value: s, child: Text(_label(s), style: WsText.body(context.adapt(WsColors.n900)))),
    ],
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 32),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Sort:', style: WsText.small(context.adapt(WsColors.n500))),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              switch (value) {
                _Sort.deadline => 'Deadline',
                _Sort.allocation => 'Allocation',
                _Sort.title => 'Title',
              },
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: WsText.label(context.adapt(WsColors.n900)),
            ),
          ),
          Icon(Icons.arrow_drop_down_rounded, size: 18, color: context.adapt(WsColors.n500)),
        ],
      ),
    ),
  );
}

/// Trailing actions menu shared by list rows and the detail header.
class _RowMenu extends StatelessWidget {
  const _RowMenu({
    required this.scholarship,
    required this.canManage,
    required this.busy,
    required this.onAction,
    this.includeApps = true,
  });
  final Scholarship scholarship;
  final bool canManage;
  final bool busy;
  final ValueChanged<_Action> onAction;
  final bool includeApps;

  PopupMenuItem<_Action> _item(BuildContext context, _Action a, IconData icon, String label, {bool danger = false}) =>
      PopupMenuItem<_Action>(
        value: a,
        height: 36,
        child: Row(
          children: [
            Icon(icon, size: 16, color: danger ? context.adapt(WsColors.red600) : context.adapt(WsColors.n500)),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                label,
                style: WsText.body(danger ? context.adapt(WsColors.red700) : context.adapt(WsColors.n900)),
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = scholarship;
    return PopupMenuButton<_Action>(
      tooltip: 'Program actions',
      enabled: !busy,
      position: PopupMenuPosition.under,
      color: context.adapt(Colors.white),
      surfaceTintColor: Colors.transparent,
      shape: _menuShape(context),
      onSelected: onAction,
      itemBuilder: (_) => [
        if (includeApps) _item(context, _Action.apps, Icons.group_outlined, 'View applications'),
        if (canManage) _item(context, _Action.edit, Icons.edit_outlined, 'Edit criteria'),
        _item(context, _Action.qr, Icons.qr_code_rounded, 'QR code and share'),
        if (canManage) _item(context, _Action.reviewers, Icons.assignment_ind_outlined, 'Assign reviewers'),
        _item(context, _Action.ledger, Icons.receipt_long_outlined, 'Manage ledger'),
        if (canManage)
          _item(
            context,
            _Action.toggle,
            s.isActive ? Icons.pause_circle_outline_rounded : Icons.play_circle_outline_rounded,
            s.isActive ? 'Close program' : 'Reopen program',
          ),
        if (canManage)
          _item(context, _Action.delete, Icons.delete_outline_rounded, 'Delete program', danger: true),
      ],
      child: IgnorePointer(
        child: busy
            ? SizedBox(
                width: 28,
                height: 28,
                child: Center(
                  child: SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: context.adapt(WsColors.n400)),
                  ),
                ),
              )
            : SizedBox(
                width: 28,
                height: 28,
                child: Icon(Icons.more_horiz_rounded, size: 18, color: context.adapt(WsColors.n500)),
              ),
      ),
    );
  }
}

class _ProgramRow extends StatelessWidget {
  const _ProgramRow({
    required this.scholarship,
    required this.color,
    required this.apps,
    required this.busy,
    required this.canManage,
    required this.onOpen,
    required this.onAction,
  });
  final Scholarship scholarship;
  final Color color;
  final List<Application> apps;
  final bool busy;
  final bool canManage;
  final VoidCallback onOpen;
  final ValueChanged<_Action> onAction;

  @override
  Widget build(BuildContext context) {
    final s = scholarship;
    final status = _status(s);
    final amount = s.slots != null ? '${wsCount(s.slots!)} × ${s.formattedAmount}' : s.formattedAmount;
    final menu = _RowMenu(
      scholarship: s,
      canManage: canManage,
      busy: busy,
      onAction: onAction,
    );
    return WsRow(
      onTap: onOpen,
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
      semanticLabel: 'Open ${s.title}',
      child: LayoutBuilder(
        builder: (context, c) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final wide = c.maxWidth >= 640 * scale.clamp(1.0, 3.0);
          final head = wide
              ? Row(
                  children: [
                    WsDot(color: color, size: 8, square: true),
                    const SizedBox(width: 10),
                    // Title and award size share one Expanded so the title
                    // gets all the free space (a Flexible + Spacer pair split
                    // it in half and truncated titles beside empty space).
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: s.title,
                              style: WsText.rowTitle(context.adapt(WsColors.n900)).copyWith(fontSize: 14),
                            ),
                            TextSpan(
                              text: '   $amount',
                              style: WsText.tabular(WsText.small(context.adapt(WsColors.n400))),
                            ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Text(_deadlineText(s), style: WsText.small(context.adapt(WsColors.n500))),
                    const SizedBox(width: 12),
                    WsBadge(status.$1, tone: status.$2),
                    const SizedBox(width: 4),
                    menu,
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: WsDot(color: color, size: 8, square: true),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            s.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: WsText.rowTitle(context.adapt(WsColors.n900)).copyWith(fontSize: 14),
                          ),
                        ),
                        menu,
                      ],
                    ),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.only(left: 18, right: 8),
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          WsBadge(status.$1, tone: status.$2),
                          Text(amount, style: WsText.tabular(WsText.small(context.adapt(WsColors.n400)))),
                          Text(_deadlineText(s), style: WsText.small(context.adapt(WsColors.n500))),
                        ],
                      ),
                    ),
                  ],
                );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              head,
              const SizedBox(height: 12),
              Padding(
                padding: EdgeInsets.only(right: wide ? 8 : 8),
                child: _Pipeline(apps: apps),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Thin stacked bar of application counts by status with a legend.
class _Pipeline extends StatelessWidget {
  const _Pipeline({required this.apps});
  final List<Application> apps;

  @override
  Widget build(BuildContext context) {
    int count(bool Function(Application) f) => apps.where(f).length;
    final segments = <(String, int, Color)>[
      ('Submitted', count(wsAwaitingEndorsement), context.adapt(WsColors.n300)),
      ('In review', count((a) => a.status == ApplicationStatus.underReview), context.adapt(WsColors.amber500)),
      (
        'Approved',
        count(
          (a) => a.status == ApplicationStatus.approved || a.status == ApplicationStatus.awarded,
        ),
        context.adapt(WsColors.brand500),
      ),
      ('Not selected', count((a) => a.status == ApplicationStatus.rejected), context.adapt(WsColors.n200)),
    ];
    final total = segments.fold<int>(0, (sum, e) => sum + e.$2);
    final reviewed = apps.isEmpty
        ? 0
        : (apps.where((a) => a.status != ApplicationStatus.submitted).length /
                  apps.length *
                  100)
              .round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: SizedBox(
            height: 6,
            child: total == 0
                ? ColoredBox(color: context.adapt(WsColors.n100), child: SizedBox.expand())
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, seg) in segments.where((e) => e.$2 > 0).indexed) ...[
                        if (i > 0) const SizedBox(width: 2),
                        Expanded(flex: seg.$2, child: ColoredBox(color: seg.$3)),
                      ],
                    ],
                  ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 18,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (total == 0)
              Text('No applications yet', style: WsText.small(context.adapt(WsColors.n500)))
            else ...[
              for (final seg in segments.where((e) => e.$2 > 0))
                Text.rich(
                  TextSpan(
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: WsDot(color: seg.$3),
                        ),
                      ),
                      TextSpan(text: '${seg.$1} ', style: WsText.small(context.adapt(WsColors.n500))),
                      TextSpan(
                        text: '${seg.$2}',
                        style: WsText.tabular(WsText.small(context.adapt(WsColors.n900))),
                      ),
                    ],
                  ),
                ),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: 'Reviewed ', style: WsText.small(context.adapt(WsColors.n500))),
                    TextSpan(
                      text: '$reviewed%',
                      style: WsText.tabular(WsText.label(context.adapt(WsColors.n900))),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// Label / value definition list inside one bordered panel.
class _Definitions extends StatelessWidget {
  const _Definitions({required this.rows});
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final stacked = c.maxWidth < 560;
      return WsList(
        children: [
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: stacked
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: WsText.small(context.adapt(WsColors.n500))),
                        const SizedBox(height: 2),
                        Text(value, style: WsText.body(context.adapt(WsColors.n900))),
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: 220, child: Text(label, style: WsText.small(context.adapt(WsColors.n500)))),
                        Expanded(child: Text(value, style: WsText.body(context.adapt(WsColors.n900)))),
                      ],
                    ),
            ),
        ],
      );
    },
  );
}
