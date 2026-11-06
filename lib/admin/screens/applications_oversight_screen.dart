// lib/admin/screens/applications_oversight_screen.dart
//
// Super-admin Applications screen: a thin wrapper over the split
// implementation in applications/ (record + providers, view, table, side
// panel, award dialog). The model, providers and StatusBadge stay exported
// from here for existing importers.

import 'package:flutter/material.dart';

import 'applications/applications_view.dart';

export 'applications/application_record.dart';
export 'applications/application_status.dart' show StatusBadge;

class ApplicationsOversightScreen extends StatelessWidget {
  const ApplicationsOversightScreen({
    super.key,
    this.initialInspectApproved = false,
  });

  final bool initialInspectApproved;

  @override
  Widget build(BuildContext context) =>
      ApplicationsView(initialInspectApproved: initialInspectApproved);
}
