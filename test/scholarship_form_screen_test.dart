import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/provider/models/provider_verification.dart';
import 'package:scholaris/features/provider/presentation/scholarship_form_screen.dart';
import 'package:scholaris/features/provider/providers/provider_verification_provider.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/features/scholarships/repositories/scholarship_repository.dart';

import 'package:scholaris/features/profile/models/academic_level.dart';
import 'helpers/fake_scholarship_data_source.dart';
import 'package:scholaris/features/schools/providers/school_provider.dart';
import 'package:scholaris/features/schools/models/school.dart';

void main() {
  Widget buildApp({
    required FakeScholarshipDataSource dataSource,
    Scholarship? initialScholarship,
  }) {
    return ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('prov-1'),
        scholarshipRepositoryProvider.overrideWith(
          (ref) => ScholarshipRepository(dataSource: dataSource),
        ),
        // A verified provider (publishing rules: publish_requires_verification_test).
        currentUserVerificationProvider.overrideWith(
          (ref) async => ProviderVerification.fromJson(
            const {'user_id': 'prov-1', 'status': 'approved'},
          ),
        ),
      ],
      child: MaterialApp(
        home: ScholarshipFormScreen(
          initialScholarship: initialScholarship,
        ),
      ),
    );
  }

  void configureViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1000, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  group('ScholarshipFormScreen', () {
    testWidgets('selected school restrictions keep readable names', (tester) async {
      configureViewport(tester);
      await tester.pumpWidget(ProviderScope(
        overrides: [schoolsProvider.overrideWith((ref) async => const [
          School(id: 'school-1', name: 'Sample University', normalizedName: 'sample university'),
        ])],
        child: buildApp(dataSource: FakeScholarshipDataSource([])),
      ));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Restricted to selected schools'));
      await tester.tap(find.text('Restricted to selected schools'));
      await tester.pumpAndSettle();
      final tile = find.widgetWithText(CheckboxListTile, 'Sample University');
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      final selected = tester.widget<CheckboxListTile>(tile);
      expect(selected.value, isTrue);
      expect((selected.title! as Text).style!.color!.computeLuminance(), lessThan(.3));
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders create mode fields and validates empty title', (tester) async {
      configureViewport(tester);

      final fakeDs = FakeScholarshipDataSource([]);

      await tester.pumpWidget(buildApp(dataSource: fakeDs));
      await tester.pumpAndSettle();

      expect(find.text('New Scholarship'), findsOneWidget);
      expect(find.text('Scholarship Title *'), findsOneWidget);
      expect(find.text('Publish Listing'), findsOneWidget);

      // Tap Publish Listing without filling title
      await tester.tap(find.text('Publish Listing'));
      await tester.pumpAndSettle();

      expect(find.text('Title is required'), findsOneWidget);
    });

    testWidgets('creates a new scholarship successfully', (tester) async {
      configureViewport(tester);

      final fakeDs = FakeScholarshipDataSource([]);

      await tester.pumpWidget(buildApp(dataSource: fakeDs));
      await tester.pumpAndSettle();

      // Enter Title
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Scholarship Title *'),
        'Future Builders STEM Grant',
      );

      // Enter Organization
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Provider / Organization Name'),
        'Future Foundation',
      );

      // Enter slots
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Available Slots'),
        '25',
      );

      await tester.pumpAndSettle();

      // Tap Publish Listing
      await tester.tap(find.text('Publish Listing'));
      await tester.pumpAndSettle();

      // Verify row created in data source
      expect(fakeDs.rows.length, 1);
      final created = fakeDs.rows.first;
      expect(created['title'], 'Future Builders STEM Grant');
      expect(created['provider'], 'Future Foundation');
      expect(created['slots'], 25);
      expect(created['created_by'], 'prov-1');
      // No year level selected means "Any year level" (Grades 11-12 and
      // college), stored as null rather than college years only.
      expect(created['required_year_levels'], isNull);
    });

    testWidgets('selected Grade 11–12 year levels are saved',
        (tester) async {
      configureViewport(tester);
      final fakeDs = FakeScholarshipDataSource([]);
      await tester.pumpWidget(buildApp(dataSource: fakeDs));
      await tester.pumpAndSettle();

      expect(
        find.text('Any year level (Grades 11–12 and college). Select levels to restrict.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Scholarship Title *'),
        'SHS Grant',
      );
      final grade11 = find.widgetWithText(FilterChip, 'Grade 11');
      final grade12 = find.widgetWithText(FilterChip, 'Grade 12');
      await tester.ensureVisible(grade11);
      await tester.tap(grade11);
      await tester.pumpAndSettle();
      await tester.tap(grade12);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Publish Listing'));
      await tester.pumpAndSettle();
      expect(fakeDs.rows.single['required_year_levels'], [11, 12]);
    });

    testWidgets('edit mode lets the provider clear year levels back to any',
        (tester) async {
      configureViewport(tester);
      final existing = Scholarship(
        id: 'sch-shs',
        title: 'Restricted Grant',
        minGpa: 2.5,
        deadline: DateTime(2030, 12, 1),
        requiredYearLevels: const [1],
        isActive: true,
        createdBy: 'prov-1',
      );
      final fakeDs = FakeScholarshipDataSource([
        {
          'id': 'sch-shs',
          'title': 'Restricted Grant',
          'min_gpa': 2.5,
          'deadline': '2030-12-01',
          'required_year_levels': [1],
          'is_active': true,
          'created_by': 'prov-1',
        }
      ]);
      await tester.pumpWidget(
        buildApp(dataSource: fakeDs, initialScholarship: existing),
      );
      await tester.pumpAndSettle();

      final year1 = find.widgetWithText(FilterChip, yearLevelLabel(1));
      await tester.ensureVisible(year1);
      await tester.tap(year1);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Update Listing'));
      await tester.pumpAndSettle();

      final updated = fakeDs.rows.firstWhere((r) => r['id'] == 'sch-shs');
      expect(updated['required_year_levels'], isNull);
    });

    testWidgets('renders edit mode and pre-fills existing data', (tester) async {
      configureViewport(tester);

      final existing = Scholarship(
        id: 'sch-existing',
        title: 'Existing Tech Grant',
        provider: 'Tech Innovators',
        description: 'For budding developers.',
        minGpa: 2.5,
        deadline: DateTime(2026, 12, 1),
        slots: 100,
        isActive: true,
        createdBy: 'prov-1',
      );

      final fakeDs = FakeScholarshipDataSource([
        {
          'id': 'sch-existing',
          'title': 'Existing Tech Grant',
          'provider': 'Tech Innovators',
          'description': 'For budding developers.',
          'min_gpa': 2.5,
          'deadline': '2026-12-01',
          'slots': 100,
          'is_active': true,
          'created_by': 'prov-1',
        }
      ]);

      await tester.pumpWidget(
        buildApp(dataSource: fakeDs, initialScholarship: existing),
      );
      await tester.pumpAndSettle();

      expect(find.text('Edit Scholarship'), findsOneWidget);
      expect(find.text('Existing Tech Grant'), findsOneWidget);
      expect(find.text('Tech Innovators'), findsOneWidget);
      expect(find.text('Update Listing'), findsOneWidget);

      // Change title
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Scholarship Title *'),
        'Updated Tech Grant 2026',
      );
      await tester.pumpAndSettle();

      // Tap Update Listing
      await tester.tap(find.text('Update Listing'));
      await tester.pumpAndSettle();

      final updated = fakeDs.rows.firstWhere((r) => r['id'] == 'sch-existing');
      expect(updated['title'], 'Updated Tech Grant 2026');
    });
  });
}
