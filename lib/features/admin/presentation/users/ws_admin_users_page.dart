// Super-admin Users screen: role + status filters, search, a paged table and
// the row actions. All data and writes go through the existing providers.
import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scholaris/features/admin/presentation/admin_users_provider.dart';
import 'package:scholaris/features/profile/models/student_profile.dart';
import 'package:scholaris/features/provider/models/provider_verification.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_format.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_tokens.dart';
import 'package:scholaris/features/provider/providers/provider_verification_provider.dart';

import 'ws_admin_users_dialogs.dart';
import 'ws_admin_users_table.dart';

const _pageSize = 25;

class WsAdminUsersPage extends ConsumerStatefulWidget {
  const WsAdminUsersPage({super.key});

  @override
  ConsumerState<WsAdminUsersPage> createState() => _WsAdminUsersPageState();
}

class _WsAdminUsersPageState extends ConsumerState<WsAdminUsersPage> {
  late final TextEditingController _search = TextEditingController(
    text: ref.read(adminUserSearchQueryProvider),
  );
  String _region = 'all';
  String _status = 'all';
  int _page = 0;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _exportCsv(
    List<StudentProfile> list,
    Map<String, ProviderVerification> verifMap,
  ) {
    String q(Object? s) => '"${'$s'.replaceAll('"', '""')}"';
    final buffer = StringBuffer()
      ..writeln(
        'ID,Full Name,Email,Role,Account Status,Verification / Setup Status,Region,School,Course,GPA',
      );
    for (final u in list) {
      final v = verifMap[u.id];
      final verifStatus = u.role == 'provider'
          ? (v?.status ?? 'unverified')
          : (u.setupComplete ? 'complete' : 'pending');
      buffer.writeln(
        [
          u.id,
          u.fullName,
          u.email ?? '',
          u.role,
          u.status,
          verifStatus,
          u.region,
          u.school ?? '',
          u.course,
          u.gpa,
        ].map(q).join(','),
      );
    }
    Clipboard.setData(ClipboardData(text: buffer.toString()));
    showWsToast(
      context,
      'Copied ${wsPlural(list.length, 'user record')} to the clipboard as CSV.',
    );
  }

  void _onAction(AdminUserAction action, StudentProfile u, ProviderVerification? v) {
    switch (action) {
      case AdminUserAction.view:
        showAdminUserDetails(
          context,
          u,
          v,
          onEdit: () => showAdminEditUser(context, ref, u),
        );
      case AdminUserAction.edit:
        showAdminEditUser(context, ref, u);
      case AdminUserAction.unlock:
        showAdminUnlockUser(context, ref, u).then((_) {
          if (mounted) setState(() {});
        });
      case AdminUserAction.toggle:
        showAdminDeactivateUser(context, ref, u);
      case AdminUserAction.delete:
        showAdminDeleteUser(context, ref, u);
    }
  }

