import 'package:scholaris/features/provider/presentation/workspace/ws_components.dart';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scholaris/admin/screens/applications_oversight_screen.dart';
import 'package:scholaris/admin/screens/audit_trail_screen.dart';
import 'package:scholaris/admin/screens/platform_overview_screen.dart';
import 'package:scholaris/admin/screens/reports_analytics_screen.dart';
import 'package:scholaris/features/admin/presentation/admin_home_screen.dart';
import 'package:scholaris/features/admin/presentation/admin_scholarships_provider.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/features/applications/repositories/application_repository.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/provider/presentation/workspace/ws_shell.dart';
import 'package:scholaris/features/profile/repositories/profile_repository.dart';
import 'package:scholaris/features/provider/data/provider_verification_repository.dart';
import 'package:scholaris/features/provider/models/provider_verification.dart';
import 'package:scholaris/features/provider/providers/provider_verification_provider.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/features/scholarships/repositories/scholarship_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'helpers/fake_application_data_source.dart';
import 'helpers/fake_profile_data_source.dart';
import 'helpers/fake_scholarship_data_source.dart';

class FakeProviderVerificationRepository
    extends ProviderVerificationRepository {
  FakeProviderVerificationRepository({List<ProviderVerification>? initial})
    : _items =
          initial ??
          [
            const ProviderVerification(
              userId: 'prov-1',
              providerType: 'organization',
              orgName: 'DOST-SEI',
              status: 'pending',
              repEmail: 'contact@sei.dost.gov.ph',
              regNumber: 'SEC-12345',
              repName: 'Dr. Josette Biyo',
              repPosition: 'Director',
              secCertPath: 'prov-1/sec_reg.pdf',
              bir2303Path: 'prov-1/bir_2303.pdf',
            ),
          ],
      super(
        client: SupabaseClient(
          'https://mock.supabase.co',
          'dummy-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  final List<ProviderVerification> _items;
  List<ProviderVerification> get items => List.unmodifiable(_items);

  @override
  Future<List<ProviderVerification>> fetchAllVerifications() async =>
      List.unmodifiable(_items);

  @override
  Future<ProviderVerification?> fetchVerificationForUser(String userId) async {
    return _items.where((v) => v.userId == userId).firstOrNull;
  }

  @override
  Future<ProviderVerification> submitVerification(
    ProviderVerification verification,
  ) async {
    _items.removeWhere((v) => v.userId == verification.userId);
    _items.add(verification);
    return verification;
  }

  @override
  Future<ProviderVerification> updateVerificationStatus({
    required String userId,
    required String status,
    required String adminId,
    String? expectedStatus,
    String? reviewNote,
  }) async {
    final index = _items.indexWhere((v) => v.userId == userId);
    if (index != -1) {
      _items[index] = _items[index].copyWith(
        status: status,
        reviewedBy: adminId,
        reviewedAt: DateTime.now(),
        reviewNote: reviewNote,
      );
      return _items[index];
    }
    return ProviderVerification(
      userId: userId,
      providerType: 'individual',
      status: status,
      reviewedBy: adminId,
      reviewNote: reviewNote,
    );
  }

  @override
  Future<ProviderVerification> reviewVerification({
    required String userId,
    required String status,
    String? expectedStatus,
    String? reviewNote,
  }) async {
    return updateVerificationStatus(
      userId: userId,
      status: status,
      adminId: 'admin-1',
      expectedStatus: expectedStatus,
      reviewNote: reviewNote,
    );
  }

  @override
  Future<String> getSignedUrl(
    String storagePath, {
    int expiresIn = 3600,
  }) async => 'https://example.com/signed/$storagePath';

  @override
  Future<String> uploadDocument({
    required String userId,
    required String docType,
    required Uint8List bytes,
    required String fileName,
  }) async => '$userId/$fileName';
}

/// 1280x800 logical pixels at DPR 1 so the persistent desktop sidebar shows
/// (setSurfaceSize keeps the default 3x pixel ratio and would pick the drawer).
void useDesktopViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// A destination in the persistent sidebar (labels such as 'Applications' also
/// appear as metric labels on the overview).
Finder navItem(String label) =>
    find.descendant(of: find.byType(WsSidebar), matching: find.text(label));

void main() {
  Widget buildApp({int? initialTab, FakeProviderVerificationRepository? verifications}) {
    return ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('admin-1'),
        scholarshipRepositoryProvider.overrideWith(
          (ref) => ScholarshipRepository(
            dataSource: FakeScholarshipDataSource([
              {
                ...FakeScholarshipDataSource.defaultRows.first,
                'id': 'sch-0001',
                'title': 'Test Science Grant',
                'provider': 'DOST-SEI',
                'is_active': true,
              },
            ]),
          ),
        ),
        adminScholarshipsProvider.overrideWith(
          (ref) async => [
            Scholarship.fromJson({
              ...FakeScholarshipDataSource.defaultRows.first,
              'id': 'sch-0001',
              'title': 'Test Science Grant',
              'provider': 'DOST-SEI',
              'is_active': true,
            }),
          ],
        ),
        applicationRepositoryProvider.overrideWith(
          (ref) => ApplicationRepository(
            dataSource: FakeApplicationDataSource(),
            currentUserId: () => 'admin-1',
          ),
        ),
        profileRepositoryProvider.overrideWith(
          (ref) => ProfileRepository(
            dataSource: FakeProfileDataSource(),
            currentUserId: () => 'admin-1',
          ),
        ),
        providerVerificationRepositoryProvider.overrideWithValue(
          verifications ?? FakeProviderVerificationRepository(),
        ),
        platformOverviewDataProvider.overrideWith(
          (ref) => const PlatformOverviewData(
            registeredUsers: 120,
            activeScholarships: 5,
            totalScholarshipValue: 500000,
            applications: 42,
            providerVerifications: 3,
            auditEvents: 15,
            loginAttempts: 8,
            bookmarks: 25,
          ),
        ),
        adminApplicationsProvider.overrideWith(
          (ref) => Future.value([
            ApplicationRecord(
              id: 'app-1',
              userId: 'user-1',
              scholarshipId: 'sch-1',
              status: 'submitted',
              notes: null,
              appliedAt: DateTime(2026, 1, 1),
              updatedAt: DateTime(2026, 1, 2),
              applicantName: 'Juan Dela Cruz',
              scholarshipTitle: 'Test Science Grant',
            ),
          ]),
        ),
        reportsAnalyticsDataProvider.overrideWith(
          (ref) => Future.value(
            const ReportsAnalyticsData(
              applicationStatusCounts: {
                'submitted': 5,
                'under_review': 3,
                'approved': 2,
              },
              profileRoleCounts: {'student': 100, 'provider': 10, 'admin': 2},
              totalScholarshipValue: 250000.0,
              scholarshipCount: 5,
              recentAuditLogs: [],
            ),
          ),
        ),
        auditTrailLogsProvider.overrideWith((ref) => Future.value([])),
      ],
      child: MaterialApp(home: AdminHomeScreen(initialTab: initialTab)),
    );
  }

  group('AdminHomeScreen', () {
    testWidgets('renders the admin workspace identity and Sign out button', (
      tester,
    ) async {
      useDesktopViewport(tester);
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(find.text('Platform administration'), findsOneWidget);
      expect(find.text('Super admin'), findsWidgets);
      expect(find.byTooltip('Sign out'), findsOneWidget);
    });

    testWidgets('renders every super-admin navigation destination', (tester) async {
      useDesktopViewport(tester);
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      for (final label in const [
        'Overview',
        'Providers',
        'Users',
        'Programs',
        'Applications',
        'Reports & safety',
        'Payments',
        'Audit log',
        'Analytics',
        'Backups',
        'Settings',
      ]) {
        expect(navItem(label), findsOneWidget, reason: label);
      }
    });

    testWidgets('overview tab displays metrics and pipeline sections', (
      tester,
    ) async {
      useDesktopViewport(tester);
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(find.text('Platform totals'), findsOneWidget);
      expect(find.text('Registered users'), findsOneWidget);
      expect(find.text('Listed scholarships'), findsOneWidget);
      expect(find.text('Needs attention'), findsOneWidget);
    });

    testWidgets(
      'switching to Scholarships tab renders catalog with search and chips',
      (tester) async {
        useDesktopViewport(tester);
        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tester.tap(navItem('Programs'));
        await tester.pumpAndSettle();

        expect(find.text('Export CSV'), findsOneWidget);
        expect(find.text('Test Science Grant'), findsOneWidget);
        expect(find.text('DOST-SEI'), findsOneWidget);
        expect(find.text('Catalog breakdown'), findsOneWidget);
        expect(find.text('PostgreSQL Real-Time Connected'), findsNothing);
        expect(find.text('Regional Distribution Verified'), findsNothing);
        expect(find.text('100% Verified DB'), findsNothing);
      },
    );

    testWidgets('switching to Providers tab renders verification queue', (
      tester,
    ) async {
      useDesktopViewport(tester);
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      await tester.tap(navItem('Providers'));
      await tester.pumpAndSettle();

      expect(find.text('Providers'), findsWidgets);
      expect(find.text('DOST-SEI'), findsOneWidget);
    });

    testWidgets('switching to Applicants tab renders student directory', (
      tester,
    ) async {
      useDesktopViewport(tester);
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      await tester.tap(navItem('Applications'));
      await tester.pumpAndSettle();

      expect(find.textContaining('student application'), findsOneWidget);
    });

    testWidgets('switching to Users tab renders user management', (
      tester,
    ) async {
      useDesktopViewport(tester);
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      await tester.tap(navItem('Users'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('accounts across students, providers and admins'),
        findsOneWidget,
      );
      expect(find.text('Add user'), findsOneWidget);
    });

    testWidgets('switching to Analytics tab renders platform analytics', (
      tester,
    ) async {
      useDesktopViewport(tester);
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      await tester.tap(navItem('Analytics'));
      await tester.pumpAndSettle();

      expect(find.descendant(of: find.byType(WsPageHeader), matching: find.text('Analytics')), findsOneWidget);
    });

    testWidgets('switching to Audit Logs tab renders system audit ledger', (
      tester,
    ) async {
      useDesktopViewport(tester);
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      await tester.tap(navItem('Audit log'));
      await tester.pumpAndSettle();

      expect(find.text('Audit log'), findsWidgets);
    });

    testWidgets('initialTab 2 lands directly on Providers for demo rehearsal', (
      tester,
    ) async {
      useDesktopViewport(tester);
      await tester.pumpWidget(buildApp(initialTab: 2));
      await tester.pumpAndSettle();

      expect(find.text('Providers'), findsWidgets);
      expect(find.text('DOST-SEI'), findsOneWidget);
    });

    testWidgets('initialTab 9 lands directly on Reports and safety for demo rehearsal', (
      tester,
    ) async {
      useDesktopViewport(tester);
      await tester.pumpWidget(buildApp(initialTab: 9));
      await tester.pumpAndSettle();

      expect(find.text('Reports & safety'), findsWidgets);
    });

    testWidgets(
      'tapping Review provider shows accreditation dialog and close dismisses dialog',
      (tester) async {
        useDesktopViewport(tester);
        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tester.tap(navItem('Providers'));
        await tester.pumpAndSettle();

        // Open the pending provider from the queue
        final reviewBtn = find.byKey(const ValueKey('review-prov-1'));
        expect(reviewBtn, findsOneWidget);
        await tester.ensureVisible(reviewBtn);
        await tester.tap(reviewBtn);
        await tester.pumpAndSettle();

        // Verify review pane appeared
        expect(find.byKey(const ValueKey('provider-review-pane')), findsOneWidget);
        expect(find.textContaining('Organization review'), findsOneWidget);

        // Tap close button
        final closeBtn = find.byTooltip('Back to queue');
        expect(closeBtn, findsOneWidget);
        await tester.tap(closeBtn);
        await tester.pumpAndSettle();

        // Review pane dismissed and the provider is still in the queue
        expect(find.byKey(const ValueKey('provider-review-pane')), findsNothing);
        expect(find.byKey(const ValueKey('review-prov-1')), findsOneWidget);
      },
    );

    testWidgets(
      'tapping Review and confirming Approve records the decision for the provider',
      (tester) async {
        useDesktopViewport(tester);
        final repo = FakeProviderVerificationRepository();
        await tester.pumpWidget(buildApp(verifications: repo));
        await tester.pumpAndSettle();

        await tester.tap(navItem('Providers'));
        await tester.pumpAndSettle();

        // Open the pending provider from the queue
        final reviewBtn = find.byKey(const ValueKey('review-prov-1'));
        expect(reviewBtn, findsOneWidget);
        await tester.ensureVisible(reviewBtn);
        await tester.tap(reviewBtn);
        await tester.pumpAndSettle();

        // Verify review pane appeared
        expect(find.byKey(const ValueKey('provider-review-pane')), findsOneWidget);
        expect(find.textContaining('Organization review'), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextField, 'Review note (required)'),
          'Documents reviewed and identity checked.',
        );
        // Confirm the decision
        final approveBtn = find.descendant(
          of: find.byKey(const ValueKey('provider-review-pane')),
          matching: find.text('Approve'),
        );
        expect(approveBtn, findsOneWidget);
        await tester.ensureVisible(approveBtn);
        await tester.tap(approveBtn);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Confirm Approve'));
        // Pump only briefly: the confirmation toast auto-dismisses.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byKey(const ValueKey('provider-review-pane')), findsNothing);
        expect(
          find.text('Decision recorded: Approved for DOST-SEI.'),
          findsOneWidget,
        );
        await tester.pumpAndSettle();
        // The decision was actually written through the repository.
        final saved = repo.items.single;
        expect(saved.status, 'approved');
        expect(saved.reviewedBy, 'admin-1');
        expect(saved.reviewNote, 'Documents reviewed and identity checked.');
      },
    );
  });
}
