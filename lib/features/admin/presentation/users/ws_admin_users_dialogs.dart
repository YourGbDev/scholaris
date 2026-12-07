// Dialogs for the super-admin Users screen. Every dialog keeps its own busy
// state: it stays open while the write runs, shows failures inline, and only
// closes (with a neutral confirmation) once the write succeeded.
import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scholaris/core/security/captcha_challenge.dart';
import 'package:scholaris/core/security/login_lockout_service.dart';
import 'package:scholaris/features/admin/presentation/admin_users_provider.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/profile/models/student_profile.dart';
import 'package:scholaris/features/provider/models/provider_verification.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_format.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_tokens.dart';

import 'ws_admin_users_table.dart';

/// Workspace dialog scrim. Translucent black is depth, so it is shared by
/// light and dark mode (see `scholarisDarkVariant`); it matches
/// `showWsConfirm`.
const _kDialogBarrier = Color(0x40171717);

/// Human label for a stored account or verification status value.
String _statusLabel(String raw) {
  if (raw.isEmpty) return 'Not specified';
  final words = raw.replaceAll('_', ' ');
  return words[0].toUpperCase() + words.substring(1);
}

/// Shows a neutral success message once a dialog resolved with `true`.
Future<void> _then(
  BuildContext context,
  Future<bool?> dialog,
  String message,
) async {
  final ok = await dialog;
  if (ok == true && context.mounted) showWsToast(context, message);
}

Widget _error(BuildContext context, String? message) => message == null
    ? const SizedBox.shrink()
    : Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Semantics(
          liveRegion: true,
          child: Text(message, style: WsText.body(context.adapt(WsColors.red700))),
        ),
      );

Widget _labelled(BuildContext context, String label, Widget child) => Padding(
  padding: const EdgeInsets.only(bottom: 14),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: WsText.label(context.adapt(WsColors.n700))),
      const SizedBox(height: 6),
      child,
    ],
  ),
);

Widget _dropdown(BuildContext context, {
  required String value,
  required List<(String, String)> items,
  required ValueChanged<String>? onChanged,
}) => DropdownButtonFormField<String>(
  initialValue: value,
  isExpanded: true,
  style: WsText.body(context.adapt(WsColors.n900)),
  decoration: wsInputDecoration(context: context),
  items: [
    for (final (v, label) in items)
      DropdownMenuItem(
        value: v,
        child: Text(label, overflow: TextOverflow.ellipsis),
      ),
  ],
  onChanged: onChanged == null
      ? null
      : (v) {
          if (v != null) onChanged(v);
        },
);

const _roles = [
  ('student', 'Student'),
  ('provider', 'Provider'),
  ('admin', 'Admin'),
];
const _statuses = [
  ('active', 'Active'),
  ('deactivated', 'Deactivated'),
  ('suspended', 'Suspended'),
];

// ---------------------------------------------------------------------------
// Details
// ---------------------------------------------------------------------------

Future<void> showAdminUserDetails(
  BuildContext context,
  StudentProfile u,
  ProviderVerification? v, {
  required VoidCallback onEdit,
}) {
  final rows = <(String, String)>[
    ('Account ID', u.id),
    ('Email', u.email ?? 'Not specified'),
    ('Role', adminUserRoleLabel(u.role)),
    ('Account status', _statusLabel(u.status)),
    if (u.role == 'student') ...[
      ('Profile setup', u.setupComplete ? 'Completed' : 'Pending completion'),
      if (u.course.isNotEmpty) ('Course', u.course),
      if (u.school != null && u.school!.isNotEmpty) ('School', u.school!),
      ('Year level', 'Year ${u.yearLevel}'),
      ('GWA', u.gpa > 0 ? u.gpa.toStringAsFixed(2) : 'Not declared'),
      if (u.monthlyFamilyIncome != null)
        ('Monthly income', wsPeso(u.monthlyFamilyIncome!)),
    ] else if (u.role == 'provider') ...[
      ('Organization name', v?.orgName ?? 'Independent provider'),
      ('Provider type', _statusLabel(v?.providerType ?? 'individual')),
      ('Verification status', _statusLabel(v?.status ?? 'unverified')),
      if (v?.submittedAt != null) ('Submitted', wsShortDate(v!.submittedAt!)),
    ],
    if (u.region.isNotEmpty) ('Region', u.region),
    if (u.province != null && u.province!.isNotEmpty) ('Province', u.province!),
    if (u.cityMunicipality != null && u.cityMunicipality!.isNotEmpty)
      ('City / municipality', u.cityMunicipality!),
    if (u.createdAt != null) ('Registered', wsShortDate(u.createdAt!)),
  ];
  return showDialog<void>(
    context: context,
    barrierColor: _kDialogBarrier,
    builder: (dialogContext) => WsDialog(
      title: adminUserDisplayName(u, v),
      subtitle: adminUserRoleLabel(u.role),
      width: 520,
      footer: [
        WsButton(
          label: 'Edit role / status',
          onPressed: () {
            Navigator.of(dialogContext).pop();
            onEdit();
          },
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: LayoutBuilder(
                builder: (context, c) {
                  final labelText = Text(label, style: WsText.small(context.adapt(WsColors.n500)));
                  final valueText = SelectableText(
                    value,
                    style: WsText.tabular(WsText.body(context.adapt(WsColors.n900))),
                  );
                  if (c.maxWidth < 380) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [labelText, valueText],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 150, child: labelText),
                      Expanded(child: valueText),
                    ],
                  );
                },
              ),
            ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Generic confirm-with-write dialog
// ---------------------------------------------------------------------------

class _ActionDialog extends StatefulWidget {
  const _ActionDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.action,
    required this.failure,
    this.danger = false,
  });
  final String title, message, confirmLabel, failure;
  final bool danger;
  final Future<void> Function() action;

  @override
  State<_ActionDialog> createState() => _ActionDialogState();
}

