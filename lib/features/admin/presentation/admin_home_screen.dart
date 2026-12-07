import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/admin/screens/reports_safety_screen.dart';
import 'package:scholaris/features/provider/presentation/widgets/org_workspace_transition.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:scholaris/shared/widgets/logout_confirmation_dialog.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_analytics_tab.dart';
import 'admin_applicants_tab.dart';
import 'admin_audit_logs_tab.dart';
import 'admin_dashboard_tab.dart';
import 'admin_providers_tab.dart';
import 'admin_scholarships_tab.dart';
import 'admin_theme.dart';
import 'admin_users_tab.dart';

import 'package:scholaris/admin/screens/admin_settings_screen.dart';
import 'package:scholaris/admin/screens/admin_backup_screen.dart';
import 'package:scholaris/admin/screens/disbursements_oversight_screen.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_shell.dart';

class AdminTabIndexNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void selectTab(int index) => state = index;
}

final adminTabIndexProvider = NotifierProvider<AdminTabIndexNotifier, int>(
  AdminTabIndexNotifier.new,
);

class AdminHomeScreen extends ConsumerStatefulWidget {
  const AdminHomeScreen({
    super.key,
    this.initialTab,
    this.inspectApproved = false,
    this.initialProviderReviewId,
  });

  final int? initialTab;
  final bool inspectApproved;
  final String? initialProviderReviewId;

  @override
  ConsumerState<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends ConsumerState<AdminHomeScreen> {
  List<Widget> _buildTabs() => [
    AdminDashboardTab(
      onProviders: () => ref.read(adminTabIndexProvider.notifier).selectTab(2),
      onReports: () => ref.read(adminTabIndexProvider.notifier).selectTab(9),
    ),
    const AdminScholarshipsTab(),
    AdminProvidersTab(initialSelectedUserId: widget.initialProviderReviewId),
    AdminApplicantsTab(initialInspectApproved: widget.inspectApproved),
    const DisbursementsOversightScreen(),
    const AdminUsersTab(),
    const AdminAnalyticsTab(),
    const AdminAuditLogsTab(),
    const AdminSettingsScreen(),
    const ReportsSafetyScreen(),
    const AdminBackupScreen(),
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initialTab != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(adminTabIndexProvider.notifier).selectTab(widget.initialTab!);
      });
    }
  }

  @override
  void didUpdateWidget(AdminHomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != null &&
        widget.initialTab != oldWidget.initialTab) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(adminTabIndexProvider.notifier).selectTab(widget.initialTab!);
      });
    }
  }

  static Future<void> _handleSignOut(BuildContext context) async {
    final confirmed = await showLogoutConfirmationDialog(context);
    if (confirmed) {
      try {
        await Supabase.instance.client.auth.signOut();
      } catch (_) {}
      if (context.mounted) {
        context.go('/admin-login');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tabIndex = ref.watch(adminTabIndexProvider);
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final adminName = (profile?.fullName.trim().isNotEmpty ?? false)
        ? profile!.fullName.trim()
        : 'Super admin';

    // Super-admin console: only the destinations the platform owner needs.
    const sections = [
      WsNavSection(
        items: [
          WsNavItem(id: 0, label: 'Overview', icon: Icons.home_outlined),
          WsNavItem(
            id: 2,
            label: 'Providers',
            icon: Icons.verified_user_outlined,
          ),
          WsNavItem(id: 5, label: 'Users', icon: Icons.people_outline_rounded),
          WsNavItem(id: 1, label: 'Programs', icon: Icons.folder_outlined),
          WsNavItem(id: 3, label: 'Applications', icon: Icons.inbox_outlined),
        ],
      ),
      WsNavSection(
        title: 'Trust & money',
        items: [
          WsNavItem(id: 9, label: 'Reports & safety', icon: Icons.flag_outlined),
          WsNavItem(
            id: 4,
            label: 'Payments',
            icon: Icons.account_balance_wallet_outlined,
          ),
          WsNavItem(id: 7, label: 'Audit log', icon: Icons.history_rounded),
        ],
      ),
      WsNavSection(
        title: 'Platform',
        items: [
          WsNavItem(id: 6, label: 'Analytics', icon: Icons.bar_chart_rounded),
          WsNavItem(id: 10, label: 'Backups', icon: Icons.cloud_done_outlined),
        ],
      ),
    ];

    return Theme(
      data: workspaceTheme(Theme.of(context)).copyWith(
        cardTheme: CardThemeData(
          color: context.adapt(Colors.white),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          shadowColor: Color(0x06000000),
          shape: RoundedRectangleBorder(
            borderRadius: kAdminCardRadius,
            side: context.colors.hairline,
          ),
        ),
      ),
      child: FocusTraversalGroup(
        policy: WidgetOrderTraversalPolicy(),
        child: WsShellScaffold(
          compactTitle: 'Scholaris Admin',
          sidebarBuilder: (onClose) => WsSidebar(
            workspaceName: 'Scholaris',
            workspaceCaption: 'Platform administration',
            sections: sections,
            selectedId: tabIndex,
            onSelect: (id) {
              onClose?.call();
              ref.read(adminTabIndexProvider.notifier).selectTab(id);
            },
            footerItem: const WsNavItem(
              id: 8,
              label: 'Settings',
              icon: Icons.settings_outlined,
            ),
            userName: adminName,
            userCaption: 'Super admin',
            onSignOut: () => _handleSignOut(context),
            onClose: onClose,
          ),
          body: OrgWorkspaceTransition(
            activeKey: ValueKey<int>(tabIndex),
            // A per-tab PageStorageKey gives every tab its own scroll-offset
            // slot, so returning to a tab restores where the admin left it
            // instead of inheriting the previous tab's offset. Data still
            // reloads on revisit, as before.
            child: KeyedSubtree(
              key: PageStorageKey<String>('admin-tab-$tabIndex'),
              child: _buildTabs()[tabIndex],
            ),
          ),
        ),
      ),
    );
  }
}
