// Publishing a scholarship requires an approved provider verification
// (migration 0046, November 10, 2026).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/provider/models/provider_verification.dart';
import 'package:scholaris/features/provider/presentation/scholarship_form_screen.dart';
import 'package:scholaris/features/provider/providers/provider_scholarships_provider.dart';
import 'package:scholaris/features/provider/providers/provider_verification_provider.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/features/scholarships/repositories/scholarship_repository.dart';

import 'helpers/fake_scholarship_data_source.dart';

/// The database refusing to put a listing live, as PostgREST reports it.
class _RefusingDataSource extends FakeScholarshipDataSource {
  _RefusingDataSource() : super([]);

  @override
  Future<Map<String, dynamic>> createScholarship(Map<String, dynamic> data) {
    throw const PostgrestException(
      message:
          'Your provider account must be verified before you can publish a scholarship.',
      code: '42501',
      hint: 'provider_not_verified',
    );
  }
}

ProviderVerification _verification(String status) =>
    ProviderVerification.fromJson({
      'user_id': 'prov-1',
      'provider_type': 'organization',
      'status': status,
    });

Widget _app(FakeScholarshipDataSource ds, {String? verification}) =>
    ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('prov-1'),
        scholarshipRepositoryProvider.overrideWith(
          (ref) => ScholarshipRepository(dataSource: ds),
        ),
        if (verification != null)
          currentUserVerificationProvider.overrideWith(
            (ref) async => _verification(verification),
          ),
      ],
      child: const MaterialApp(home: ScholarshipFormScreen()),
    );

void _tallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1000, 3000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// Fills the title and publishes. A successful save closes the form, so
/// callers check the saved row rather than a success snackbar.
Future<void> _fillAndPublish(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Scholarship Title *'),
    'Bayanihan STEM Grant',
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Publish Listing'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an unverified provider saves a new listing hidden, and is told why', (
    tester,
  ) async {
    _tallViewport(tester);
    final ds = FakeScholarshipDataSource([]);
    await tester.pumpWidget(_app(ds, verification: 'pending'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Saved as hidden until'), findsOneWidget);
    await _fillAndPublish(tester);
    expect(ds.rows.single['is_active'], isFalse);
  });

  testWidgets('a verified provider publishes live', (tester) async {
    _tallViewport(tester);
    final ds = FakeScholarshipDataSource([]);
    await tester.pumpWidget(_app(ds, verification: 'approved'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Saved as hidden until'), findsNothing);
    await _fillAndPublish(tester);
    expect(ds.rows.single['is_active'], isTrue);
  });

  testWidgets('a database refusal shows the verification message, not a generic error', (
    tester,
  ) async {
    _tallViewport(tester);
    await tester.pumpWidget(_app(_RefusingDataSource()));
    await _fillAndPublish(tester);
    expect(find.text(PublishNeedsVerificationException.message), findsOneWidget);
    expect(find.textContaining('Check your connection'), findsNothing);
  });
}
