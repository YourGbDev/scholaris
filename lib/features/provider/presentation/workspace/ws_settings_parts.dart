// Settings building blocks: labeled fields, grouped panels, and the
// verification, notification, account and danger-zone sections.

import 'package:scholaris/shared/theme/scholaris_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/provider_type_provider.dart';
import 'ws_components.dart';
import 'ws_format.dart';
import 'ws_tokens.dart';

/// Panel that holds a group of settings fields or rows.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, required this.children, this.padding = 20});
  final List<Widget> children;
  final double padding;

  @override
  Widget build(BuildContext context) => Container(
    decoration: wsPanel(context: context),
    padding: EdgeInsets.all(padding),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

/// Label above a 36px input with the shared neutral edge.
class SettingsField extends StatelessWidget {
  const SettingsField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.enabled = true,
    this.readOnly = false,
    this.maxLines = 1,
    this.trailing,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final bool enabled;
  final bool readOnly;
  final int maxLines;
  final Widget? trailing;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final locked = !enabled || readOnly;
    final base = wsInputDecoration(hint: hint, context: context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: WsText.label(context.adapt(WsColors.n700)))),
            ?trailing,
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          enabled: enabled,
          readOnly: readOnly,
          maxLines: maxLines,
          minLines: maxLines,
          onChanged: onChanged,
          cursorColor: context.adapt(WsColors.n900),
          style: WsText.body(locked ? context.adapt(WsColors.n600) : context.adapt(WsColors.n900)),
          decoration: base.copyWith(
            fillColor: locked ? context.adapt(WsColors.n50) : context.adapt(Colors.white),
            disabledBorder: base.enabledBorder,
          ),
        ),
      ],
    );
  }
}

/// Two fields side by side on wide panels, stacked on narrow ones.
class SettingsPair extends StatelessWidget {
  const SettingsPair(this.a, this.b, {super.key});
  final Widget a;
  final Widget b;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      if (c.maxWidth < 480) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [a, const SizedBox(height: 16), b],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: a),
          const SizedBox(width: 16),
          Expanded(child: b),
        ],
      );
    },
  );
}