class _ActionDialogState extends State<_ActionDialog> {
  bool _busy = false;
  String? _err;

  Future<void> _run() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      await widget.action();
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _err = widget.failure;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: WsDialog(
      title: widget.title,
      width: 440,
      footer: [
        WsButton(
          label: 'Cancel',
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        WsButton(
          label: widget.confirmLabel,
          variant: widget.danger
              ? WsButtonVariant.danger
              : WsButtonVariant.primary,
          busy: _busy,
          onPressed: _busy ? null : _run,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.message, style: WsText.body(context.adapt(WsColors.n600))),
          _error(context, _err),
        ],
      ),
    ),
  );
}

Future<bool?> _showAction(BuildContext context, _ActionDialog dialog) =>
    showDialog<bool>(
      context: context,
      barrierColor: _kDialogBarrier,
      builder: (_) => dialog,
    );

String _nameOrId(StudentProfile u) => u.fullName.isNotEmpty ? u.fullName : u.id;

Future<void> showAdminUnlockUser(
  BuildContext context,
  WidgetRef ref,
  StudentProfile user,
) {
  final email = (user.email != null && user.email!.isNotEmpty)
      ? user.email!
      : user.id;
  final name = user.fullName.isNotEmpty ? user.fullName : email;
  return _then(
    context,
    _showAction(
      context,
      _ActionDialog(
        title: 'Unlock account',
        message:
            'Are you sure you want to clear failed login attempts and unlock the account for $name?',
        confirmLabel: 'Unlock account',
        failure: 'Could not unlock this account. Try again.',
        action: () => LoginLockoutService.instance.unlockAccount(
          email,
          adminEmail: ref.read(currentUserIdProvider) ?? 'admin@scholaris.ph',
        ),
      ),
    ),
    'Account lockout cleared for $name.',
  );
}

Future<void> showAdminDeactivateUser(
  BuildContext context,
  WidgetRef ref,
  StudentProfile user,
) {
  final deactivate = user.status != 'deactivated';
  final verb = deactivate ? 'Deactivate' : 'Reactivate';
  return _then(
    context,
    _showAction(
      context,
      _ActionDialog(
        title: '$verb account',
        message: deactivate
            ? 'Deactivate the account for ${_nameOrId(user)}? They will lose access until it is reactivated.'
            : 'Reactivate the account for ${_nameOrId(user)}? They will regain access.',
        confirmLabel: verb,
        danger: deactivate,
        failure: 'Could not ${verb.toLowerCase()} this account. Try again.',
        action: () => deactivate
            ? ref.read(adminUsersControllerProvider).deactivateUser(user)
            : ref
                  .read(adminUsersControllerProvider)
                  .updateRoleAndStatus(
                    user: user,
                    newRole: user.role,
                    newStatus: 'active',
                  ),
      ),
    ),
    'Account ${verb.toLowerCase()}d.',
  );
}

Future<void> showAdminDeleteUser(
  BuildContext context,
  WidgetRef ref,
  StudentProfile user,
) => _then(
  context,
  _showAction(
    context,
    _ActionDialog(
      title: 'Delete account',
      message:
          'Permanently delete the account for ${_nameOrId(user)} (${user.id})? This cannot be undone and is recorded in the audit log.',
      confirmLabel: 'Delete permanently',
      danger: true,
      failure: 'Could not delete this account. Try again.',
      action: () => ref.read(adminUsersControllerProvider).deleteUser(user),
    ),
  ),
  'Account permanently deleted.',
);

// ---------------------------------------------------------------------------
// Edit role / status
// ---------------------------------------------------------------------------

Future<void> showAdminEditUser(
  BuildContext context,
  WidgetRef ref,
  StudentProfile user,
) => _then(
  context,
  showDialog<bool>(
    context: context,
    barrierColor: _kDialogBarrier,
    builder: (_) => _EditDialog(user: user, ref: ref),
  ),
  'Role and status updated.',
);

