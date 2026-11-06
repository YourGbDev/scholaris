// Organization Funding screen. The layout now lives in the shared provider
// workspace kit (workspace/ws_funding*.dart); this wrapper keeps the class
// name and constructor that the organization shell constructs.

import 'package:flutter/material.dart';

import '../workspace/ws_funding.dart';

class OrgDisbursementsTab extends StatelessWidget {
  const OrgDisbursementsTab({super.key});

  @override
  Widget build(BuildContext context) => const WsFunding();
}
