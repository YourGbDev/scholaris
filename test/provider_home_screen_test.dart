import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/applications/repositories/application_repository.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/profile/repositories/profile_repository.dart';
import 'package:scholaris/features/provider/presentation/provider_home_screen.dart';
import 'package:scholaris/features/provider/providers/provider_sub_role_provider.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/features/scholarships/repositories/scholarship_repository.dart';

import 'helpers/fake_application_data_source.dart';
import 'helpers/fake_profile_data_source.dart';
import 'helpers/fake_scholarship_data_source.dart';

void main() {
  Future<void> desktop(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Widget buildApp() {
    return ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('prov-1'),
        organizationMembershipProvider.overrideWith(
          (ref) => Future.value({
            'user_id': 'prov-1',
            'organization_id': 'org-1',
            'role': 'org_admin',
          }),
        ),
        applicationRepositoryProvider.overrideWith(
          (ref) => ApplicationRepository(
            dataSource: FakeApplicationDataSource(),
            currentUserId: () => 'prov-1',
          ),
        ),
        scholarshipRepositoryProvider.overrideWith(
          (ref) => ScholarshipRepository(
            dataSource: FakeScholarshipDataSource(),
          ),
        ),
        profileRepositoryProvider.overrideWith(
          (ref) => ProfileRepository(
            dataSource: FakeProfileDataSource(),
            currentUserId: () => 'prov-1',
          ),
        ),
      ],
      child: const MaterialApp(
        home: ProviderHomeScreen(),
      ),
    );
  }

  group('ProviderHomeScreen', () {
    testWidgets('renders Scholaris branding in the provider sidebar', (tester) async {
      await desktop(tester);
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(find.text('Scholaris'), findsOneWidget);
    });

    testWidgets('renders Sign out button with logout icon and tooltip', (tester) async {
      await desktop(tester);
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      final logoutButton = find.byTooltip('Sign out');
      expect(logoutButton, findsOneWidget);
      expect(
        find.descendant(of: logoutButton, matching: find.byIcon(Icons.logout_rounded)),
        findsOneWidget,
      );
    });

    testWidgets('renders navigation destinations and switches tabs', (tester) async {
      await desktop(tester);
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(find.text('Applications'), findsWidgets);
      expect(find.text('Programs'), findsWidgets);

      // Opens Home, while preserving application navigation
      expect(find.text('Continue reviewing'), findsOneWidget);
      await tester.tap(find.text('Applications').first);
      await tester.pumpAndSettle();
      expect(find.text('No applications in this view'), findsOneWidget);
      expect(find.text('Continue reviewing'), findsNothing);

      // Tap on the Programs destination
      await tester.tap(find.text('Programs').first);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Manage programs, eligibility requirements, and application deadlines.',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
