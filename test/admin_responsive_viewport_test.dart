import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/admin/screens/audit_trail_screen.dart';
import 'package:scholaris/features/admin/presentation/admin_audit_logs_provider.dart';
import 'package:scholaris/features/admin/presentation/admin_home_screen.dart';
import 'package:scholaris/features/admin/repositories/admin_audit_log_repository.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/applications/repositories/application_repository.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/profile/repositories/profile_repository.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_shell.dart';
import 'package:scholaris/features/scholarships/repositories/scholarship_repository.dart';

import 'helpers/fake_application_data_source.dart';
import 'helpers/fake_profile_data_source.dart';
import 'helpers/fake_scholarship_data_source.dart';

class _FakeAuditLogDataSource implements AuditLogDataSource {
  @override
  Future<List<Map<String, dynamic>>> fetchAuditLogs() async => [
        {
          'id': 'log-viewport-1',
          'action': 'user_created',
          'target_type': 'user',
          'target_id': 'usr-viewport-1',
          'actor_email': 'admin@scholaris.ph',
          'actor_role': 'admin',
          'details': {'test': true},
          'created_at': '2026-09-19T12:00:00Z',
        },
        {
          'id': 'log-viewport-2',
          'action': 'role_and_status_updated',
          'target_type': 'user',
          'target_id': 'usr-viewport-2',
          'actor_email': 'admin@scholaris.ph',
          'actor_role': 'admin',
          'details': {'test': true},
          'created_at': '2026-09-19T13:00:00Z',
        },
      ];
}

Finder navItem(String label) =>
    find.descendant(of: find.byType(WsSidebar), matching: find.text(label));

