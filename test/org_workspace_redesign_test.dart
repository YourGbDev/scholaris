import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scholaris/features/applications/models/application.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/profile/models/applicant_profile.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/provider/providers/provider_scholarships_provider.dart';
import 'package:scholaris/features/provider/presentation/org/org_incoming_applications_tab.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:scholaris/dev/provider_preview/main.dart' as preview;

class _QueueApplications extends IncomingApplicationsNotifier {
  @override
  Future<List<Application>> build() async => List.generate(
    20,
    (i) => Application(
      id: 'app-$i',
      userId: 'student-$i',
      scholarshipId: 'missing-program',
      status: i.isEven
          ? ApplicationStatus.submitted
          : ApplicationStatus.underReview,
    ),
  );
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  testWidgets(
    'organization begins with review task then compact secondary totals',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(preview.buildApp(individualPreview: false));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('Continue reviewing')).dy,
        lessThan(tester.getTopLeft(find.text('Applications received')).dy),
      );
      expect(find.text('New Grant'), findsNothing);
      await tester.tap(find.text('Applications').first);
      await tester.pumpAndSettle();
      expect(find.text('Applicant'), findsOneWidget);
      expect(find.text('Program'), findsOneWidget);
      expect(find.text('Submitted'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Sofia Cruz')).dy, lessThan(420));
      await tester.enterText(find.byType(TextField).first, 'missing student');
      await tester.pumpAndSettle();
      expect(find.text('Sofia Cruz'), findsNothing);
      await tester.tap(find.text('Reset filters').first);
      await tester.pumpAndSettle();
      expect(find.text('Sofia Cruz'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        isEmpty,
      );
      await tester.enterText(find.byType(TextField).first, 'Sofia');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Review application'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'Sofia',
      );
      expect(find.text('Sofia Cruz'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'organization command palette route opens and dismisses without animation',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(preview.buildApp(individualPreview: false));
      await tester.pumpAndSettle();
      for (final modifier in [
        LogicalKeyboardKey.controlLeft,
        LogicalKeyboardKey.metaLeft,
      ]) {
        await tester.sendKeyDownEvent(modifier);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
        await tester.sendKeyUpEvent(modifier);
        await tester.pump();
        final dialog = find.byType(Dialog);
        expect(dialog, findsOneWidget);
        final route =
            ModalRoute.of(tester.element(dialog))! as DialogRoute<void>;
        expect(route.transitionDuration, Duration.zero);
        expect(route.reverseTransitionDuration, Duration.zero);
        expect(
          find.descendant(of: dialog, matching: find.byType(AnimatedContainer)),
          findsNothing,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        await tester.pump();
        expect(dialog, findsNothing);
      }
      expect(tester.takeException(), isNull);
    },
  );
  for (final size in [const Size(1280, 900), const Size(320, 844)]) {
    testWidgets(
      'twenty-record queue retains complete long names and final review at ${size.width}',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        if (size.width < 400) {
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        }
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              incomingApplicationsProvider.overrideWith(_QueueApplications.new),
              providerApplicantProfilesProvider.overrideWith(
                (ref) async => {
                  for (var i = 0; i < 20; i++)
                    'student-$i': ApplicantProfile(
                      id: 'student-$i',
                      fullName: 'María José 李明 🎓 de los Santos $i',
                      school: 'A university with a long institutional name',
                      course: 'Bachelor of Science in Community Development',
                    ),
                },
              ),
              currentProfileProvider.overrideWith((ref) async => null),
            ],
            child: const MaterialApp(
              home: Scaffold(body: OrgIncomingApplicationsTab()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byTooltip('Review application'), findsNWidgets(20));
        await tester.ensureVisible(
          find.text('María José 李明 🎓 de los Santos 19'),
        );
        await tester.pumpAndSettle();
        expect(find.text('María José 李明 🎓 de los Santos 19'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final width in [320.0, 390.0]) {
    testWidgets('organization review remains usable at $width and 200% text', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(preview.buildApp(individualPreview: false));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Continue reviewing'));
      await tester.tap(find.text('Continue reviewing'));
      await tester.pumpAndSettle();
      expect(find.text('Sofia Cruz'), findsOneWidget);
      expect(find.byType(FittedBox), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
