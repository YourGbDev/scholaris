// Table for the super-admin Users screen: avatar + identity, role, status,
// affiliation, joined date and a trailing action menu. Collapses to stacked
// rows on narrow widths.
import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:scholaris/core/security/login_lockout_service.dart';
import 'package:scholaris/features/profile/models/student_profile.dart';
import 'package:scholaris/features/provider/models/provider_verification.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_format.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_tokens.dart';

String adminUserDisplayName(StudentProfile u, ProviderVerification? v) =>
    u.fullName.isNotEmpty ? u.fullName : (v?.orgName ?? u.email ?? 'Unnamed user');

String adminUserRoleLabel(String role) => switch (role) {
  'admin' => 'Admin',
  'provider' => 'Provider',
  _ => 'Student',
};

/// Status badge content for a user (label + tone).
({String label, WsTone tone}) adminUserStatus(
  StudentProfile u,
  ProviderVerification? v,
) {
  if (LoginLockoutService.instance.isAccountLocked(u.email ?? '')) {
    return (label: 'Locked (3+ Failed Logins)', tone: WsTone.warning);
  }
  if (u.status == 'deactivated') {
    return (label: 'Deactivated', tone: WsTone.danger);
  }
  if (u.status == 'suspended') {
    return (label: 'Suspended', tone: WsTone.danger);
  }
  if (u.role == 'provider') {
    return switch (v?.status) {
      'approved' => (label: 'Approved', tone: WsTone.success),
      'rejected' => (label: 'Rejected', tone: WsTone.danger),
      'changes_requested' => (label: 'Changes requested', tone: WsTone.info),
      _ => (label: 'Pending review', tone: WsTone.warning),
    };
  }
  if (u.role == 'student') {
    return u.setupComplete
        ? (label: 'Active', tone: WsTone.success)
        : (label: 'Pending setup', tone: WsTone.warning);
  }
  return (label: 'Active', tone: WsTone.success);
}

/// Two-line affiliation (course / organization, then school / type and region).
(String, String) adminUserAffiliation(
  StudentProfile u,
  ProviderVerification? v,
) {
  if (u.role == 'student') {
    return (
      u.course.isNotEmpty ? u.course : 'No course declared',
      [
        if (u.school != null && u.school!.isNotEmpty) u.school!,
        if (u.region.isNotEmpty) u.region,
      ].join(' · '),
    );
  }
  if (u.role == 'provider') {
    final org = v?.orgName;
    final primary = (org != null && org.isNotEmpty)
        ? org
        : (u.school != null && u.school!.isNotEmpty)
        ? u.school!
        : 'Independent provider';
    final type = v?.providerType ?? 'individual';
    return (
      primary,
      [
        type[0].toUpperCase() + type.substring(1),
        if (u.region.isNotEmpty) u.region,
      ].join(' · '),
    );
  }
  return ('Platform administrator', '');
}

enum AdminUserAction { view, edit, unlock, toggle, delete }

class AdminUsersTable extends StatelessWidget {
  const AdminUsersTable({
    super.key,
    required this.users,
    required this.verifications,
    required this.onAction,
  });

  final List<StudentProfile> users;
  final Map<String, ProviderVerification> verifications;
  final void Function(AdminUserAction action, StudentProfile user) onAction;

  static const _roleW = 90.0, _statusW = 190.0, _joinedW = 96.0, _menuW = 36.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final wide =
          c.maxWidth >= 760 &&
          MediaQuery.textScalerOf(context).scale(14) < 1.5 * 14;
      return WsList(
        header: wide
            ? Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                child: Row(
                  children: [
                    Expanded(flex: 4, child: Text('User', style: WsText.label(context.adapt(WsColors.n500)))),
                    const SizedBox(width: 16),
                    SizedBox(
                      width: _roleW,
                      child: Text('Role', style: WsText.label(context.adapt(WsColors.n500))),
                    ),
                    const SizedBox(width: 16),
                    SizedBox(
                      width: _statusW,
                      child: Text('Status', style: WsText.label(context.adapt(WsColors.n500))),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 3,
                      child: Text('Affiliation', style: WsText.label(context.adapt(WsColors.n500))),
                    ),
                    const SizedBox(width: 16),
                    SizedBox(
                      width: _joinedW,
                      child: Text('Joined', style: WsText.label(context.adapt(WsColors.n500))),
                    ),
                    const SizedBox(width: _menuW),
                  ],
                ),
              )
            : null,
        children: [
          for (final u in users)
            _UserRow(
              user: u,
              verification: verifications[u.id],
              wide: wide,
              onAction: onAction,
            ),
        ],
      );
    },
  );
}

