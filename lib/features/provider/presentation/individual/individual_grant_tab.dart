import 'package:scholaris/features/profile/models/academic_level.dart';
import 'package:scholaris/shared/theme/scholaris_colors.dart';
// lib/features/provider/presentation/individual/individual_grant_tab.dart
//
// "Your programs" for individual sponsors: a searchable list of the
// scholarships you offer, with a single-program detail view (places, award and
// requirements) inside the same tab. Counts come from recorded applications;
// nothing here moves money.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/widgets/mascot_pose_view.dart';
import '../../../applications/models/application.dart';
import '../../../applications/providers/applications_provider.dart';
import '../../../community/presentation/provider_reviews_sheet.dart';
import '../../../scholarships/models/scholarship.dart';
import '../../../scholarships/providers/scholarship_capacity_provider.dart';
import '../../../suggested_scholars/presentation/suggested_scholars_sheet.dart';
import '../../providers/provider_scholarships_provider.dart';
import '../scholarship_form_screen.dart';
import '../widgets/scholarship_qr_dialog.dart';
import '../workspace/ws_components.dart';
import '../workspace/ws_format.dart';
import '../workspace/ws_tokens.dart';

enum _StatusFilter { active, closed, all }

class IndividualGrantTab extends ConsumerStatefulWidget {
  const IndividualGrantTab({super.key});

  @override
  ConsumerState<IndividualGrantTab> createState() => _IndividualGrantTabState();
}

class _IndividualGrantTabState extends ConsumerState<IndividualGrantTab> {
  _StatusFilter _filter = _StatusFilter.all;
  final _search = TextEditingController();
  String _query = '';
  String? _openId;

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

  static bool _isApproved(Application a) =>
      a.status == ApplicationStatus.approved ||
      a.status == ApplicationStatus.awarded;

  @override
  Widget build(BuildContext context) {
    final scholarshipsAsync = ref.watch(providerScholarshipsProvider);
    final appsAsync = ref.watch(incomingApplicationsProvider);

    if (scholarshipsAsync.hasError && scholarshipsAsync.valueOrNull == null) {
      return WsPage(
        maxWidth: 1180,
        children: [
          const _Header(),
          const SizedBox(height: 32),
          WsError(
            message:
                'Your programs could not load. Check your connection and try again.',
            onRetry: () => ref.invalidate(providerScholarshipsProvider),
          ),
        ],
      );
    }
    if (scholarshipsAsync.isLoading && scholarshipsAsync.valueOrNull == null) {
      return const WsPage(
        maxWidth: 1180,
        children: [
          _Header(),
          SizedBox(height: 32),
          WsLoadingRows(count: 3),
        ],
      );
    }

    final scholarships = scholarshipsAsync.valueOrNull ?? const <Scholarship>[];
    final apps = (appsAsync.valueOrNull ?? const <Application>[])
        .where((a) => a.status != ApplicationStatus.draft)
        .toList();

    final open = _openId == null
        ? null
        : scholarships.where((s) => s.id == _openId).firstOrNull;
    if (open != null) {
      return _buildDetail(
        open,
        apps.where((a) => a.scholarshipId == open.id).toList(),
      );
    }
    return _buildList(scholarships, apps, appsAsync);
  }

  // -------------------------------------------------------------------------
  // List
  // -------------------------------------------------------------------------

