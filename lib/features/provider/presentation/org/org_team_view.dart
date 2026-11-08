// lib/features/provider/presentation/org/org_team_view.dart
//
// Organization "Team & access": roster of Org Admins, Evaluators and Finance
// officers, plus reviewer scholarship assignments. Built from the shared
// provider-workspace kit.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:scholaris/features/scholarships/models/scholarship.dart';

import '../../models/organization_team_member.dart';
import '../../providers/organization_team_provider.dart';
import '../../providers/provider_scholarships_provider.dart';
import '../workspace/ws_components.dart';
import '../workspace/ws_format.dart';
import '../workspace/ws_tokens.dart';
import 'widgets/assign_reviewer_dialog.dart';

class OrgTeamView extends ConsumerStatefulWidget {
  const OrgTeamView({super.key});

  @override
  ConsumerState<OrgTeamView> createState() => _OrgTeamViewState();
}

class _OrgTeamViewState extends ConsumerState<OrgTeamView> {
  final _search = TextEditingController();
  String _searchQuery = '';
  String? _selectedRoleFilter;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _openScholarshipAssignmentPicker(
    OrganizationTeamMember reviewer,
  ) async {
    // Snapshot the palette: this body uses colors after awaits.
    final palette = context.colors;
    Color adaptNow(Color c) =>
        palette.isDark ? scholarisDarkVariant(c) : c;
    final scholarships = await ref.read(providerScholarshipsProvider.future);
    if (!mounted) return;

    if (scholarships.isEmpty) {
      showWsToast(context, 'No scholarships available to assign.');
      return;
    }

    showDialog<void>(
      context: context,
      barrierColor: const Color(0x40171717),
      builder: (ctx) => WsDialog(
        title: 'Select Grant Program for ${reviewer.fullName}',
        width: 440,
        footer: [
          WsButton(label: 'Cancel', onPressed: () => Navigator.of(ctx).pop()),
        ],
        child: WsList(
          children: [
            for (final s in scholarships)
              WsRow(
                onTap: () {
                  Navigator.of(ctx).pop();
                  AssignReviewerDialog.show(context, s);
                },
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.title, style: WsText.rowTitle(adaptNow(WsColors.n900))),
                          const SizedBox(height: 2),
                          Text(
                            '₱${s.awardAmount} / yr',
                            style: WsText.tabular(WsText.small(adaptNow(WsColors.n500))),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: adaptNow(WsColors.n400),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rosterAsync = ref.watch(organizationRosterProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(organizationRosterProvider);
        await ref.read(organizationRosterProvider.future);
      },
      color: context.adapt(WsColors.brand600),
      child: WsPage(
        children: [
          const WsPageHeader(
            title: 'Team & access',
            subtitle: 'Manage your team and scholarship review assignments.',
          ),
          const SizedBox(height: WsSpace.x8),
          ...rosterAsync.when(
            loading: () => const [WsLoadingRows(count: 4)],
            error: (err, _) => [
              WsError(
                message: 'Could not load team roster',
                onRetry: () => ref.invalidate(organizationRosterProvider),
              ),
            ],
            data: _content,
          ),
        ],
      ),
    );
  }

  List<Widget> _content(List<OrganizationTeamMember> roster) {
    final reviewers = roster.where((m) => m.isReviewer && m.active).length;
    final finance = roster.where((m) => m.isFinance && m.active).length;
    final admins = roster.where((m) => m.isOrgAdmin && m.active).length;

    var filtered = roster;
    if (_selectedRoleFilter != null) {
      filtered = filtered.where((m) => m.role == _selectedRoleFilter).toList();
    }
    final q = _searchQuery.trim().toLowerCase();
    if (q.isNotEmpty) {
      filtered = filtered
          .where(
            (m) =>
                m.fullName.toLowerCase().contains(q) ||
                m.roleDisplay.toLowerCase().contains(q),
          )
          .toList();
    }

    return [
      WsMetricStrip(
        metrics: [
          WsMetric(label: 'Members', value: '${roster.length}'),
          WsMetric(label: 'Org admins', value: '$admins'),
          WsMetric(label: 'Evaluators', value: '$reviewers'),
          WsMetric(label: 'Finance', value: '$finance'),
        ],
      ),
      const SizedBox(height: WsSpace.x10),
      WsSectionHeader(
        title: 'Members',
        meta: wsPlural(filtered.length, 'member'),
      ),
      Wrap(
        spacing: 12,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          WsSearchField(
            controller: _search,
            hint: 'Search staff by name or role',
            onChanged: (v) => setState(() => _searchQuery = v),
          ),
          WsSegmented<String?>(
            segments: const [
              WsSegment<String?>(null, 'All roles'),
              WsSegment<String?>('reviewer', 'Evaluators'),
              WsSegment<String?>('finance', 'Finance'),
              WsSegment<String?>('org_admin', 'Org admins'),
            ],
            value: _selectedRoleFilter,
            onChanged: (v) => setState(() => _selectedRoleFilter = v),
          ),
        ],
      ),
      const SizedBox(height: WsSpace.x4),
      if (filtered.isEmpty)
        Container(
          decoration: wsPanel(context: context),
          // Describe the real state: an empty team is not a filter miss.
          child: _searchQuery.trim().isEmpty && _selectedRoleFilter == null
              ? const WsEmpty(
                  icon: Icons.group_outlined,
                  title: 'No team members yet',
                  message: 'Evaluators and finance staff added to your organization will appear here.',
                )
              : const WsEmpty(
                  icon: Icons.group_off_rounded,
                  title: 'No members found',
                  message:
                      'No team members match the search or the selected role.',
                ),
        )
      else
        LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth >= 760;
            return WsList(
              header: wide ? const _TableHeader() : null,
              children: [
                for (final m in filtered)
                  _MemberRow(
                    key: ValueKey(m.userId),
                    member: m,
                    wide: wide,
                    onAssign: m.isReviewer && m.active
                        ? () => _openScholarshipAssignmentPicker(m)
                        : null,
                  ),
              ],
            );
          },
        ),
      const SizedBox(height: WsSpace.x10),
      const WsSectionHeader(title: 'Roles'),
      const _RoleDescriptions(),
    ];
  }
}

const _colRole = 160.0;
const _colStatus = 136.0;
const _colJoined = 104.0;
const _colAction = 136.0;

class _TableHeader extends StatelessWidget {
  const _TableHeader();