  List<StudentProfile> _filter(
    List<StudentProfile> users,
    Map<String, ProviderVerification> verifMap,
    String query,
    String role,
  ) {
    var out = users;
    if (query.isNotEmpty) {
      final q = query.toLowerCase();
      out = out.where((u) {
        return u.fullName.toLowerCase().contains(q) ||
            (u.email ?? '').toLowerCase().contains(q) ||
            u.id.toLowerCase().contains(q) ||
            (u.school ?? '').toLowerCase().contains(q) ||
            u.course.toLowerCase().contains(q) ||
            (verifMap[u.id]?.orgName ?? '').toLowerCase().contains(q);
      }).toList();
    }
    if (role != 'all') out = out.where((u) => u.role == role).toList();
    if (_region != 'all') out = out.where((u) => u.region == _region).toList();
    if (_status == 'deactivated') {
      out = out.where((u) => u.status == 'deactivated').toList();
    } else if (_status == 'active') {
      out = out.where((u) {
        if (u.status == 'deactivated') return false;
        if (u.role == 'student') return u.setupComplete;
        if (u.role == 'provider') return verifMap[u.id]?.status == 'approved';
        return true;
      }).toList();
    } else if (_status == 'pending') {
      out = out.where((u) {
        if (u.status == 'deactivated') return false;
        if (u.role == 'student') return !u.setupComplete;
        if (u.role == 'provider') return verifMap[u.id]?.status == 'pending';
        return false;
      }).toList();
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final usersAsync = ref.watch(adminUsersProvider);
    final verifications =
        ref.watch(adminProviderVerificationsProvider).valueOrNull ??
        const <ProviderVerification>[];
    final query = ref.watch(adminUserSearchQueryProvider);
    final role = ref.watch(adminUserRoleFilterProvider);
    final verifMap = {for (final v in verifications) v.userId: v};

    final users = usersAsync.valueOrNull ?? const <StudentProfile>[];
    final students = users.where((u) => u.role == 'student').toList();
    final providers = users.where((u) => u.role == 'provider').length;
    final admins = users.where((u) => u.role == 'admin').length;
    final loaded = usersAsync.hasValue;

    void setRole(String r) {
      ref.read(adminUserRoleFilterProvider.notifier).state = r;
      setState(() => _page = 0);
    }

    final header = WsPageHeader(
      title: 'Users',
      subtitle: loaded
          ? '${wsPlural(users.length, 'account')} across students, providers and admins.'
          : 'Accounts across students, providers and admins.',
      actions: [
        WsButton(
          label: 'Export CSV',
          icon: Icons.ios_share_rounded,
          onPressed: loaded
              ? () => _exportCsv(_filter(users, verifMap, query, role), verifMap)
              : null,
        ),
        WsButton.primary(
          label: 'Add user',
          icon: Icons.person_add_alt_1_rounded,
          onPressed: () => showAdminCreateUser(context, ref),
        ),
      ],
    );

    final filters = Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        WsSegmented<String>(
          segments: [
            WsSegment('student', 'Students', count: loaded ? students.length : null),
            WsSegment('provider', 'Providers', count: loaded ? providers : null),
            WsSegment('admin', 'Admins', count: loaded ? admins : null),
            WsSegment('all', 'All', count: loaded ? users.length : null),
          ],
          value: role,
          onChanged: setRole,
        ),
        WsSegmented<String>(
          segments: const [
            WsSegment('all', 'Any status'),
            WsSegment('active', 'Active'),
            WsSegment('pending', 'Pending'),
            WsSegment('deactivated', 'Deactivated'),
          ],
          value: _status,
          onChanged: (s) => setState(() {
            _status = s;
            _page = 0;
          }),
        ),
        SizedBox(
          width: 200,
          child: DropdownButtonFormField<String>(
            key: const ValueKey('users-region-filter'),
            initialValue: _region,
            isExpanded: true,
            style: WsText.body(context.adapt(WsColors.n900)),
            decoration: wsInputDecoration(context: context),
            items: [
              const DropdownMenuItem(value: 'all', child: Text('All regions')),
              for (final r in kPhilippineRegions)
                DropdownMenuItem(
                  value: r,
                  child: Text(r, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (r) => setState(() {
              _region = r ?? 'all';
              _page = 0;
            }),
          ),
        ),
        WsSearchField(
          controller: _search,
          hint: 'Search name, email, school or ID',
          width: 280,
          onChanged: (v) {
            ref.read(adminUserSearchQueryProvider.notifier).state = v.trim();
            setState(() => _page = 0);
          },
        ),
      ],
    );

    Widget body() {
      if (usersAsync.isLoading && !loaded) return const WsLoadingRows(count: 6);
      if (usersAsync.hasError && !loaded) {
        return WsError(
          message: 'Could not load the user directory. Try again.',
          onRetry: () {
            ref.invalidate(adminUsersProvider);
            ref.invalidate(adminProviderVerificationsProvider);
          },
        );
      }
      final filtered = _filter(users, verifMap, query, role);
      if (filtered.isEmpty) {
        return Container(
          decoration: wsPanel(context: context),
          child: WsEmpty(
            icon: Icons.group_outlined,
            title: 'No users match these filters',
            message: 'Try another role, status, region or search.',
          ),
        );
      }
      final pages = (filtered.length / _pageSize).ceil();
      final page = _page.clamp(0, pages - 1);
      final start = page * _pageSize;
      final end = (start + _pageSize).clamp(0, filtered.length);
      final slice = filtered.sublist(start, end);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AdminUsersTable(
            users: slice,
            verifications: verifMap,
            onAction: (a, u) => _onAction(a, u, verifMap[u.id]),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  pages == 1
                      ? wsPlural(filtered.length, 'user')
                      : 'Showing ${start + 1}–$end of ${filtered.length}',
                  style: WsText.tabular(WsText.small(context.adapt(WsColors.n500))),
                ),
              ),
              if (pages > 1) ...[
                WsButton(
                  label: 'Previous',
                  small: true,
                  onPressed: page > 0
                      ? () => setState(() => _page = page - 1)
                      : null,
                ),
                const SizedBox(width: 8),
                WsButton(
                  label: 'Next',
                  small: true,
                  onPressed: page < pages - 1
                      ? () => setState(() => _page = page + 1)
                      : null,
                ),
              ],
            ],
          ),
        ],
      );
    }

    final setupDone = students.where((u) => u.setupComplete).length;
    return WsPage(
      children: [
        header,
        const SizedBox(height: WsSpace.x6),
        filters,
        const SizedBox(height: WsSpace.x5),
        body(),
        if (loaded) ...[
          const SizedBox(height: WsSpace.x10),
          const WsSectionHeader(title: 'Summary'),
          WsMetricStrip(
            metrics: [
              WsMetric(
                label: 'Students set up',
                value: '$setupDone of ${students.length}',
              ),
              WsMetric(
                label: 'Providers approved',
                value:
                    '${verifications.where((v) => v.status == 'approved').length}',
              ),
              WsMetric(
                label: 'Providers pending review',
                value:
                    '${verifications.where((v) => v.status == 'pending').length}',
              ),
            ],
          ),
        ],
      ],
    );
  }
}
