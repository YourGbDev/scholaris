// Organization Settings screen. The layout now lives in the shared provider
// workspace kit (workspace/ws_settings*.dart); this wrapper keeps the class
// name and constructor that the organization shell constructs.

import 'package:flutter/material.dart';

import '../workspace/ws_settings.dart';

class OrgSettingsTab extends StatelessWidget {
  const OrgSettingsTab({super.key});

  @override
  Widget build(BuildContext context) => const WsSettings();
}
