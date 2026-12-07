// Review drawer decision controls (portal design audit P0s, Nov 6):
// labels never shrink (no FittedBox), buttons stack under narrow widths or
// enlarged text, and the reject action uses the error tone rather than green.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:scholaris/features/applications/models/application.dart';
import 'package:scholaris/features/applications/models/application_document.dart';
import 'package:scholaris/features/applications/providers/application_document_provider.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/applications/repositories/application_repository.dart';
import 'package:scholaris/features/profile/models/applicant_profile.dart';
import 'package:scholaris/features/provider/presentation/org/org_provider_theme.dart';
import 'package:scholaris/features/provider/presentation/widgets/applicant_review_drawer.dart';
import 'package:scholaris/features/provider/providers/provider_sub_role_provider.dart';

import 'helpers/fake_application_data_source.dart';

class _Documents extends ApplicationDocumentsNotifier {
  @override
  Future<List<ApplicationDocument>> build(String arg) async => [];
}

Future<void> _openDrawer(
  WidgetTester tester, {
  required Size size,
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        providerSubRoleProvider.overrideWithValue(
          const ProviderIdentityInfo(
            role: ProviderSubRole.individualBenefactor,
            name: 'Benefactor',
            initials: 'B',
            roleSubtitle: 'Individual provider',
            topEyebrow: 'PROVIDER',
          ),
        ),
        applicationRepositoryProvider.overrideWith(
          (ref) => ApplicationRepository(
            dataSource: FakeApplicationDataSource(),
            currentUserId: () => 'benefactor',
          ),
        ),
        applicationDocumentsProvider.overrideWith(_Documents.new),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => ApplicantReviewDrawer.show(
                  context,
                  application: const Application(
                    id: 'a',
                    userId: 'student',
                    scholarshipId: 's',
                    status: ApplicationStatus.submitted,
                  ),
                  applicantProfile: const ApplicantProfile(
                    id: 'student',
                    fullName: 'Lea Bautista',
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

ButtonStyle _styleOf(WidgetTester tester, String label) => tester
    .widget<ButtonStyleButton>(
      find.ancestor(
        of: find.text(label),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      ),
    )
    .style!;

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('desktop: buttons side by side, reject uses the error tone', (
    tester,
  ) async {
    await _openDrawer(tester, size: const Size(1280, 800));

    final approve = find.text('Approve Application');
    final decline = find.text('Decline application');
    expect(approve, findsOneWidget);
    expect(decline, findsOneWidget);
    expect(
      find.ancestor(of: approve, matching: find.byType(FittedBox)),
      findsNothing,
    );
    expect(
      find.ancestor(of: decline, matching: find.byType(FittedBox)),
      findsNothing,
    );
    expect(
      tester.getCenter(decline).dy,
      moreOrLessEquals(tester.getCenter(approve).dy, epsilon: 1),
    );

    final reject = _styleOf(tester, 'Decline application');
    expect(reject.foregroundColor!.resolve({}), kOrgError);
    expect(reject.backgroundColor!.resolve({}), isNot(kOrgPrimary));
    expect(tester.takeException(), isNull);
  });

  testWidgets('360px at 200% text: buttons stack, labels keep full size', (
    tester,
  ) async {
    await _openDrawer(tester, size: const Size(360, 800), textScale: 2);

    final approve = find.text('Approve Application');
    final decline = find.text('Decline application');
    expect(tester.getCenter(approve).dy, lessThan(tester.getCenter(decline).dy));
    expect(
      find.ancestor(of: approve, matching: find.byType(FittedBox)),
      findsNothing,
    );
    expect(tester.widget<Text>(approve).maxLines, 2);
    expect(tester.takeException(), isNull);
  });
}
