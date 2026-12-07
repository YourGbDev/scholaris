import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/core/security/login_lockout_service.dart';
import 'package:scholaris/features/admin/presentation/admin_users_tab.dart';
import 'package:scholaris/features/admin/presentation/admin_users_provider.dart';
import 'package:scholaris/features/admin/presentation/users/ws_admin_users_table.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/profile/repositories/profile_repository.dart';

import 'helpers/fake_profile_data_source.dart';

void main() {
  setUp(() {
    LoginLockoutService.instance.resetState();
  });

  Widget buildApp(
    FakeProfileDataSource fakeProfileDs, {
    bool failSignup = false,
  }) {
    return ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('admin-1'),
        adminSignupProvider.overrideWithValue(({
          required email,
          required fullName,
          required role,
          captchaToken,
        }) async {
          if (failSignup) throw StateError('signup failed');
          return '10000000-0000-0000-0000-000000000099';
        }),
        profileRepositoryProvider.overrideWith(
          (ref) => ProfileRepository(
            dataSource: fakeProfileDs,
            currentUserId: () => 'admin-1',
          ),
        ),
      ],
      child: const MaterialApp(home: Scaffold(body: AdminUsersTab())),
    );
  }

  FakeProfileDataSource makeSampleDataSource() {
    final ds = FakeProfileDataSource();
    ds.rows['user-1'] = {
      'id': 'user-1-uuid',
      'email': 'admin@scholaris.ph',
      'full_name': 'Admin User',
      'role': 'admin',
      'status': 'active',
      'setup_complete': true,
      'region': 'NCR',
    };
    ds.rows['user-2'] = {
      'id': 'user-2-uuid',
      'email': 'provider@org.ph',
      'full_name': 'Provider Org',
      'role': 'provider',
      'status': 'active',
      'setup_complete': true,
      'region': 'Region VII',
    };
    ds.rows['user-3'] = {
      'id': 'user-3-uuid',
      'email': 'student@up.edu.ph',
      'full_name': 'Student Applicant',
      'role': 'student',
      'status': 'active',
      'setup_complete': false,
      'region': 'Region IV-A (CALABARZON)',
    };
    return ds;
  }

  testWidgets('directory working set precedes secondary statistics', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(buildApp(makeSampleDataSource()));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Admin User')).dy,
      lessThan(tester.getTopLeft(find.text('Students set up')).dy),
    );
  });
  testWidgets('AdminUsersTab renders accounts, role filters, and search', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeProfileDs = makeSampleDataSource();

    await tester.pumpWidget(buildApp(fakeProfileDs));
    await tester.pumpAndSettle();

    // Verify header and all users rendered
    expect(find.text('Users'), findsOneWidget);
    expect(find.text('Admin User'), findsOneWidget);
    expect(find.text('Provider Org'), findsOneWidget);
    expect(find.text('Student Applicant'), findsOneWidget);
    expect(find.text('Pending setup'), findsOneWidget);

    // Filter by Providers
    await tester.tap(find.text('Providers'));
    await tester.pumpAndSettle();

    expect(find.text('Provider Org'), findsOneWidget);
    expect(find.text('Admin User'), findsNothing);
    expect(find.text('Student Applicant'), findsNothing);

    // Filter by Admins
    await tester.tap(find.text('Admins'));
    await tester.pumpAndSettle();

    expect(find.text('Admin User'), findsOneWidget);
    expect(find.text('Provider Org'), findsNothing);
  });

  testWidgets('AdminUsersTab inspect dialog displays full user attributes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeProfileDs = makeSampleDataSource();

    await tester.pumpWidget(buildApp(fakeProfileDs));
    await tester.pumpAndSettle();

    // Tap inspect on the first user
    await tester.tap(find.text('Admin User'));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(WsDialog),
        matching: find.text('Account ID'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(WsDialog),
        matching: find.text('user-1-uuid'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(WsDialog),
        matching: find.text('admin@scholaris.ph'),
      ),
      findsOneWidget,
    );
    expect(find.text('NCR'), findsOneWidget);
    // Stored status values read as sentence-case labels, not raw enums.
    expect(
      find.descendant(
        of: find.byType(WsDialog),
        matching: find.text('Active'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(WsDialog),
        matching: find.text('active'),
      ),
      findsNothing,
    );
    expect(find.text('Edit role / status'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    expect(find.byType(WsDialog), findsNothing);
  });

  testWidgets(
    'AdminUsersTab creates a new user account with audit event logging',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeProfileDs = makeSampleDataSource();

      await tester.pumpWidget(buildApp(fakeProfileDs));
      await tester.pumpAndSettle();

      // Tap Provision Identity button
      await tester.tap(find.text('Add user'));
      await tester.pumpAndSettle();

      expect(find.text('Create account'), findsOneWidget);

      // Fill form
      await tester.enterText(
        find.byKey(const ValueKey('create-user-name')),
        'Elena Santos',
      );
      await tester.enterText(
        find.byKey(const ValueKey('create-user-email')),
        'elena@scholaris.ph',
      );

      // Tap Create Account button
      await tester.tap(find.widgetWithText(WsButton, 'Create account'));
      await tester.pumpAndSettle();

      // Verify user was created in data source
      expect(find.text('Elena Santos'), findsOneWidget);

      // Verify audit log was recorded
      final logs = LoginLockoutService.instance.inMemoryAuditLogs;
      expect(
        logs.any(
          (l) => l['action'] == 'user_created' && l['target_type'] == 'user',
        ),
        isTrue,
      );
    },
  );

  testWidgets(
    'a failed signup cannot create a simulated user or show success',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fakeProfileDs = makeSampleDataSource();
      await tester.pumpWidget(buildApp(fakeProfileDs, failSignup: true));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add user'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('create-user-name')),
        'Test Person',
      );
      await tester.enterText(
        find.byKey(const ValueKey('create-user-email')),
        'person@example.test',
      );
      await tester.tap(find.widgetWithText(WsButton, 'Create account'));
      await tester.pumpAndSettle();
      expect(fakeProfileDs.rows.length, 3);
      expect(find.text('User account created successfully.'), findsNothing);
      expect(find.textContaining('could not be confirmed'), findsOneWidget);
    },
  );

  testWidgets('AdminUsersTab edits role and status with audit event logging', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeProfileDs = makeSampleDataSource();

    await tester.pumpWidget(buildApp(fakeProfileDs));
    await tester.pumpAndSettle();

    // Open popup menu on first user
    await tester.tap(find.byTooltip('User actions').first);
    await tester.pumpAndSettle();

    // Tap Edit Role / Status
    await tester.tap(find.text('Edit role / status'));
    await tester.pumpAndSettle();

    expect(find.text('Edit role and status'), findsOneWidget);

    // Save changes
    await tester.tap(find.widgetWithText(WsButton, 'Save changes'));
    await tester.pumpAndSettle();

    // Verify audit log recorded
    final logs = LoginLockoutService.instance.inMemoryAuditLogs;
    expect(logs.any((l) => l['action'] == 'role_and_status_updated'), isTrue);
  });

  testWidgets('AdminUsersTab deactivates user with audit event logging', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeProfileDs = makeSampleDataSource();

    await tester.pumpWidget(buildApp(fakeProfileDs));
    await tester.pumpAndSettle();

    // Open popup menu on student
    await tester.tap(find.byTooltip('User actions').at(2));
    await tester.pumpAndSettle();

    // Tap Deactivate Account
    await tester.tap(find.text('Deactivate account'));
    await tester.pumpAndSettle();

    expect(find.text('Deactivate account'), findsWidgets);

    // Confirm
    await tester.tap(find.widgetWithText(WsButton, 'Deactivate'));
    await tester.pumpAndSettle();

    // Verify status badge changed to Deactivated
    expect(
      find.descendant(
        of: find.byType(AdminUsersTable),
        matching: find.text('Deactivated'),
      ),
      findsOneWidget,
    );

    // Verify audit log
    final logs = LoginLockoutService.instance.inMemoryAuditLogs;
    expect(logs.any((l) => l['action'] == 'user_deactivated'), isTrue);
  });

  testWidgets('AdminUsersTab deletes user with audit event logging', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeProfileDs = makeSampleDataSource();

    await tester.pumpWidget(buildApp(fakeProfileDs));
    await tester.pumpAndSettle();

    // Open popup menu on student
    await tester.tap(find.byTooltip('User actions').at(2));
    await tester.pumpAndSettle();

    // Tap Delete Account
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Permanently delete the account'),
      findsOneWidget,
    );

    // Confirm Delete
    await tester.tap(find.widgetWithText(WsButton, 'Delete permanently'));
    await tester.pumpAndSettle();

    // Verify Student Applicant is deleted
    expect(find.text('Student Applicant'), findsNothing);

    // Verify audit log
    final logs = LoginLockoutService.instance.inMemoryAuditLogs;
    expect(logs.any((l) => l['action'] == 'user_deleted'), isTrue);
  });

  testWidgets(
    'AdminUsersTab renders fluid card feed on mobile viewport (< 768px)',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeProfileDs = makeSampleDataSource();

      await tester.pumpWidget(buildApp(fakeProfileDs));
      await tester.pumpAndSettle();

      expect(find.text('Users'), findsOneWidget);
      expect(find.text('Admin User'), findsOneWidget);
      expect(find.text('Provider Org'), findsOneWidget);
      expect(find.text('Student Applicant'), findsOneWidget);
    },
  );

  testWidgets(
    'AdminUsersTab displays locked badge and unlocks user with authoritative audit logging',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Simulate 3 failed login attempts for student@up.edu.ph
      LoginLockoutService.instance.recordFailedAttempt('student@up.edu.ph');
      LoginLockoutService.instance.recordFailedAttempt('student@up.edu.ph');
      final lockout = LoginLockoutService.instance.recordFailedAttempt(
        'student@up.edu.ph',
      );
      expect(lockout.isLocked, isTrue);
      expect(
        LoginLockoutService.instance.isAccountLocked('student@up.edu.ph'),
        isTrue,
      );

      final fakeProfileDs = makeSampleDataSource();
      await tester.pumpWidget(buildApp(fakeProfileDs));
      await tester.pumpAndSettle();

      // Verify Locked badge is displayed
      expect(find.text('Locked (3+ failed logins)'), findsOneWidget);

      // Open popup menu on student user (3rd user)
      await tester.tap(find.byTooltip('User actions').at(2));
      await tester.pumpAndSettle();

      // Tap Unlock Account menu item
      await tester.tap(find.text('Unlock account'));
      await tester.pumpAndSettle();

      // Verify confirmation dialog
      expect(
        find.textContaining(
          'Are you sure you want to clear failed login attempts and unlock',
        ),
        findsOneWidget,
      );

      // Confirm unlock
      await tester.tap(find.widgetWithText(WsButton, 'Unlock account'));
      await tester.pumpAndSettle();

      // Verify SnackBar notice
      expect(
        find.textContaining('Account lockout cleared for'),
        findsOneWidget,
      );

      // Verify account is now unlocked
      expect(
        LoginLockoutService.instance.isAccountLocked('student@up.edu.ph'),
        isFalse,
      );

      // Verify authoritative audit trail recorded event
      final logs = LoginLockoutService.instance.inMemoryAuditLogs;
      expect(
        logs.any(
          (l) =>
              l['action'] == 'ADMIN_USER_UNLOCKED' &&
              l['target_id'] == 'student@up.edu.ph',
        ),
        isTrue,
      );
    },
  );
}
