// lib/admin/screens/admin_settings_screen.dart
//
// Admin Console: Settings.
// Honest placeholder: no platform_settings table is provisioned yet, so every
// control is shown disabled and marked "Planned". Nothing here saves, so no
// save buttons are shown. When settings are provisioned, each section should
// get its own Save button (busy state + toast).

import 'package:flutter/material.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_appearance.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_tokens.dart';
import 'package:scholaris/shared/theme/scholaris_colors.dart';

class AdminSettingsScreen extends StatelessWidget {
  const AdminSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return WsPage(
      maxWidth: 880,
      children: [
        const WsPageHeader(
          title: 'Settings',
          subtitle: 'Platform configuration',
        ),
        const SizedBox(height: WsSpace.x6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: context.adapt(WsColors.n50),
            borderRadius: BorderRadius.circular(WsRadius.panel),
            border: Border.all(color: context.adapt(WsColors.n200)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: context.adapt(WsColors.n500),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Settings configuration will be available once the '
                  'platform_settings table is provisioned. These controls are '
                  'planned for v2 and cannot be changed yet.',
                  style: WsText.small(context.adapt(WsColors.n600)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: WsSpace.x8),
        const WsAppearanceSetting(),
        const SizedBox(height: WsSpace.x8),
        const _Group(
          title: 'Platform',
          rows: [
            _SettingRow.toggle('Registration open / closed'),
            _SettingRow.toggle('Maintenance mode'),
            _SettingRow.value('Maximum applications per student'),
          ],
        ),
        const _Group(
          title: 'Applications',
          rows: [
            _SettingRow.value('Application review period (days)'),
            _SettingRow.toggle('Auto-close expired applications'),
            _SettingRow.toggle('Require GPA verification'),
          ],
        ),
        const _Group(
          title: 'Notifications',
          rows: [
            _SettingRow.toggle('Email notifications'),
            _SettingRow.toggle('SMS alerts'),
            _SettingRow.value('Digest frequency'),
          ],
        ),
        const _Group(
          title: 'Security',
          rows: [
            _SettingRow.value('Session timeout'),
            _SettingRow.toggle('Two-factor authentication'),
            _SettingRow.value('Audit log retention (days)'),
          ],
          last: true,
        ),
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.title, required this.rows, this.last = false});
  final String title;
  final List<_SettingRow> rows;
  final bool last;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: last ? 0 : WsSpace.x8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WsSectionHeader(title: title),
        WsList(children: rows),
      ],
    ),
  );
}

class _SettingRow extends StatelessWidget {
  const _SettingRow.toggle(this.title) : isToggle = true;
  const _SettingRow.value(this.title) : isToggle = false;

  final String title;
  final bool isToggle;

  @override
  Widget build(BuildContext context) => WsRow(
    child: Row(
      children: [
        Expanded(
          child: Wrap(
            spacing: WsSpace.x3,
            runSpacing: WsSpace.x1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(title, style: WsText.rowTitle(context.adapt(WsColors.n500))),
              const WsBadge('Planned', tone: WsTone.muted, dot: false),
            ],
          ),
        ),
        const SizedBox(width: WsSpace.x3),
        if (isToggle)
          Semantics(
            label: '$title, not available yet',
            child: const Switch(value: false, onChanged: null),
          )
        else
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: context.adapt(WsColors.n50),
              borderRadius: BorderRadius.circular(WsRadius.control),
              border: Border.all(color: context.adapt(WsColors.n200)),
            ),
            child: Text('—', style: WsText.label(context.adapt(WsColors.n400))),
          ),
      ],
    ),
  );
}