  Widget _buildList(
    List<Scholarship> scholarships,
    List<Application> apps,
    AsyncValue<List<Application>> appsAsync,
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
    }).toList()..sort((a, b) => a.deadline.compareTo(b.deadline));

    final newProgram = WsButton.primary(
      label: 'New program',
      icon: Icons.add_rounded,
      onPressed: _openCreateScreen,
    );

    return WsPage(
      maxWidth: 1180,
      children: [
        _Header(actions: [newProgram]),
        const SizedBox(height: 32),
        if (scholarships.isNotEmpty) ...[
          LayoutBuilder(
            builder: (context, c) {
              final segmented = WsSegmented<_StatusFilter>(
                value: _filter,
                onChanged: (v) => setState(() => _filter = v),
                segments: [
                  WsSegment(_StatusFilter.all, 'All', count: scholarships.length),
                  WsSegment(_StatusFilter.active, 'Open', count: activeCount),
                  WsSegment(_StatusFilter.closed, 'Closed', count: closedCount),
                ],
              );
              final search = WsSearchField(
                controller: _search,
                hint: 'Search your programs',
                width: c.maxWidth < 360 ? c.maxWidth : 260,
                onChanged: (v) => setState(() => _query = v),
              );
              if (c.maxWidth <
                  760 * MediaQuery.textScalerOf(context).scale(14) / 14) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: segmented,
                    ),
                    const SizedBox(height: 12),
                    search,
                  ],
                );
              }
              return Row(
                children: [
                  Flexible(child: segmented),
                  const SizedBox(width: 16),
                  Flexible(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: search,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
        ],
        if (scholarships.isEmpty)
          Container(
            decoration: wsPanel(context: context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ExcludeSemantics(
                    child: MascotPoseView(
                      pose: MascotPose.celebrating,
                      height: 104,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'You have no programs yet',
                    style: WsText.rowTitle(context.adapt(WsColors.n900)),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: Text(
                      'Create your first scholarship to start supporting a student.',
                      style: WsText.small(context.adapt(WsColors.n500)),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 16),
                  WsButton.primary(
                    label: 'Create a program',
                    icon: Icons.add_rounded,
                    small: true,
                    onPressed: _openCreateScreen,
                  ),
                ],
              ),
            ),
          )
        else if (shown.isEmpty)
          Container(
            decoration: wsPanel(context: context),
            child: WsEmpty(
              icon: Icons.search_rounded,
              title: q.isNotEmpty
                  ? 'No programs match "${_query.trim()}"'
                  : switch (_filter) {
                      _StatusFilter.closed => 'No closed programs',
                      _ => 'No open programs',
                    },
              message: 'Try another view or search.',
            ),
          )
        else
          WsList(
            children: [
              for (final s in shown)
                _ProgramRow(
                  scholarship: s,
                  approved: apps
                      .where((a) => a.scholarshipId == s.id && _isApproved(a))
                      .length,
                  appsLoading: appsAsync.isLoading && !appsAsync.hasValue,
                  appsError: appsAsync.hasError && !appsAsync.hasValue,
                  onRetry: () => ref.invalidate(incomingApplicationsProvider),
                  onOpen: () => setState(() => _openId = s.id),
                  onEdit: () => _openEditScreen(s),
                  onQr: () => showScholarshipQrDialog(context, s),
                ),
            ],
          ),
        const SizedBox(height: 24),
        Text(
          'Award amounts are what you list for students. Nothing here sends or holds money.',
          style: WsText.small(context.adapt(WsColors.n400)),
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Detail
  // -------------------------------------------------------------------------

  Widget _buildDetail(Scholarship s, List<Application> apps) {
    final capacity = ref.watch(scholarshipCapacityProvider(s.id)).valueOrNull;
    final approved = apps.where(_isApproved).length;
    final waiting = apps.where((a) => a.status.isPending).length;
    final occupied = capacity?.occupiedSlots ?? approved;
    final total = capacity?.totalSlots ?? s.slots;
    final hasSlots = total != null && !(capacity?.isUncapped ?? false);
    final remaining =
        capacity?.remainingSlots ??
        (hasSlots ? (total - occupied).clamp(0, total) : null);
    final status = _status(s);
    final description = s.description?.isNotEmpty == true
        ? s.description!
        : 'A scholarship for enrolled undergraduate students at Philippine higher education institutions.';

    final actions = <Widget>[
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
      if (canSuggestScholars(s))
        WsButton(
          label: 'Suggested scholars',
          icon: Icons.person_search_outlined,
          onPressed: () => showSuggestedScholarsSheet(context, s),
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
                Semantics(
                  header: true,
                  child: Text(s.title, style: WsText.pageTitle(context.adapt(WsColors.n950))),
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
            if (c.maxWidth < 760) {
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
                actionRow,
              ],
            );
          },
        ),
        const SizedBox(height: 32),
        WsMetricStrip(
          metrics: [
            WsMetric(
              label: 'Students who applied',
              value: '${apps.length}',
              caption: apps.isEmpty ? 'None yet' : 'to this program',
            ),
            WsMetric(
              label: 'Waiting for you',
              value: '$waiting',
              caption: waiting == 0 ? 'All caught up' : 'need your decision',
              captionTone: waiting > 0 ? WsTone.warning : WsTone.neutral,
            ),
            WsMetric(
              label: 'Approved',
              value: '$approved',
              caption: hasSlots ? 'of ${wsPlural(total, 'place')}' : 'No limit set',
              progress: hasSlots && total > 0 ? occupied / total : null,
            ),
            WsMetric(
              label: 'Places left',
              value: hasSlots ? '${remaining ?? 0}' : 'Open',
              available: hasSlots,
              caption: hasSlots
                  ? '$occupied of $total filled${(remaining ?? 0) == 0 ? ' · full' : ''}'
                  : 'Capacity not set',
            ),
          ],
        ),
        const SizedBox(height: 40),
        const WsSectionHeader(title: 'About this program'),
        Container(
          decoration: wsPanel(context: context),
          padding: const EdgeInsets.all(20),
          child: Text(description, style: WsText.body(context.adapt(WsColors.n700))),
        ),
        const SizedBox(height: 40),
        const WsSectionHeader(title: 'Award and requirements'),
        _Definitions(
          rows: [
            ('Award', '${s.formattedAmount} ${s.formattedFrequency}'),
            ('Coverage', s.coverage),
            (
              'Places',
              s.slots == null ? 'Not specified' : wsPlural(s.slots!, 'place'),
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
          ],
        ),
        const SizedBox(height: 24),
        Text(
          'Award amounts are what you list for students. Nothing here sends or holds money.',
          style: WsText.small(context.adapt(WsColors.n400)),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

(String, WsTone) _status(Scholarship s) {
  if (!s.isActive) return ('Closed', WsTone.muted);
  if (s.deadline.isBefore(DateTime.now())) {
    return ('Past deadline', WsTone.warning);
  }
  return ('Open', WsTone.success);
}

String _deadlineText(Scholarship s) {
  final open = s.isActive && !s.deadline.isBefore(DateTime.now());
  if (open) return 'Open until ${wsShortDate(s.deadline)}';
  return 'Closed ${wsShortDate(s.deadline)}';
}

class _Header extends StatelessWidget {
  const _Header({this.actions = const []});
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => WsPageHeader(
    title: 'Your programs',
    subtitle: 'The scholarships you offer, who can apply, and how many places are left.',
    actions: actions,
  );
}

class _ProgramRow extends StatelessWidget {
  const _ProgramRow({
    required this.scholarship,
    required this.approved,
    required this.appsLoading,
    required this.appsError,
    required this.onRetry,
    required this.onOpen,
    required this.onEdit,
    required this.onQr,
  });
  final Scholarship scholarship;
  final int approved;
  final bool appsLoading;
  final bool appsError;
  final VoidCallback onRetry;
  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final VoidCallback onQr;

  @override
  Widget build(BuildContext context) {
    final s = scholarship;
    final status = _status(s);
    final amount = '${s.formattedAmount} ${s.formattedFrequency}';
    final total = s.slots;
    final tools = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        WsIconButton(
          icon: Icons.qr_code_rounded,
          tooltip: 'Show QR code',
          onPressed: onQr,
        ),
        WsIconButton(
          icon: Icons.edit_outlined,
          tooltip: 'Edit program',
          onPressed: onEdit,
        ),
      ],
    );

    final Widget places;
    if (appsLoading) {
      places = Text('Checking places…', style: WsText.small(context.adapt(WsColors.n500)));
    } else if (appsError) {
      places = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text('Places unavailable', style: WsText.small(context.adapt(WsColors.n500)))),
          const SizedBox(width: 8),
          WsLink(label: 'Retry', onTap: onRetry),
        ],
      );
    } else if (total == null) {
      places = Text(
        '$approved approved · Places not set',
        style: WsText.tabular(WsText.small(context.adapt(WsColors.n500))),
      );
    } else {
      final ratio = total > 0 ? (approved / total).clamp(0.0, 1.0) : 0.0;
      places = Row(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: SizedBox(
                height: 6,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: context.adapt(WsColors.n100)),
                    FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: ratio,
                      child: ColoredBox(color: context.adapt(WsColors.brand500)),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              '$approved of ${wsPlural(total, 'place')} filled',
              style: WsText.tabular(WsText.small(context.adapt(WsColors.n500))),
            ),
          ),
        ],
      );
    }

    return WsRow(
      onTap: onOpen,
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
      semanticLabel: 'Open ${s.title}',
      child: LayoutBuilder(
        builder: (context, c) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final wide = c.maxWidth >= 820 * scale.clamp(1.0, 3.0);
          final head = wide
              ? Row(
                  children: [
                    // One Expanded for title + amount (see org Programs row).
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
                    tools,
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            s.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: WsText.rowTitle(context.adapt(WsColors.n900)).copyWith(fontSize: 14),
                          ),
                        ),
                        tools,
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 12,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        WsBadge(status.$1, tone: status.$2),
                        Text(
                          amount,
                          style: WsText.tabular(WsText.small(context.adapt(WsColors.n400))),
                        ),
                        Text(_deadlineText(s), style: WsText.small(context.adapt(WsColors.n500))),
                      ],
                    ),
                  ],
                );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              head,
              const SizedBox(height: 12),
              Padding(padding: const EdgeInsets.only(right: 8), child: places),
            ],
          );
        },
      ),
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
                        SizedBox(
                          width: 220,
                          child: Text(label, style: WsText.small(context.adapt(WsColors.n500))),
                        ),
                        Expanded(
                          child: Text(value, style: WsText.body(context.adapt(WsColors.n900))),
                        ),
                      ],
                    ),
            ),
        ],
      );
    },
  );
}