/// Label / value row inside a [WsList].
class SettingsInfoRow extends StatelessWidget {
  const SettingsInfoRow({
    super.key,
    required this.title,
    required this.body,
    this.trailing,
  });
  final String title;
  final String body;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: WsText.rowTitle(context.adapt(WsColors.n900))),
        const SizedBox(height: 2),
        Text(body, style: WsText.small(context.adapt(WsColors.n500))),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: LayoutBuilder(
        builder: (context, c) {
          final stacked =
              c.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 560;
          if (trailing == null) return text;
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                text,
                const SizedBox(height: 10),
                Align(alignment: Alignment.centerLeft, child: trailing!),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: text),
              const SizedBox(width: 16),
              Flexible(child: trailing!),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Verification
// ---------------------------------------------------------------------------

class SettingsVerification extends StatelessWidget {
  const SettingsVerification({super.key, required this.programTotal});
  final int programTotal;

  @override
  Widget build(BuildContext context) => WsList(
    children: [
      const SettingsInfoRow(
        title: 'Organization verification',
        body:
            'Registration and accreditation documents cannot be uploaded in this workspace yet.',
        trailing: WsBadge('Not recorded', tone: WsTone.muted),
      ),
      const SettingsInfoRow(
        title: 'Registered headquarters',
        body: 'Address unlisted. Update it in the organization profile.',
        trailing: WsBadge('Not specified', tone: WsTone.muted, dot: false),
      ),
      SettingsInfoRow(
        title: 'Program award amounts',
        body:
            'Sum of listed program award amounts. This is not a fund balance or payment history.',
        trailing: Text(
          wsPeso(programTotal),
          style: WsText.tabular(WsText.rowTitle(context.adapt(WsColors.n900))),
        ),
      ),
    ],
  );
}

// ---------------------------------------------------------------------------
// Notifications (read-only until the backend supports preferences)
// ---------------------------------------------------------------------------

class SettingsNotifications extends StatelessWidget {
  const SettingsNotifications({
    super.key,
    required this.alertGwa,
    required this.weeklyDigest,
    required this.duplicateLrn,
    required this.smsReminders,
  });
  final bool alertGwa;
  final bool weeklyDigest;
  final bool duplicateLrn;
  final bool smsReminders;

  @override
  Widget build(BuildContext context) {
    Widget toggle(String title, String body, bool value) => SettingsInfoRow(
      title: title,
      body: body,
      trailing: Switch(
        value: value,
        onChanged: null,
        activeTrackColor: context.adapt(WsColors.brand600),
        activeThumbColor: context.adapt(Colors.white),
        inactiveTrackColor: context.adapt(WsColors.n200),
        inactiveThumbColor: context.adapt(Colors.white),
      ),
    );
    return WsList(
      children: [
        const SettingsInfoRow(
          title: 'Grant notification & intake preferences',
          body: 'Notification preferences are not available yet.',
          trailing: WsBadge('Not available', tone: WsTone.muted, dot: false),
        ),
        toggle(
          'Instant qualified applicant alert (GWA ≤ 1.50)',
          'Triggers immediate email routing when candidate meets highest academic tier threshold.',
          alertGwa,
        ),
        toggle(
          'Weekly applicant digest & funnel report',
          'Comprehensive analytical summary dispatched every Monday at 8:00 AM PST.',
          weeklyDigest,
        ),
        toggle(
          'Automated duplicate LRN / DepEd ID alert',
          'Cross-checks applicant Learner Reference Number against multi-grant active registries.',
          duplicateLrn,
        ),
        toggle(
          'SMS clearance reminders for disbursement batches',
          'Send urgent cellular push alerts to authorized signatory phone for time-sensitive clearances.',
          smsReminders,
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Account: view mode and support
// ---------------------------------------------------------------------------

class SettingsAccount extends ConsumerWidget {
  const SettingsAccount({super.key, required this.onContactSupport});
  final VoidCallback onContactSupport;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeType = ref.watch(activeProviderTypeProvider);
    return WsList(
      children: [
        SettingsInfoRow(
          title: 'Provider view mode',
          body: 'Switch console interface mode for testing workflows.',
          trailing: WsSegmented<String>(
            value: activeType,
            onChanged: (v) => setProviderType(ref, v),
            segments: const [
              WsSegment('organization', 'Institutional org'),
              WsSegment('individual', 'Benefactor mode'),
            ],
          ),
        ),
        SettingsInfoRow(
          title: 'Institutional desk',
          body: 'support@scholaris.ph',
          trailing: WsButton(
            label: 'Contact support',
            small: true,
            icon: Icons.support_agent_rounded,
            onPressed: onContactSupport,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Danger zone
// ---------------------------------------------------------------------------

class SettingsDangerZone extends StatelessWidget {
  const SettingsDangerZone({super.key, required this.onSignOut});
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: context.adapt(Colors.white),
      borderRadius: BorderRadius.circular(WsRadius.panel),
      border: Border.all(color: context.adapt(WsColors.red200)),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsInfoRow(
          title: 'Sign out of all active consoles',
          body: 'Ends this session and returns to the Scholaris landing page.',
          trailing: WsButton(
            label: 'Sign out',
            icon: Icons.logout_rounded,
            small: true,
            onPressed: onSignOut,
          ),
        ),
        Divider(height: 1, color: context.adapt(WsColors.n100)),
        const SettingsInfoRow(
          title: 'Archive organization account',
          body:
              'Archiving pauses all active intake cycles, revokes open public application URLs and freezes pending payment authorizations. Awarded scholar dossiers remain archived under regulatory retention standards. Account archiving is unavailable.',
          trailing: WsButton(
            label: 'Archive account',
            variant: WsButtonVariant.danger,
            small: true,
            onPressed: null,
          ),
        ),
      ],
    ),
  );
}