class _UserRow extends StatelessWidget {
  const _UserRow({
    required this.user,
    required this.verification,
    required this.wide,
    required this.onAction,
  });
  final StudentProfile user;
  final ProviderVerification? verification;
  final bool wide;
  final void Function(AdminUserAction, StudentProfile) onAction;

  @override
  Widget build(BuildContext context) {
    final u = user, v = verification;
    final name = adminUserDisplayName(u, v);
    final status = adminUserStatus(u, v);
    final (aff1, aff2) = adminUserAffiliation(u, v);
    final locked = LoginLockoutService.instance.isAccountLocked(u.email ?? '');
    final joined = u.createdAt == null ? '—' : wsShortDate(u.createdAt!);

    final identity = Row(
      children: [
        WsAvatar(name: name, size: 32),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: WsText.rowTitle(context.adapt(WsColors.n900)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                u.email ??
                    'ID: ${u.id.length >= 10 ? u.id.substring(0, 10) : u.id}…',
                style: WsText.small(context.adapt(WsColors.n500)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
    final role = Align(
      alignment: Alignment.centerLeft,
      child: WsBadge(adminUserRoleLabel(u.role), dot: false),
    );
    final statusBadge = Align(
      alignment: Alignment.centerLeft,
      child: WsBadge(status.label, tone: status.tone),
    );
    final affiliation = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          aff1,
          style: WsText.body(context.adapt(WsColors.n900)),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        if (aff2.isNotEmpty)
          Text(
            aff2,
            style: WsText.small(context.adapt(WsColors.n500)),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
      ],
    );
    final menu = _Menu(
      user: u,
      locked: locked,
      onAction: (a) => onAction(a, u),
    );

    return WsRow(
      onTap: () => onAction(AdminUserAction.view, u),
      semanticLabel: 'View details for $name',
      child: wide
          ? Row(
              children: [
                Expanded(flex: 4, child: identity),
                const SizedBox(width: 16),
                SizedBox(width: AdminUsersTable._roleW, child: role),
                const SizedBox(width: 16),
                SizedBox(width: AdminUsersTable._statusW, child: statusBadge),
                const SizedBox(width: 16),
                Expanded(flex: 3, child: affiliation),
                const SizedBox(width: 16),
                SizedBox(
                  width: AdminUsersTable._joinedW,
                  child: Text(joined, style: WsText.tabular(WsText.body(context.adapt(WsColors.n700)))),
                ),
                SizedBox(width: AdminUsersTable._menuW, child: menu),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: identity),
                    menu,
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    WsBadge(adminUserRoleLabel(u.role), dot: false),
                    WsBadge(status.label, tone: status.tone),
                    Text(
                      aff2.isEmpty ? aff1 : '$aff1 · $aff2',
                      style: WsText.small(context.adapt(WsColors.n500)),
                    ),
                    if (u.createdAt != null)
                      Text(
                        'Joined $joined',
                        style: WsText.tabular(WsText.small(context.adapt(WsColors.n500))),
                      ),
                  ],
                ),
              ],
            ),
    );
  }
}

class _Menu extends StatelessWidget {
  const _Menu({
    required this.user,
    required this.locked,
    required this.onAction,
  });
  final StudentProfile user;
  final bool locked;
  final ValueChanged<AdminUserAction> onAction;

  PopupMenuItem<AdminUserAction> _item(
    BuildContext context,
    AdminUserAction a,
    String label, {
    bool danger = false,
  }) => PopupMenuItem(
    value: a,
    height: 36,
    child: Text(
      label,
      style: WsText.body(danger ? context.adapt(WsColors.red700) : context.adapt(WsColors.n800)),
    ),
  );

  @override
  Widget build(BuildContext context) => PopupMenuButton<AdminUserAction>(
    tooltip: 'User actions',
    padding: EdgeInsets.zero,
    color: context.adapt(Colors.white),
    surfaceTintColor: Colors.transparent,
    elevation: 3,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: BorderSide(color: context.adapt(WsColors.n200)),
    ),
    onSelected: onAction,
    itemBuilder: (_) => [
      _item(context, AdminUserAction.view, 'View details'),
      _item(context, AdminUserAction.edit, 'Edit role / status'),
      if (locked) _item(context, AdminUserAction.unlock, 'Unlock account'),
      _item(
        context,
        AdminUserAction.toggle,
        user.status == 'deactivated'
            ? 'Reactivate account'
            : 'Deactivate account',
        danger: user.status != 'deactivated',
      ),
      _item(context, AdminUserAction.delete, 'Delete account', danger: true),
    ],
    child: SizedBox(
      width: 32,
      height: 32,
      child: Icon(Icons.more_horiz_rounded, size: 18, color: context.adapt(WsColors.n500)),
    ),
  );
}