class _EditDialog extends StatefulWidget {
  const _EditDialog({required this.user, required this.ref});
  final StudentProfile user;
  final WidgetRef ref;
  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  late String _role = widget.user.role, _status = widget.user.status;
  bool _busy = false;
  String? _err;

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      await widget.ref
          .read(adminUsersControllerProvider)
          .updateRoleAndStatus(
            user: widget.user,
            newRole: _role,
            newStatus: _status,
          );
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _err = 'Could not save the changes. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: WsDialog(
      title: 'Edit role and status',
      subtitle: _nameOrId(widget.user),
      width: 440,
      footer: [
        WsButton(
          label: 'Cancel',
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        WsButton.primary(
          label: 'Save changes',
          busy: _busy,
          onPressed: _busy ? null : _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('User ID: ${widget.user.id}', style: WsText.small(context.adapt(WsColors.n500))),
          const SizedBox(height: 16),
          _labelled(context,
            'Role',
            _dropdown(context,
              value: _role,
              items: _roles,
              onChanged: _busy ? null : (v) => setState(() => _role = v),
            ),
          ),
          _labelled(context,
            'Account status',
            _dropdown(context,
              value: _status,
              items: _statuses,
              onChanged: _busy ? null : (v) => setState(() => _status = v),
            ),
          ),
          _error(context, _err),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// Create
// ---------------------------------------------------------------------------

Future<void> showAdminCreateUser(BuildContext context, WidgetRef ref) => _then(
  context,
  showDialog<bool>(
    context: context,
    barrierColor: _kDialogBarrier,
    builder: (_) => _CreateDialog(ref: ref),
  ),
  'User account created. The user must verify their email and reset their password before signing in.',
);

class _CreateDialog extends StatefulWidget {
  const _CreateDialog({required this.ref});
  final WidgetRef ref;
  @override
  State<_CreateDialog> createState() => _CreateDialogState();
}

class _CreateDialogState extends State<_CreateDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(),
      _email = TextEditingController(),
      _school = TextEditingController(),
      _course = TextEditingController();
  String _role = 'student', _status = 'active', _region = 'NCR';
  bool _busy = false;
  String? _err;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _school.dispose();
    _course.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final captcha = await acquireCaptcha(context);
      if (!mounted) return;
      if (!captcha.allowed) {
        setState(() => _busy = false);
        return;
      }
      await widget.ref
          .read(adminUsersControllerProvider)
          .createUser(
            fullName: _name.text.trim(),
            email: _email.text.trim().toLowerCase(),
            role: _role,
            status: _status,
            region: _region,
            school: _school.text.trim(),
            course: _course.text.trim(),
            captchaToken: captcha.token,
          );
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _err =
              'Account creation could not be confirmed. Please check the account before retrying.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: WsDialog(
      title: 'Add user',
      subtitle: 'Creates an account; the user sets their own password.',
      width: 480,
      footer: [
        WsButton(
          label: 'Cancel',
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        WsButton.primary(
          label: 'Create account',
          busy: _busy,
          onPressed: _busy ? null : _create,
        ),
      ],
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _labelled(context,
              'Full name',
              TextFormField(
                key: const ValueKey('create-user-name'),
                controller: _name,
                enabled: !_busy,
                style: WsText.body(context.adapt(WsColors.n900)),
                decoration: wsInputDecoration(hint: 'e.g. Maria Santos', context: context),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
              ),
            ),
            _labelled(context,
              'Email address',
              TextFormField(
                key: const ValueKey('create-user-email'),
                controller: _email,
                enabled: !_busy,
                keyboardType: TextInputType.emailAddress,
                style: WsText.body(context.adapt(WsColors.n900)),
                decoration: wsInputDecoration(hint: 'e.g. maria@example.ph', context: context),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Enter an email';
                  if (!v.contains('@') || !v.contains('.')) {
                    return 'Enter a valid email';
                  }
                  return null;
                },
              ),
            ),
            _labelled(context,
              'Role',
              _dropdown(context,
                value: _role,
                items: _roles,
                onChanged: _busy ? null : (v) => setState(() => _role = v),
              ),
            ),
            _labelled(context,
              'Initial status',
              _dropdown(context,
                value: _status,
                items: _statuses,
                onChanged: _busy ? null : (v) => setState(() => _status = v),
              ),
            ),
            _labelled(context,
              'Region',
              _dropdown(context,
                value: _region,
                items: [for (final r in kPhilippineRegions) (r, r)],
                onChanged: _busy ? null : (v) => setState(() => _region = v),
              ),
            ),
            _labelled(context,
              'School / institution (optional)',
              TextFormField(
                controller: _school,
                enabled: !_busy,
                style: WsText.body(context.adapt(WsColors.n900)),
                decoration: wsInputDecoration(hint: 'e.g. UP Diliman', context: context),
              ),
            ),
            _labelled(context,
              'Course / focus (optional)',
              TextFormField(
                controller: _course,
                enabled: !_busy,
                style: WsText.body(context.adapt(WsColors.n900)),
                decoration: wsInputDecoration(hint: 'e.g. BS Computer Science', context: context),
              ),
            ),
            _error(context, _err),
          ],
        ),
      ),
    ),
  );
}
