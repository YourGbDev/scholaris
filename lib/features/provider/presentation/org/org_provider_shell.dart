// lib/features/provider/presentation/org/org_provider_shell.dart
//
// Institutional / Organization Provider Console Shell
// Apple Design DNA pass: 256px light sidebar (#F5F5F7), active green fill (#0F4D2E)
// with pure white text, profile footer block, clean top bar, and real Scholaris branding.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter/services.dart';

import 'package:scholaris/features/applications/models/application.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/profile/models/applicant_profile.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/shared/utils/constants.dart';
import 'package:scholaris/shared/widgets/logout_confirmation_dialog.dart';

import '../../intelligence/applicant_view.dart';
import '../../providers/provider_scholarships_provider.dart';
import '../../providers/provider_sub_role_provider.dart';
import '../workspace/ws_intelligence.dart';
import '../scholarship_form_screen.dart';
import '../widgets/provider_verification_banner.dart';
import '../widgets/provider_overview_panel.dart';
import 'org_activity_log_view.dart';
import 'org_analytics_tab.dart';
import 'org_review_analytics_tab.dart';
import 'org_disbursements_tab.dart';
import 'org_incoming_applications_tab.dart';
import 'org_provider_theme.dart';
import '../widgets/org_workspace_transition.dart';
import 'org_scholarships_tab.dart';
import 'org_settings_tab.dart';
import 'org_team_view.dart';
import '../workspace/ws_components.dart';
import '../workspace/ws_shell.dart';
import '../workspace/ws_tokens.dart';
import '../workspace/ws_review_page.dart';
import '../../../../core/auth/landing_redirect.dart';

class OrgProviderShell extends ConsumerStatefulWidget {
  const OrgProviderShell({
    super.key,
    this.initialTab = 8,
    this.autoOpenDrawer = false,
  });

  final int initialTab;
  final bool autoOpenDrawer;

  @override
  ConsumerState<OrgProviderShell> createState() => _OrgProviderShellState();
}

class _OrgProviderShellState extends ConsumerState<OrgProviderShell> {
  late int _selectedTab;
  String? _applicationScholarshipId;

