// Workspace Appearance setting (System / Light / Dark), shared by the
// organization, individual provider and admin settings pages.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:scholaris/shared/theme/appearance_provider.dart';
import 'package:scholaris/shared/theme/scholaris_colors.dart';

import 'ws_components.dart';
import 'ws_tokens.dart';

class WsAppearanceSetting extends ConsumerWidget {
  const WsAppearanceSetting({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(darkModeAvailableProvider)) return const SizedBox.shrink();
    final mode = ref.watch(appearanceModeProvider);
    return Column(
      key: const ValueKey('ws-appearance'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const WsSectionHeader(title: 'Appearance'),
        Align(
          alignment: Alignment.centerLeft,
          child: WsSegmented<ThemeMode>(
            value: mode,
            onChanged: (value) =>
                ref.read(appearanceModeProvider.notifier).select(value),
            segments: const [
              WsSegment(ThemeMode.system, 'System'),
              WsSegment(ThemeMode.light, 'Light'),
              WsSegment(ThemeMode.dark, 'Dark'),
            ],
          ),
        ),
        const SizedBox(height: WsSpace.x2),
        Text(
          'System matches your device setting. Saved on this device.',
          style: WsText.small(context.adapt(WsColors.n500)),
        ),
      ],
    );
  }
}
