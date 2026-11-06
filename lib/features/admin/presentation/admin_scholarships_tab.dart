// lib/features/admin/presentation/admin_scholarships_tab.dart
//
// Super-admin Programs tab: a thin wrapper over the split implementation in
// programs/ (view, table, dialogs, insights).

import 'package:flutter/material.dart';

import 'programs/programs_view.dart';

class AdminScholarshipsTab extends StatelessWidget {
  const AdminScholarshipsTab({super.key});

  @override
  Widget build(BuildContext context) => const AdminProgramsView();
}
