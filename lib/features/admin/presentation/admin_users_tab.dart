// Super-admin Users screen. The implementation lives in users/; this widget
// keeps the public class name the admin shell constructs.
import 'package:flutter/material.dart';

import 'users/ws_admin_users_page.dart';

class AdminUsersTab extends StatelessWidget {
  const AdminUsersTab({super.key});

  @override
  Widget build(BuildContext context) => const WsAdminUsersPage();
}
