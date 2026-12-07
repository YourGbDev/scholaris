@Tags(['capture'])
library;

// Real navbar, offline backdrop. These are not native-device screenshots.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'helpers/load_app_fonts.dart';
import 'package:scholaris/features/home/presentation/home_screen.dart';
import 'package:scholaris/features/home/presentation/widgets/student_nav_icon.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/theme/app_typography.dart';

void main() {
  const phase = String.fromEnvironment('NAV_CAPTURE');
  setUpAll(() async {
    await loadAppFonts();
    await (FontLoader('packages/cupertino_icons/CupertinoIcons')..addFont(
          rootBundle.load('packages/cupertino_icons/assets/CupertinoIcons.ttf'),
        ))
        .load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('reference navbar $width at $scale text', (tester) async {
        tester.view.physicalSize = Size(width, 480);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        StudentNavIcon iconOf(String key) => tester.widget<StudentNavIcon>(
          find.descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(StudentNavIcon),
          ),
        );
        StudentNavGlyph glyphOf(String key) => iconOf(key).glyph;
        double strokeOf(String key) => iconOf(key).strokeWidth;
        var selected = 1;
        var quickActions = 0;
        final boundary = GlobalKey();
        final dockBoundary = GlobalKey();
        await tester.pumpWidget(
          MaterialApp(
            theme: scholarisTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
                disableAnimations: true,
              ),
              child: RepaintBoundary(key: boundary, child: child!),
            ),
            home: StatefulBuilder(
              builder: (context, setState) => Scaffold(
                backgroundColor: Colors.white,
                body: Stack(
                  children: [
                    ListView(
                      padding: const EdgeInsets.all(24),
                      children: [
                        Text(
                          'Scholarships',
                          style: AppTypography.style(
                            AppTextRole.screenTitle,
                            fontSize: 24,
                          ),
                        ),
                        const SizedBox(height: 24),
                        for (final label in [
                          'Saved opportunities',
                          'Application tracker',
                          'Upcoming deadlines',
                          'Profile requirements',
                        ])
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(label),
                            subtitle: const Text('Scholaris student workspace'),
                          ),
                      ],
                    ),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: RepaintBoundary(
                        key: dockBoundary,
                        child: StudentBottomNav(
                          tabIndex: selected,
                          onSelectTab: (tab) => setState(() => selected = tab),
                          onQuickAction: () => quickActions++,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (phase.isNotEmpty) {
          await tester.runAsync(() async {
            for (final entry in {
              'nav': boundary,
              'dock': dockBoundary,
            }.entries) {
              final render =
                  entry.value.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary;
              final image = await render.toImage(pixelRatio: 1);
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final file = File(
                'docs/reports/2026-11-04-navbar-reference/$phase/${entry.key}-${width.toInt()}-$scale.png',
              );
              await file.parent.create(recursive: true);
              await file.writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            }
          });
        }
        if (phase != 'before') {
          // Dock icons are Hugeicons outlines (StudentNavIcon); the selected
          // tab is the same glyph drawn with the heavier 1.9 stroke.
          expect(glyphOf('student-nav-discover'), StudentNavGlyph.discover);
          expect(strokeOf('student-nav-discover'), 1.9);
          expect(glyphOf('student-nav-home'), StudentNavGlyph.home);
          expect(strokeOf('student-nav-home'), 1.7);
          expect(find.byType(StudentNavIcon), findsNWidgets(5));
        }
        await tester.tap(find.byKey(const ValueKey('student-nav-tracker')));
        await tester.pumpAndSettle();
        expect(selected, 2);
        if (phase != 'before') {
          expect(strokeOf('student-nav-tracker'), 1.9);
          expect(strokeOf('student-nav-discover'), 1.7);
        }
        await tester.tap(
          find.byKey(const ValueKey('student-nav-quick-action')),
        );
        await tester.pumpAndSettle();
        expect(quickActions, 1);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
