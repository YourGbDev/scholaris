
import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'individual_support_tab.dart';
// lib/features/provider/presentation/individual/individual_provider_shell.dart
//
// Responsive workspace for individual providers.
// Desktop sidebar and compact four-destination navigation share a
// shared navigation destinations and interruptible content transitions.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:scholaris/shared/widgets/logout_confirmation_dialog.dart';

import '../org/org_provider_theme.dart';
import '../widgets/provider_verification_banner.dart';
import '../widgets/org_workspace_transition.dart';
import '../../providers/provider_sub_role_provider.dart';
import 'individual_applications_tab.dart';
import 'individual_grant_tab.dart';
import 'individual_settings_tab.dart';
import '../../../../core/auth/landing_redirect.dart';
import '../../../../shared/widgets/mascot_pose_view.dart'
    show getMascotGreetingAssetPath;
import '../../../applications/models/application.dart';
import '../../../applications/providers/applications_provider.dart';
import '../../../profile/providers/profile_setup_provider.dart';
import '../../providers/provider_scholarships_provider.dart';
import '../../intelligence/applicant_view.dart';
import '../workspace/ws_intelligence.dart';
import '../workspace/ws_overview.dart';
import '../workspace/ws_shell.dart';
import '../workspace/ws_tokens.dart';

class IndividualProviderShell extends ConsumerStatefulWidget {
  const IndividualProviderShell({super.key, this.initialIndex = 3});

  final int initialIndex;

  @override
  ConsumerState<IndividualProviderShell> createState() =>
      _IndividualProviderShellState();
}

class _IndividualProviderShellState
    extends ConsumerState<IndividualProviderShell> {
  late int _currentIndex;
  bool _showAwaitingReview = false;

  /// Applicant list view asked for in the Intelligence tab.
  ApplicantView? _applicantView;
  final _motionBucket = PageStorageBucket();

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
  }

  static const _tabs = <Widget>[
    IndividualApplicationsTab(),
    IndividualGrantTab(),
    IndividualSettingsTab(),
  ];

  @override
  Widget build(BuildContext context) => Theme(
    data: workspaceTheme(Theme.of(context)),
    child: Builder(builder: _buildWorkspace),
  );

  Widget _buildWorkspace(BuildContext context) {
    final identity = ref.watch(providerSubRoleProvider);
    final gender = ref.watch(currentProfileProvider).valueOrNull?.gender;
    final apps = ref.watch(incomingApplicationsProvider).valueOrNull ?? const [];
    final scholarships =
        ref.watch(providerScholarshipsProvider).valueOrNull ?? const [];
    final pending = apps.where((a) => a.status.isPending && a.status != ApplicationStatus.draft).length;

    final content = switch (_currentIndex) {
      3 => WsOverview(
        individual: true,
        mascotAsset: getMascotGreetingAssetPath(gender: gender),
        onApplications: () => _go(0),
        onPrograms: () => _go(1),
        onProgram: (_) => _go(1),
        onFunding: () => _go(4),
      ),
      4 => const IndividualSupportTab(),
      0 => IndividualApplicationsTab(
        key: ValueKey('apps-$_showAwaitingReview-$_applicantView'),
        initialAwaitingReview: _showAwaitingReview,
        initialView: _applicantView,
      ),
      5 => WsIntelligencePage(
        organization: false,
        onOrganize: (view) => setState(() {
          _showAwaitingReview = false;
          _applicantView = view;
          _currentIndex = 0;
        }),
      ),
      _ => _tabs[_currentIndex],
    };

    return PageStorage(
      bucket: _motionBucket,
      child: WsShellScaffold(
        compactTitle: switch (_currentIndex) {
          3 => 'Home',
          1 => 'Programs',
          0 => 'Applications',
          4 => 'Budget & support',
          5 => 'Intelligence',
          _ => 'Profile & settings',
        },
        banner: const ProviderVerificationBanner(),
        sidebarBuilder: (onClose) => WsSidebar(
          workspaceName: identity.name,
          workspaceCaption: 'Individual provider',
          sections: [
            WsNavSection(
              items: [
                const WsNavItem(id: 3, label: 'Home', icon: Icons.home_outlined),
                const WsNavItem(id: 1, label: 'Programs', icon: Icons.folder_outlined),
                WsNavItem(
                  id: 0,
                  label: 'Applications',
                  icon: Icons.inbox_outlined,
                  badge: pending,
                ),
                const WsNavItem(
                  id: 4,
                  label: 'Budget & support',
                  icon: Icons.account_balance_wallet_outlined,
                ),
                const WsNavItem(
                  id: 5,
                  label: 'Intelligence',
                  icon: Icons.auto_awesome_outlined,
                ),
              ],
            ),
          ],
          selectedId: _currentIndex,
          onSelect: (id) {
            onClose?.call();
            _go(id);
          },
          programs: [
            for (final (i, s) in scholarships.where((s) => s.isActive).indexed)
              WsProgramLink(
                id: s.id,
                label: s.title,
                color: context.adapt(WsColors.programDots[i % WsColors.programDots.length]),
                trailing: '${apps.where((a) => a.scholarshipId == s.id).length}',
              ),
          ],
          onProgram: (_) {
            onClose?.call();
            _go(1);
          },
          onAllPrograms: () {
            onClose?.call();
            _go(1);
          },
          footerItem: const WsNavItem(
            id: 2,
            label: 'Profile & settings',
            icon: Icons.settings_outlined,
          ),
          userName: identity.name,
          userCaption: 'Individual provider',
          onSignOut: () async {
            final confirmed = await showLogoutConfirmationDialog(context);
            if (confirmed) await handleProviderSignOut();
          },
          onClose: onClose,
        ),
        body: OrgWorkspaceTransition(
          activeKey: ValueKey<int>(_currentIndex),
          child: content,
        ),
      ),
    );
  }

  void _go(int index) => setState(() {
    _showAwaitingReview = false;
    _applicantView = null;
    _currentIndex = index;
  });
}