  /// Applicant list view asked for in the Intelligence tab (tab 9).
  ApplicantView? _applicantView;
  bool _drawerOpened = false;
  final _metricMotionBucket = PageStorageBucket();

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab;
    if (widget.autoOpenDrawer) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openDrawerOnce());
    }
  }

  void _openDrawerOnce() async {
    if (_drawerOpened || !mounted) return;
    _drawerOpened = true;
    final apps = await ref.read(incomingApplicationsProvider.future);
    if (apps.isEmpty || !mounted) return;
    final app = apps.first;
    if (!mounted) return;
    WsReviewPage.open(context, app: app, queue: apps);
  }

  void _openCommandPalette(BuildContext context) {
    showDialog<void>(
      context: context,
      barrierColor: const Color(0x33000000),
      animationStyle: AnimationStyle.noAnimation,
      builder: (dialogCtx) {
        return _OrgCommandPaletteDialog(
          onSelectTab: (tabIndex) {
            setState(() => _selectedTab = tabIndex);
          },
          onOpenNewGrant: () {
            Navigator.of(context).push(
              MaterialPageRoute<bool>(
                builder: (_) => const ScholarshipFormScreen(),
              ),
            );
          },
          onSelectApplication: (app, scholarship, profile) {
            WsReviewPage.open(context, app: app);
          },
        );
      },
    );
  }

  static Future<void> _handleSignOut(BuildContext context) async {
    final confirmed = await showLogoutConfirmationDialog(context);
    if (confirmed) {
      await handleProviderSignOut();
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: workspaceTheme(Theme.of(context)),
    child: Builder(builder: _buildWorkspace),
  );

  Widget _buildWorkspace(BuildContext context) {
    final membership = ref.watch(organizationMembershipProvider);
    if (membership.isLoading) {
      return Scaffold(
        backgroundColor: context.adapt(Colors.white),
        body: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: context.adapt(WsColors.n400)),
          ),
        ),
      );
    }
    final identity = ref.watch(providerSubRoleProvider);
    if (identity.role == ProviderSubRole.unavailable) {
      return Scaffold(
        backgroundColor: context.adapt(Colors.white),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: WsEmpty(
              icon: Icons.lock_outline_rounded,
              title: 'Organization access unavailable',
              message:
                  'We could not confirm your organization membership. Try again, or sign out and use a different account.',
              action: Wrap(
                spacing: 8,
                children: [
                  WsButton(
                    label: 'Sign out',
                    onPressed: () => _handleSignOut(context),
                  ),
                  WsButton.primary(
                    label: 'Try again',
                    onPressed: () =>
                        ref.invalidate(organizationMembershipProvider),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // RBAC tab enforcement:
    // Finance: Funding (4), Reports (3), Settings (5).
    // Evaluator: Applications (0), Decisioning (1), Settings (5).
    // Org admin: everything, including Team (6) and Activity (7).
    if (identity.isFinance && (_selectedTab < 3 || _selectedTab >= 6)) {
      _selectedTab = 4;
    } else if (identity.isEvaluator &&
        (_selectedTab == 2 ||
            _selectedTab == 3 ||
            _selectedTab == 4 ||
            (_selectedTab >= 6 && _selectedTab != 9))) {
      _selectedTab = 0;
    }

    final apps = ref.watch(incomingApplicationsProvider).valueOrNull ?? const [];
    final scholarships =
        ref.watch(providerScholarshipsProvider).valueOrNull ?? const [];
    final awaitingDecision = apps
        .where(
          (a) =>
              a.status == ApplicationStatus.underReview && a.endorsedBy != null,
        )
        .length;
    final awaitingEndorsement = apps
        .where((a) => a.status == ApplicationStatus.submitted)
        .length;

    final tabs = [
      OrgIncomingApplicationsTab(
        key: ValueKey(
          'org_applications_tab_${_applicationScholarshipId ?? 'all'}'
          '_${_applicantView ?? 'default'}',
        ),
        initialScholarshipId: _applicationScholarshipId,
        initialView: _applicantView,
      ),
      const OrgIncomingApplicationsTab(
        key: ValueKey('org_decisioning_tab'),
        isDecisioningMode: true,
      ),
      OrgScholarshipsTab(
        key: const ValueKey('org_scholarships_tab'),
        onViewApplicationsForScholarship: _openProgramApplications,
      ),
      identity.isOrgAdmin
          ? const OrgReviewAnalyticsTab(
              key: ValueKey('org_review_analytics_tab'),
            )
          : const OrgAnalyticsTab(key: ValueKey('org_analytics_tab')),
      const OrgDisbursementsTab(key: ValueKey('org_disbursements_tab')),
      const OrgSettingsTab(key: ValueKey('org_settings_tab')),
      const OrgTeamView(key: ValueKey('org_team_view')),
      const OrgActivityLogView(key: ValueKey('org_activity_log_view')),
      ProviderOverview(
        individual: false,
        onApplications: () => _select(0),
        onScholarships: () => _select(2),
        onTeam: () => _select(6),
        onActivity: () => _select(7),
        onAnalytics: () => _select(3),
        onProgram: _openProgramApplications,
        onNewProgram: () => Navigator.of(context).push(
          MaterialPageRoute<bool>(builder: (_) => const ScholarshipFormScreen()),
        ),
      ),
      WsIntelligencePage(
        key: const ValueKey('org_intelligence_view'),
        organization: true,
        onOrganize: (view) => setState(() {
          _applicantView = view;
          _applicationScholarshipId = view.scholarshipId;
          _selectedTab = 0;
        }),
      ),
    ];

    final sections = <WsNavSection>[
      if (identity.isOrgAdmin) ...[
        WsNavSection(
          items: [
            const WsNavItem(id: 8, label: 'Home', icon: Icons.home_outlined),
            const WsNavItem(
              id: 2,
              label: 'Programs',
              icon: Icons.folder_outlined,
            ),
            WsNavItem(
              id: 0,
              label: 'Applications',
              icon: Icons.inbox_outlined,
              badge: awaitingDecision,
            ),
            const WsNavItem(
              id: 9,
              label: 'Intelligence',
              icon: Icons.auto_awesome_outlined,
            ),
            const WsNavItem(
              id: 6,
              label: 'Team & access',
              icon: Icons.people_outline_rounded,
            ),
            const WsNavItem(
              id: 7,
              label: 'Activity log',
              icon: Icons.history_rounded,
            ),
          ],
        ),
        const WsNavSection(
          title: 'Oversight',
          items: [
            WsNavItem(
              id: 4,
              label: 'Funding',
              icon: Icons.account_balance_wallet_outlined,
            ),
            WsNavItem(id: 3, label: 'Reports', icon: Icons.bar_chart_rounded),
          ],
        ),
      ] else if (identity.isEvaluator)
        WsNavSection(
          items: [
            WsNavItem(
              id: 0,
              label: 'Applications',
              icon: Icons.inbox_outlined,
              count: awaitingEndorsement,
            ),
            const WsNavItem(
              id: 9,
              label: 'Intelligence',
              icon: Icons.auto_awesome_outlined,
            ),
          ],
        )
      else if (identity.isFinance)
        const WsNavSection(
          items: [
            WsNavItem(
              id: 4,
              label: 'Funding',
              icon: Icons.account_balance_wallet_outlined,
            ),
            WsNavItem(id: 3, label: 'Reports', icon: Icons.bar_chart_rounded),
          ],
        ),
    ];

    final programLinks = identity.isFinance
        ? const <WsProgramLink>[]
        : [
            for (final (i, s) in scholarships.where((s) => s.isActive).indexed)
              WsProgramLink(
                id: s.id,
                label: s.title,
                color: context.adapt(WsColors.programDots[i % WsColors.programDots.length]),
                trailing: '${apps.where((a) => a.scholarshipId == s.id).length}',
              ),
          ];

    // Applications covers the old Decisioning entry, so keep it highlighted.
    final navSelected = _selectedTab == 1 ? 0 : _selectedTab;

    final shell = WsShellScaffold(
      compactTitle: identity.name,
      onSearch: () => _openCommandPalette(context),
      banner: const ProviderVerificationBanner(),
      sidebarBuilder: (onClose) => WsSidebar(
        workspaceName: identity.name,
        workspaceCaption: identity.roleSubtitle,
        sections: sections,
        selectedId: navSelected,
        onSelect: (id) {
          onClose?.call();
          if (id == 0) _applicationScholarshipId = null;
          _applicantView = null;
          _select(id);
        },
        onSearch: () {
          onClose?.call();
          _openCommandPalette(context);
        },
        programs: programLinks,
        onProgram: (id) {
          onClose?.call();
          _openProgramApplications(id);
        },
        onAllPrograms: () {
          onClose?.call();
          _select(2);
        },
        footerItem: const WsNavItem(
          id: 5,
          label: 'Settings',
          icon: Icons.settings_outlined,
        ),
        userName: identity.name,
        userCaption: identity.roleSubtitle,
        onSignOut: () => _handleSignOut(context),
        onClose: onClose,
      ),
      body: OrgWorkspaceTransition(
        activeKey: ValueKey<int>(_selectedTab),
        child: tabs[_selectedTab],
      ),
    );

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.keyK &&
            (HardwareKeyboard.instance.isMetaPressed ||
                HardwareKeyboard.instance.isControlPressed)) {
          _openCommandPalette(context);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: PageStorage(bucket: _metricMotionBucket, child: shell),
    );
  }

  void _select(int tab) => setState(() => _selectedTab = tab);

  void _openProgramApplications(String scholarshipId) => setState(() {
    _applicantView = null;
    _applicationScholarshipId = scholarshipId.isEmpty ? null : scholarshipId;
    _selectedTab = 0;
  });
}

class _OrgCommandPaletteDialog extends ConsumerStatefulWidget {
  const _OrgCommandPaletteDialog({
    required this.onSelectTab,
    required this.onOpenNewGrant,
    required this.onSelectApplication,
  });

  final void Function(int tabIndex) onSelectTab;
  final VoidCallback onOpenNewGrant;
  final void Function(
    Application app,
    Scholarship? scholarship,
    ApplicantProfile? profile,
  )
  onSelectApplication;

  @override
  ConsumerState<_OrgCommandPaletteDialog> createState() =>
      _OrgCommandPaletteDialogState();
}

class _PaletteActionItem {
  final String title;
  final String subtitle;
  final IconData icon;
  final String? trailingBadge;
  final String section;
  final VoidCallback onSelect;

  _PaletteActionItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    this.trailingBadge,
    required this.section,
    required this.onSelect,
  });
}

class _OrgCommandPaletteDialogState
    extends ConsumerState<_OrgCommandPaletteDialog> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  String _query = '';
  int _highlightedIndex = 0;

  @override
  void dispose() {
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scholarships =
        ref.watch(providerScholarshipsProvider).valueOrNull ?? [];
    final apps = ref.watch(incomingApplicationsProvider).valueOrNull ?? [];
    final profiles =
        ref.watch(providerApplicantProfilesProvider).valueOrNull ?? {};
    final scholarshipsMap = {for (final s in scholarships) s.id: s};

    final q = _query.trim().toLowerCase();

    // 1. Navigation items
    final allNavItems = [
      (
        title: 'Incoming Applications',
        subtitle: 'Review & triage applicant dossiers',
        icon: Icons.inbox_outlined,
        action: () => widget.onSelectTab(0),
      ),
      (
        title: 'Decisioning Pool',
        subtitle: 'Deliberate & finalize grant awards',
        icon: Icons.rate_review_outlined,
        action: () => widget.onSelectTab(1),
      ),
      (
        title: 'My Scholarships',
        subtitle: 'Portfolio of endowments and criteria',
        icon: Icons.folder_special_outlined,
        action: () => widget.onSelectTab(2),
      ),
      (
        title: 'Create New Grant',
        subtitle: 'Configure new scholarship endowment',
        icon: Icons.add_circle_outline_rounded,
        action: widget.onOpenNewGrant,
      ),
      (
        title: 'Analytics & Impact',
        subtitle: 'Demographics, GWA and social mobility',
        icon: Icons.insights_outlined,
        action: () => widget.onSelectTab(3),
      ),
      (
        title: 'Disbursements',
        subtitle: 'CHED tranche payouts & liquidation ledger',
        icon: Icons.payments_outlined,
        action: () => widget.onSelectTab(4),
      ),
      (
        title: 'Settings & Profile',
        subtitle: 'Organization details & credentials',
        icon: Icons.manage_accounts_outlined,
        action: () => widget.onSelectTab(5),
      ),
      (
        title: 'Team & Reviewers',
        subtitle: 'Staff roster, evaluators & assignment quotas',
        icon: Icons.groups_outlined,
        action: () => widget.onSelectTab(6),
      ),
      (
        title: 'Organization Activity Log',
        subtitle: 'Immutable audit trail & deliberation ledger',
        icon: Icons.history_edu_outlined,
        action: () => widget.onSelectTab(7),
      ),
    ];

    final matchingNav = q.isEmpty
        ? allNavItems
        : allNavItems
              .where(
                (item) =>
                    item.title.toLowerCase().contains(q) ||
                    item.subtitle.toLowerCase().contains(q),
              )
              .toList();

    // 2. Matching Scholarships
    final matchingScholarships = q.isEmpty
        ? <Scholarship>[]
        : scholarships
              .where(
                (s) =>
                    s.title.toLowerCase().contains(q) ||
                    (s.description?.toLowerCase().contains(q) ?? false),
              )
              .take(4)
              .toList();

    // 3. Matching Applications
    final matchingApps = q.isEmpty
        ? <Application>[]
        : apps
              .where((a) {
                final p = profiles[a.userId];
                final name = p?.fullName.toLowerCase() ?? '';
                final school = p?.school?.toLowerCase() ?? '';
                final course = p?.course.toLowerCase() ?? '';
                return name.contains(q) ||
                    school.contains(q) ||
                    course.contains(q);
              })
              .take(4)
              .toList();

    // Assemble flattened action list for keyboard arrow navigation
    final flatItems = <_PaletteActionItem>[];

    // 1. Matching Applications
    for (final app in matchingApps) {
      final p = profiles[app.userId];
      final s = scholarshipsMap[app.scholarshipId];
      final name = p?.fullName.trim().isNotEmpty == true
          ? p!.fullName
          : 'Applicant';
      flatItems.add(
        _PaletteActionItem(
          title: name,
          subtitle: [
            for (final v in [p?.course, p?.school])
              if (v != null && v.trim().isNotEmpty) v.trim(),
          ].join(' • '),
          icon: Icons.person_outline_rounded,
          trailingBadge: s?.title,
          section: 'APPLICANTS',
          onSelect: () => widget.onSelectApplication(app, s, p),
        ),
      );
    }

    // 2. Matching Scholarships
    for (final s in matchingScholarships) {
      flatItems.add(
        _PaletteActionItem(
          title: s.title,
          subtitle:
              '${formatPeso(s.awardAmount.toDouble())} / scholar • ${s.slots != null ? "${s.slots} slots" : "Uncapped"}',
          icon: Icons.school_outlined,
          section: 'GRANT PROGRAMS',
          onSelect: () => widget.onSelectTab(2),
        ),
      );
    }

    // 3. Navigation / Commands
    for (final item in matchingNav) {
      flatItems.add(
        _PaletteActionItem(
          title: item.title,
          subtitle: item.subtitle,
          icon: item.icon,
          section: q.isEmpty ? 'QUICK NAVIGATION' : 'COMMANDS',
          onSelect: item.action,
        ),
      );
    }

    final safeHighlight = flatItems.isEmpty
        ? 0
        : _highlightedIndex.clamp(0, flatItems.length - 1);

    KeyEventResult handleKeyEvent(FocusNode node, KeyEvent event) {
      if (event is! KeyDownEvent) return KeyEventResult.ignored;

      if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
        if (flatItems.isNotEmpty) {
          setState(() {
            _highlightedIndex = (_highlightedIndex + 1) % flatItems.length;
          });
          return KeyEventResult.handled;
        }
      } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
        if (flatItems.isNotEmpty) {
          setState(() {
            _highlightedIndex =
                (_highlightedIndex - 1 + flatItems.length) % flatItems.length;
          });
          return KeyEventResult.handled;
        }
      } else if (event.logicalKey == LogicalKeyboardKey.enter) {
        if (flatItems.isNotEmpty && safeHighlight < flatItems.length) {
          Navigator.of(context).pop();
          flatItems[safeHighlight].onSelect();
          return KeyEventResult.handled;
        }
      }
      return KeyEventResult.ignored;
    }

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      child: Center(
        child: Focus(
          focusNode: _focusNode,
          onKeyEvent: handleKeyEvent,
          child: Container(
            width: 580,
            constraints: const BoxConstraints(maxHeight: 520),
            decoration: BoxDecoration(
              color: context.adapt(Colors.white),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: kOrgHairline),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x1A000000),
                  blurRadius: 32,
                  offset: Offset(0, 16),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Search Input Header
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: kOrgHairline)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: context.adapt(kOrgPrimary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          autofocus: true,
                          onChanged: (val) => setState(() {
                            _query = val;
                            _highlightedIndex = 0;
                          }),
                          onSubmitted: (_) {
                            if (flatItems.isNotEmpty &&
                                safeHighlight < flatItems.length) {
                              Navigator.of(context).pop();
                              flatItems[safeHighlight].onSelect();
                            }
                          },
                          style: AppTypography.style(
                            AppTextRole.input,
                            fontSize: 14,
                            height: 1.4,
                            color: context.adapt(kOrgTextPrimary),
                            letterSpacing: 0,
                          ),
                          decoration: InputDecoration(
                            hintText:
                                'Search grants, applicants, or jump to page...',
                            hintStyle: AppTypography.style(
                              AppTextRole.placeholder,
                              fontSize: 14,
                              color: context.adapt(kOrgTextMuted),
                              height: 1.4,
                              letterSpacing: 0,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      if (_query.isNotEmpty)
                        IconButton(
                          icon: Icon(
                            Icons.clear_rounded,
                            size: 16,
                            color: context.adapt(kOrgTextSecondary),
                          ),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: context.adapt(Color(0xFFF6F6F6)),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: kOrgHairline),
                        ),
                        child: Text(
                          'ESC',
                          style: AppTypography.style(
                            AppTextRole.caption,
                            fontSize: 10,
                            color: context.adapt(kOrgTextSecondary),
                            height: 1.3,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Scrollable Search Results
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (flatItems.isNotEmpty) ...[
                          Builder(
                            builder: (ctx) {
                              String? currentSection;
                              final tiles = <Widget>[];
                              for (int i = 0; i < flatItems.length; i++) {
                                final item = flatItems[i];
                                if (item.section != currentSection) {
                                  currentSection = item.section;
                                  tiles.add(
                                    _buildSectionHeader(currentSection),
                                  );
                                }
                                tiles.add(
                                  _buildResultTile(
                                    title: item.title,
                                    subtitle: item.subtitle,
                                    icon: item.icon,
                                    trailingBadge: item.trailingBadge,
                                    isSelected: safeHighlight == i,
                                    onHover: () {
                                      if (_highlightedIndex != i) {
                                        setState(() => _highlightedIndex = i);
                                      }
                                    },
                                    onTap: () {
                                      Navigator.of(context).pop();
                                      item.onSelect();
                                    },
                                  ),
                                );
                              }
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: tiles,
                              );
                            },
                          ),
                        ] else ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 36,
                              horizontal: 24,
                            ),
                            child: Center(
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.search_off_rounded,
                                    size: 36,
                                    color: context.adapt(kOrgTextSecondary),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'No results for "$_query"',
                                    style: AppTypography.style(
                                      AppTextRole.cardTitle,
                                      fontSize: 14,
                                      color: context.adapt(kOrgTextPrimary),
                                      height: 1.2,
                                      letterSpacing: -0.15,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Try searching for applicant names, grant titles, or navigation tabs.',
                                    style: AppTypography.style(
                                      AppTextRole.body,
                                      fontSize: 12,
                                      color: context.adapt(kOrgTextSecondary),
                                      height: 1.4,
                                      letterSpacing: 0,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                // Bottom Shortcut Strip
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: context.adapt(Color(0xFFF8F8F8)),
                    borderRadius: BorderRadius.vertical(
                      bottom: Radius.circular(16),
                    ),
                    border: Border(top: BorderSide(color: kOrgHairline)),
                  ),
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: context.adapt(Color(0xFFE8E8E8)),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '↑↓',
                          style: AppTypography.style(
                            AppTextRole.caption,
                            fontSize: 10,
                            color: context.adapt(kOrgTextPrimary),
                            height: 1.3,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'navigate',
                        style: AppTypography.style(
                          AppTextRole.caption,
                          fontSize: 11,
                          color: context.adapt(kOrgTextSecondary),
                          height: 1.3,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: context.adapt(Color(0xFFE8E8E8)),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '↵',
                          style: AppTypography.style(
                            AppTextRole.caption,
                            fontSize: 10,
                            color: context.adapt(kOrgTextPrimary),
                            height: 1.3,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'select',
                        style: AppTypography.style(
                          AppTextRole.caption,
                          fontSize: 11,
                          color: context.adapt(kOrgTextSecondary),
                          height: 1.3,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: context.adapt(Color(0xFFE8E8E8)),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'ESC',
                          style: AppTypography.style(
                            AppTextRole.caption,
                            fontSize: 10,
                            color: context.adapt(kOrgTextSecondary),
                            height: 1.3,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'dismiss',
                        style: AppTypography.style(
                          AppTextRole.caption,
                          fontSize: 11,
                          color: context.adapt(kOrgTextSecondary),
                          height: 1.3,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Text(
        title,
        style: AppTypography.style(
          AppTextRole.cardTitle,
          fontSize: 10.5,
          color: context.adapt(kOrgTextMuted),
          letterSpacing: 0.6,
          height: 1.3,
        ),
      ),
    );
  }

  Widget _buildResultTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
    String? trailingBadge,
    bool isSelected = false,
    VoidCallback? onHover,
  }) {
    return MouseRegion(
      onEnter: (_) => onHover?.call(),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        decoration: BoxDecoration(
          color: isSelected
              ? context.adapt(kOrgPrimary).withValues(alpha: 0.08)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          hoverColor: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? context.adapt(kOrgPrimary).withValues(alpha: 0.15)
                        : context.adapt(Color(0xFFF6F6F6)),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    icon,
                    size: 16,
                    color: isSelected ? context.adapt(kOrgPrimary) : context.adapt(kOrgTextSecondary),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppTypography.style(
                          AppTextRole.navigation,
                          fontSize: 13,
                          color: isSelected ? context.adapt(kOrgPrimary) : context.adapt(kOrgTextPrimary),
                          height: 1.2,
                          letterSpacing: -0.15,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        subtitle,
                        style: AppTypography.style(
                          AppTextRole.caption,
                          fontSize: 11.5,
                          color: context.adapt(kOrgTextSecondary),
                          height: 1.4,
                          letterSpacing: 0,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (trailingBadge != null) ...[
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 160),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: context.adapt(Color(0xFFE8E8E8)),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        trailingBadge,
                        style: AppTypography.style(
                          AppTextRole.badge,
                          fontSize: 10,
                          color: context.adapt(kOrgTextSecondary),
                          height: 1.3,
                          letterSpacing: 0,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 6),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 12,
                  color: isSelected ? context.adapt(kOrgPrimary) : context.adapt(Color(0xFFC0C9C0)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
