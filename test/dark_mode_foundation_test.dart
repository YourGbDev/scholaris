// Dark mode foundation (Nov 9, 2026): semantic tokens, the appearance
// preference, the rollout gate, and the Settings control.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:scholaris/features/account/presentation/account_settings_screen.dart';
import 'package:scholaris/features/account/providers/account_provider.dart';
import 'package:scholaris/features/account/repositories/account_repository.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/shared/theme/app_theme.dart';
import 'package:scholaris/shared/theme/appearance_provider.dart';
import 'package:scholaris/shared/widgets/scholarship_card.dart';
import 'helpers/fake_account_data_source.dart';

class _Auth extends AuthSessionNotifier {
  @override
  AuthSession? build() =>
      const AuthSession(userId: 'user-a', email: 'a@b.com', emailConfirmed: true);
}

ProviderContainer _container({required bool available}) {
  final c = ProviderContainer(
    overrides: [
      authSessionProvider.overrideWith(_Auth.new),
      accountRepositoryProvider.overrideWithValue(
        AccountRepository(
          dataSource: FakeAccountDataSource(),
          currentUserId: () => 'user-a',
          currentUserEmail: () => 'a@b.com',
        ),
      ),
      darkModeAvailableProvider.overrideWithValue(available),
    ],
  );
  c.read(authSessionProvider);
  return c;
}

Widget _app(ProviderContainer c) => UncontrolledProviderScope(
  container: c,
  child: Consumer(
    builder: (context, ref, _) => MaterialApp(
      theme: scholarisTheme(),
      darkTheme: scholarisDarkTheme(),
      themeMode: ref.watch(effectiveThemeModeProvider),
      home: const AccountSettingsScreen(),
    ),
  ),
);

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('ScholarisColors.light', () {
    test('equals the legacy constants so light mode does not change', () {
      const c = ScholarisColors.light;
      expect(c.canvas, kStudentCanvas);
      expect(c.background, kBackground);
      expect(c.surfaceSubtle, kStudentSurfaceSubtle);
      expect(c.divider, kStudentDivider);
      expect(c.cardBorder, kBorderLight);
      expect(c.textPrimary, kTextPrimary);
      expect(c.textSecondary, kTextSecondary);
      expect(c.textSupporting, kTextSupporting);
      expect(c.onSurface, kOnSurface);
      expect(c.brand, kPrimary);
      expect(c.brandFill, kPrimary);
      expect(c.brandSoft, kPrimaryLight);
      expect(c.goldSurface, kTertiaryFixed);
      expect(c.goldInk, kOnTertiaryFixedVariant);
      expect(c.error, kError);
      expect(c.errorSoft, kErrorSoft);
      expect(c.urgentInk, kDeadlineUrgentInk);
      expect(c.urgentSurface, kDeadlineUrgentSurface);
      expect(c.urgentBorder, kDeadlineUrgentBorder);
      expect(c.tagBackground, kScholarshipTagBackground);
      expect(c.tagForeground, kScholarshipTagForeground);
      expect(c.cardDecoration, kSoftCardDecoration);
    });

    test('dark text keeps readable contrast on the dark surfaces', () {
      const d = ScholarisColors.dark;
      double contrast(Color a, Color b) {
        final la = a.computeLuminance(), lb = b.computeLuminance();
        final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
        return (hi + 0.05) / (lo + 0.05);
      }

      for (final bg in [d.canvas, d.surface, d.surfaceSubtle]) {
        expect(contrast(d.textPrimary, bg), greaterThan(7));
        expect(contrast(d.textSecondary, bg), greaterThan(4.5));
        expect(contrast(d.textSupporting, bg), greaterThan(4.5));
        expect(contrast(d.brand, bg), greaterThan(4.5));
      }
      expect(contrast(d.onBrand, d.brandFill), greaterThan(4.5));
      expect(contrast(d.urgentInk, d.urgentSurface), greaterThan(4.5));
      expect(contrast(d.goldInk, d.goldSurface), greaterThan(4.5));
      expect(contrast(d.brandSoftInk, d.brandSoft), greaterThan(4.5));
    });
  });

  group('appearance', () {
    test('stays light when the build does not offer dark mode', () {
      final c = _container(available: false);
      addTearDown(c.dispose);
      c.read(appearanceModeProvider.notifier).select(ThemeMode.dark);
      expect(c.read(effectiveThemeModeProvider), ThemeMode.light);
    });

    test('defaults to System and follows the choice when offered', () async {
      final c = _container(available: true);
      addTearDown(c.dispose);
      expect(c.read(effectiveThemeModeProvider), ThemeMode.system);
      await c.read(appearanceModeProvider.notifier).select(ThemeMode.dark);
      expect(c.read(effectiveThemeModeProvider), ThemeMode.dark);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('scholaris.appearance'), 'dark');
    });

    test('restores a saved choice', () async {
      SharedPreferences.setMockInitialValues({'scholaris.appearance': 'light'});
      final c = _container(available: true);
      addTearDown(c.dispose);
      c.read(appearanceModeProvider);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(c.read(appearanceModeProvider), ThemeMode.light);
    });
  });

  group('Settings appearance control', () {
    testWidgets('is hidden while dark mode is not offered', (tester) async {
      final c = _container(available: false);
      addTearDown(c.dispose);
      await tester.pumpWidget(_app(c));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('settings-appearance')), findsNothing);
    });

    testWidgets('switches the app to dark and back', (tester) async {
      final c = _container(available: true);
      addTearDown(c.dispose);
      await tester.pumpWidget(_app(c));
      await tester.pumpAndSettle();

      Color canvas() => tester
          .widget<Scaffold>(find.byType(Scaffold).first)
          .backgroundColor!;

      await tester.ensureVisible(find.byKey(const ValueKey('appearance-dark')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('appearance-dark')));
      await tester.pumpAndSettle();
      expect(c.read(appearanceModeProvider), ThemeMode.dark);
      expect(canvas(), ScholarisColors.dark.canvas);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.byKey(const ValueKey('appearance-light')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('appearance-light')));
      await tester.pumpAndSettle();
      expect(canvas(), ScholarisColors.light.canvas);
    });
  });
}
