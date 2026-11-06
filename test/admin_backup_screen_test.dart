import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:scholaris/admin/screens/admin_backup_screen.dart';
import 'package:scholaris/core/security/login_lockout_service.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    LoginLockoutService.instance.resetState();
  });

  Widget createHarness() {
    return const ProviderScope(
      child: MaterialApp(
        home: AdminBackupScreen(),
      ),
    );
  }

  testWidgets('AdminBackupScreen renders honest header, automated schedule card, and genuine archives list', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(createHarness());
    await tester.pumpAndSettle();

    expect(find.text('Backups'), findsOneWidget);
    expect(find.text('Automated schedule'), findsOneWidget);
    expect(find.text('AES-256-GCM'), findsOneWidget);
    expect(find.text('Recovery verification'), findsOneWidget);
    expect(find.text('Isolated restore test'), findsOneWidget);
    expect(find.text('Backup archives'), findsOneWidget);
    expect(find.textContaining('scholaris-20261031T180002310505Z.scb'), findsOneWidget);
    expect(find.textContaining('scholaris-20261029T140248455668Z.scb'), findsOneWidget);
    expect(find.text('Recovery verified'), findsOneWidget);

    // Operational internals must not leak into the UI.
    for (final internal in ['yqwbarzxpduzmtrxnrbm', 'pg_restore', 'powershell', '161', '167', '127.0.0.1', 'C:\Users']) {
      expect(find.textContaining(internal), findsNothing, reason: internal);
    }
  });

  testWidgets('Backup details dialog explains the pipeline and records audit event', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(createHarness());
    await tester.pumpAndSettle();

    final triggerButton = find.text('How backups run');
    await tester.ensureVisible(triggerButton);
    await tester.tap(triggerButton);
    await tester.pumpAndSettle();

    // Verify advisory dialog
    expect(find.textContaining('Backups cannot be started from this console'), findsOneWidget);
    expect(find.textContaining('operations runbook'), findsOneWidget);
    expect(find.textContaining('powershell'), findsNothing);

    // Dismiss
    await tester.tap(find.text('Understood'));
    await tester.pumpAndSettle();

    final auditLogs = LoginLockoutService.instance.inMemoryAuditLogs;
    expect(auditLogs.any((l) => l['action'] == 'ADMIN_DATABASE_BACKUP_STATUS_INSPECTED'), isTrue);
  });

  testWidgets('Restore guard dialog enforces production protection and records audit event', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(createHarness());
    await tester.pumpAndSettle();

    final recoveryGuardButton = find.text('Restore guard').first;
    await tester.ensureVisible(recoveryGuardButton);
    await tester.tap(recoveryGuardButton);
    await tester.pumpAndSettle();

    expect(find.textContaining('Restoring over live data is disabled'), findsOneWidget);
    expect(find.textContaining('Restore steps are in the operations runbook'), findsOneWidget);
    expect(find.textContaining('pg_restore'), findsNothing);

    // Dismiss
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    final auditLogs = LoginLockoutService.instance.inMemoryAuditLogs;
    expect(auditLogs.any((l) => l['action'] == 'ADMIN_DATABASE_RECOVERY_INSPECTED'), isTrue);
  });
}