void main() {
  Widget buildAdminApp() {
    final fakeProfileDs = FakeProfileDataSource();
    fakeProfileDs.rows['user-vp-1'] = {
      'id': 'user-vp-1',
      'email': 'admin@scholaris.ph',
      'full_name': 'Admin Viewport Test',
      'role': 'admin',
      'status': 'active',
      'setup_complete': true,
      'region': 'NCR',
    };
    fakeProfileDs.rows['user-vp-2'] = {
      'id': 'user-vp-2',
      'email': 'student@scholaris.ph',
      'full_name': 'Student Viewport Test',
      'role': 'student',
      'status': 'active',
      'setup_complete': false,
      'region': 'Region VII',
    };

    final sampleAuditEntries = [
      AuditLogEntry(
        id: 'log-viewport-1',
        action: 'user_created',
        targetType: 'user',
        targetId: 'usr-viewport-1',
        actorId: 'adm-001',
        actorEmail: 'admin@scholaris.ph',
        actorRole: 'admin',
        details: const {'test': true},
        ipAddress: '192.168.1.1',
        createdAt: DateTime.parse('2026-09-19T12:00:00Z'),
      ),
      AuditLogEntry(
        id: 'log-viewport-2',
        action: 'role_and_status_updated',
        targetType: 'user',
        targetId: 'usr-viewport-2',
        actorId: 'adm-001',
        actorEmail: 'admin@scholaris.ph',
        actorRole: 'admin',
        details: const {'test': true},
        ipAddress: '192.168.1.2',
        createdAt: DateTime.parse('2026-09-19T13:00:00Z'),
      ),
    ];

    return ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('admin-1'),
        profileRepositoryProvider.overrideWith(
          (ref) => ProfileRepository(
            dataSource: fakeProfileDs,
            currentUserId: () => 'admin-1',
          ),
        ),
        adminAuditLogRepositoryProvider.overrideWithValue(
          AdminAuditLogRepository(dataSource: _FakeAuditLogDataSource()),
        ),
        auditTrailLogsProvider.overrideWith(
          (ref) => Future.value(sampleAuditEntries),
        ),
        scholarshipRepositoryProvider.overrideWith(
          (ref) => ScholarshipRepository(
            dataSource: FakeScholarshipDataSource([]),
          ),
        ),
        applicationRepositoryProvider.overrideWith(
          (ref) => ApplicationRepository(
            dataSource: FakeApplicationDataSource(),
            currentUserId: () => 'admin-1',
          ),
        ),
      ],
      child: const MaterialApp(
        home: AdminHomeScreen(),
      ),
    );
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Open menu'));
    await tester.pumpAndSettle();
  }

  Finder inDrawer(String label) =>
      find.descendant(of: find.byType(Drawer), matching: find.text(label));

  /// Shared walk for the two phone widths: drawer navigation, the user feed,
  /// the create / inspect / edit dialogs and the audit event detail.
  Future<void> exercisePhoneWorkspace(WidgetTester tester) async {
    // Compact shell: app bar + menu button, no persistent sidebar.
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.byTooltip('Open menu'), findsOneWidget);
    expect(find.text('Scholaris Admin'), findsOneWidget);
    expect(find.byType(WsSidebar), findsNothing);

    await openMenu(tester);
    expect(find.byType(Drawer), findsOneWidget);
    for (final label in const ['Overview', 'Users', 'Audit log']) {
      expect(inDrawer(label), findsOneWidget, reason: label);
    }
    expect(find.byTooltip('Sign out'), findsOneWidget);

    await tester.tap(inDrawer('Users'));
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsNothing);

    // Users render as stacked rows on a phone.
    expect(
      find.textContaining('accounts across students, providers and admins'),
      findsOneWidget,
    );
    expect(find.text('Admin Viewport Test'), findsOneWidget);

    // Create account dialog (exercises the role and region fields).
    await tester.tap(find.text('Add user'));
    await tester.pumpAndSettle();
    expect(find.byType(WsDialog), findsOneWidget);
    expect(find.text('Create account'), findsWidgets);
    await tester.tap(find.widgetWithText(WsButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(WsDialog), findsNothing);

    // Inspect a user.
    await tester.tap(find.text('Admin Viewport Test'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(WsDialog),
        matching: find.text('Account ID'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(WsDialog), findsNothing);

    // Edit role and status through the row menu.
    await tester.tap(find.byTooltip('User actions').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit role / status'));
    await tester.pumpAndSettle();
    expect(find.text('Edit role and status'), findsOneWidget);
    await tester.tap(find.widgetWithText(WsButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(WsDialog), findsNothing);

    // Audit log through the drawer.
    await openMenu(tester);
    await tester.tap(inDrawer('Audit log'));
    await tester.pumpAndSettle();
    expect(find.text('Audit log'), findsWidgets);
    expect(find.text('User created'), findsOneWidget);
    await tester.tap(find.text('User created'));
    await tester.pumpAndSettle();
    expect(find.text('Event ID'), findsOneWidget);
    expect(find.text('Event details'), findsOneWidget);
  }

  group('Admin Responsive Viewport Tests', () {
    testWidgets(
      '360x800 narrow mobile renders AppBar drawer trigger, stacked rows, and all dialogs without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(buildAdminApp());
        await tester.pumpAndSettle();
        await exercisePhoneWorkspace(tester);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '440x956 standard mobile renders Drawer, stacked rows, and dialogs without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(440, 956);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(buildAdminApp());
        await tester.pumpAndSettle();
        await exercisePhoneWorkspace(tester);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '1280x800 desktop renders persistent sidebar, wide user table, and inspection dialogs without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(buildAdminApp());
        await tester.pumpAndSettle();

        // Desktop has no AppBar and no Drawer; the sidebar is persistent.
        expect(find.byType(AppBar), findsNothing);
        expect(find.byType(Drawer), findsNothing);
        expect(find.byType(WsSidebar), findsOneWidget);
        expect(find.text('Platform administration'), findsOneWidget);
        expect(find.text('Trust & money'), findsOneWidget);
        expect(find.text('Platform'), findsOneWidget);
        expect(find.byTooltip('Sign out'), findsOneWidget);

        await tester.tap(navItem('Users'));
        await tester.pumpAndSettle();

        // Wide table headers are present.
        for (final header in const [
          'User',
          'Role',
          'Status',
          'Affiliation',
          'Joined',
        ]) {
          expect(find.text(header), findsWidgets, reason: header);
        }

        // Inspect a user from the wide table.
        await tester.tap(find.text('Admin Viewport Test'));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(WsDialog),
            matching: find.text('Account ID'),
          ),
          findsOneWidget,
        );
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();

        // Audit log: wide entries and event detail.
        await tester.tap(navItem('Audit log'));
        await tester.pumpAndSettle();
        expect(find.text('Audit log'), findsWidgets);
        expect(find.text('User created'), findsOneWidget);
        expect(find.text('Role and status updated'), findsOneWidget);

        await tester.tap(find.text('User created'));
        await tester.pumpAndSettle();
        expect(find.text('Event ID'), findsOneWidget);
        expect(find.text('Event details'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