  @override
  Widget build(BuildContext context) {
    Widget h(String t, double w) => SizedBox(
      width: w,
      child: Text(t, style: WsText.label(context.adapt(WsColors.n500))),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Row(
        children: [
          Expanded(child: Text('Member', style: WsText.label(context.adapt(WsColors.n500)))),
          h('Role', _colRole),
          h('Status', _colStatus),
          h('Joined', _colJoined),
          const SizedBox(width: _colAction),
        ],
      ),
    );
  }
}

String _roleLabel(OrganizationTeamMember m) => switch (m.role) {
  'org_admin' => 'Org admin',
  'reviewer' => 'Evaluator',
  'finance' => 'Finance',
  _ => m.roleDisplay,
};

String _memberCaption(OrganizationTeamMember m) {
  if (m.isReviewer) {
    return '${m.assignedScholarshipCount} scholarship grant${m.assignedScholarshipCount == 1 ? "" : "s"} assigned for review';
  }
  // Say what the role can reach (mirrors the shell's RBAC: org admins see
  // everything, finance sees Funding and Reports). A truncated database ID
  // meant nothing to the admin reading this list.
  if (m.isOrgAdmin) return 'Full access: decisions, funding and team';
  if (m.isFinance) return 'Access to funding and reports';
  return 'Organization member';
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    super.key,
    required this.member,
    required this.wide,
    required this.onAssign,
  });

  final OrganizationTeamMember member;
  final bool wide;
  final VoidCallback? onAssign;

  @override
  Widget build(BuildContext context) {
    final m = member;
    final identity = Row(
      children: [
        WsAvatar(name: m.fullName, size: 32),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                m.fullName,
                style: WsText.rowTitle(context.adapt(WsColors.n900)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                _memberCaption(m),
                style: WsText.small(context.adapt(WsColors.n500)),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
    final role = WsBadge(_roleLabel(m), dot: false);
    final status = WsBadge(
      m.active ? 'Active' : 'Inactive',
      tone: m.active ? WsTone.success : WsTone.muted,
    );
    final joined = Text(
      m.createdAt == null ? '—' : wsShortDate(m.createdAt!),
      style: WsText.tabular(WsText.small(context.adapt(WsColors.n500))),
    );
    final assign = onAssign == null
        ? null
        : WsButton(
            label: 'Assign grants',
            icon: Icons.assignment_ind_outlined,
            small: true,
            onPressed: onAssign,
          );

    if (wide) {
      return WsRow(
        child: Row(
          children: [
            Expanded(child: identity),
            SizedBox(
              width: _colRole,
              child: Align(alignment: Alignment.centerLeft, child: role),
            ),
            SizedBox(
              width: _colStatus,
              child: Align(alignment: Alignment.centerLeft, child: status),
            ),
            SizedBox(width: _colJoined, child: joined),
            SizedBox(
              width: _colAction,
              child: Align(
                alignment: Alignment.centerRight,
                child: assign ?? const SizedBox.shrink(),
              ),
            ),
          ],
        ),
      );
    }
    return WsRow(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          identity,
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(left: 44),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      _roleLabel(m),
                      style: WsText.small(context.adapt(WsColors.n700)),
                    ),
                    status,
                  ],
                ),
                if (m.createdAt != null || assign != null) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (m.createdAt != null)
                        Text(
                          'Joined ${wsShortDate(m.createdAt!)}',
                          style: WsText.tabular(WsText.small(context.adapt(WsColors.n500))),
                        ),
                      ?assign,
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RoleDescriptions extends StatelessWidget {
  const _RoleDescriptions();

  static const _roles = [
    (
      'Org admin',
      'Makes the final decision on applications, manages programs and the team, and assigns evaluators to programs.',
    ),
    (
      'Evaluator',
      'Reviews the applications for the programs they are assigned to and endorses them for a decision.',
    ),
    (
      'Finance',
      'Handles funding and disbursement records. Does not review or decide applications.',
    ),
  ];

  @override
  Widget build(BuildContext context) => WsList(
    children: [
      for (final r in _roles)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: LayoutBuilder(
            builder: (context, c) {
              final name = Text(r.$1, style: WsText.rowTitle(context.adapt(WsColors.n900)));
              final desc = Text(r.$2, style: WsText.body(context.adapt(WsColors.n500)));
              if (c.maxWidth < 560) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [name, const SizedBox(height: 4), desc],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 160, child: name),
                  Expanded(child: desc),
                ],
              );
            },
          ),
        ),
    ],
  );
}
