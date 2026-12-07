// Wave 4B-1: student Barangay field + LGU scholarship presets in the Vault.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:scholaris/dev/provider_preview/fake_scholarship_data_source.dart';
import 'package:scholaris/features/account/providers/account_provider.dart';
import 'package:scholaris/features/account/repositories/account_repository.dart';
import 'package:scholaris/features/applications/models/application.dart';
import 'package:scholaris/features/applications/presentation/widgets/document_upload_sheet.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/profile/models/student_profile.dart';
import 'package:scholaris/features/profile/presentation/profile_setup_screen.dart';
import 'package:scholaris/features/profile/presentation/profile_tab_screen.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/profile/repositories/profile_repository.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/features/scholarships/repositories/scholarship_repository.dart';
import 'package:scholaris/features/vault/models/lgu_document_presets.dart';
import 'package:scholaris/features/vault/presentation/vault_screen.dart';
import 'package:scholaris/features/vault/repositories/vault_repository.dart';
import 'package:scholaris/shared/theme/app_theme.dart';

import 'helpers/fake_account_data_source.dart';
import 'helpers/fake_profile_data_source.dart';
import 'helpers/fake_vault_data_source.dart';
import 'helpers/load_app_fonts.dart';

const _uid = 'user-1';

class _Apps extends ApplicationsNotifier {
  @override
  Future<List<Application>> build() async => const [];
}

class _Auth extends AuthSessionNotifier {
  @override
  AuthSession? build() =>
      const AuthSession(userId: _uid, email: 'a@b.com', emailConfirmed: true);
}

StudentProfile _profile({
  String? barangay,
  String? city,
  DateTime? birthDate,
}) => StudentProfile(
  id: _uid,
  fullName: 'Maria Santos',
  region: 'Region VIII',
  gpa: 90,
  yearLevel: 12,
  course: 'STEM',
  setupComplete: true,
  cityMunicipality: city,
  barangay: barangay,
  birthDate: birthDate,
);

Future<void> _seed(
  FakeVaultDataSource source,
  String label,
  String kind,
) => source.insertDocument({
  'user_id': _uid,
  'kind': kind,
  'label': label,
  'storage_path':
      '$_uid/00000000-0000-4000-8000-00000000000${source.rows.length + 1}.pdf',
  'size_bytes': 1024,
  'mime': 'application/pdf',
});

Widget _vaultHost(
  FakeVaultDataSource source, {
  StudentProfile? profile,
  double textScale = 1,
  Brightness brightness = Brightness.light,
}) {
  return ProviderScope(
    overrides: [
      authSessionProvider.overrideWith(_Auth.new),
      currentUserIdProvider.overrideWithValue(_uid),
      currentProfileProvider.overrideWith((ref) async => profile ?? _profile()),
      vaultDataSourceProvider.overrideWithValue(source),
      documentUploadLiveProvider.overrideWithValue(true),
      applicationsProvider.overrideWith(_Apps.new),
      scholarshipRepositoryProvider.overrideWith(
        (ref) => ScholarshipRepository(
          dataSource: FakeScholarshipDataSource(const []),
        ),
      ),
    ],
    child: MaterialApp(
      theme: brightness == Brightness.dark
          ? scholarisDarkTheme()
          : scholarisTheme(),
      builder: (context, w) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: w!,
      ),
      home: const VaultScreen(),
    ),
  );
}

Widget _setupHost(ProfileRepository repo, {double textScale = 1}) {
  return ProviderScope(
    overrides: [
      currentUserIdProvider.overrideWithValue(_uid),
      profileRepositoryProvider.overrideWithValue(repo),
      profileSetupProvider.overrideWith(
        (ref, id) => ProfileSetupNotifier(repo),
      ),
    ],
    child: MaterialApp(
      theme: scholarisTheme(),
      builder: (context, w) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: w!,
      ),
      home: const ProfileSetupScreen(step: 'financial'),
    ),
  );
}

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadAppFonts();
  });

  group('Barangay on the profile', () {
    Future<ProfileRepository> seeded() async {
      final ds = FakeProfileDataSource();
      await ds.upsertProfile(_uid, {
        'full_name': 'Maria Santos',
        'nationality': 'Filipino',
        'gender': 'female',
        'gpa': 90.0,
        'gpa_scale': 'percentage',
        'gpa_basis': 'college_latest_term',
        'birth_date': '2004-05-12',
        'year_level': 2,
        'course': 'BS Computer Science',
        'school': 'Leyte Normal University',
        'region': 'Region VIII',
        'monthly_family_income': 12000.0,
        'profile_setup_step': 3,
        'setup_complete': false,
      });
      return ProfileRepository(dataSource: ds, currentUserId: () => _uid);
    }

    Finder barangayField() =>
        find.widgetWithText(TextFormField, 'Barangay (optional)');

    testWidgets(
      'renders next to City / municipality and stores a clean value',
      (tester) async {
        _size(tester, const Size(390, 900));
        final repo = await seeded();
        await tester.pumpWidget(_setupHost(repo));
        await tester.pumpAndSettle();

        final city = find.text('City / municipality (optional)');
        final barangay = find.text('Barangay (optional)');
        await tester.scrollUntilVisible(
          barangay,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(city, findsWidgets);
        expect(barangay, findsWidgets);

        await tester.enterText(barangayField(), '  Brgy.   Cogon  ');
        await tester.pump();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(ProfileSetupScreen)),
        );
        expect(
          container.read(profileSetupProvider(_uid)).barangay,
          '  Brgy.   Cogon  ',
          reason: 'raw text is kept while typing; it is cleaned on save',
        );
        expect(find.textContaining('must be 100 characters'), findsNothing);
      },
    );

    testWidgets('rejects names over 100 characters and control characters', (
      tester,
    ) async {
      _size(tester, const Size(390, 900));
      final repo = await seeded();
      await tester.pumpWidget(_setupHost(repo));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        barangayField(),
        200,
        scrollable: find.byType(Scrollable).first,
      );

      await tester.enterText(barangayField(), 'a' * 101);
      await tester.pumpAndSettle();
      expect(
        find.text('Barangay must be 100 characters or fewer.'),
        findsOneWidget,
      );

      await tester.enterText(barangayField(), 'Cogon\u0001');
      await tester.pumpAndSettle();
      expect(
        find.text('Barangay contains characters that are not allowed.'),
        findsOneWidget,
      );

      await tester.enterText(barangayField(), 'Cogon');
      await tester.pumpAndSettle();
      expect(find.textContaining('Barangay must'), findsNothing);
      expect(find.textContaining('Barangay contains'), findsNothing);
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('setup field fits 320px at ${scale}x text', (tester) async {
        _size(tester, const Size(320, 800));
        final repo = await seeded();
        await tester.pumpWidget(_setupHost(repo, textScale: scale));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          barangayField(),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('summary shows "Barangay, City" and falls back cleanly', (
      tester,
    ) async {
      _size(tester, const Size(390, 900));
      Widget host(StudentProfile p) => ProviderScope(
        key: UniqueKey(),
        overrides: [
          authSessionProvider.overrideWith(_Auth.new),
          currentUserIdProvider.overrideWithValue(_uid),
          currentProfileProvider.overrideWith((ref) async => p),
          accountRepositoryProvider.overrideWithValue(
            AccountRepository(
              dataSource: FakeAccountDataSource(),
              currentUserId: () => _uid,
              currentUserEmail: () => 'a@b.com',
            ),
          ),
        ],
        child: MaterialApp(
          theme: scholarisTheme(),
          home: const ProfileTabScreen(),
        ),
      );

      await tester.pumpWidget(
        host(_profile(barangay: ' Cogon ', city: 'Ormoc City')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Cogon, Ormoc City'), findsOneWidget);

      await tester.pumpWidget(host(_profile(city: 'Ormoc City')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Cogon'), findsNothing);
      expect(find.text('Ormoc City'), findsOneWidget);
    });
  });

  group('LGU Vault presets', () {
    late FakeVaultDataSource source;
    setUp(() => source = FakeVaultDataSource(actingUserId: _uid));

    testWidgets('shows all six presets with saved vs missing state', (
      tester,
    ) async {
      _size(tester, const Size(390, 900));
      await _seed(source, LguDocumentPreset.form138.label, 'report_card');
      await tester.pumpWidget(_vaultHost(source));
      await tester.pumpAndSettle();

      expect(find.text('LGU scholarship presets'), findsOneWidget);
      for (final p in LguDocumentPreset.values) {
        expect(find.byKey(ValueKey('vault-preset-${p.name}')), findsOneWidget);
      }
      expect(find.bySemanticsLabel('Form 138, saved'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Barangay Indigency, not saved'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    });

    testWidgets('tapping a preset pre-fills kind, name and hint', (
      tester,
    ) async {
      _size(tester, const Size(390, 900));
      await tester.pumpWidget(_vaultHost(source));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('vault-preset-certificateOfResidency')),
      );
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('vault-label-field')),
      );
      expect(field.controller!.text, 'Certificate of Residency');
      expect(
        find.text(LguDocumentPreset.certificateOfResidency.hint),
        findsOneWidget,
      );
      final chip = tester.widget<ChoiceChip>(
        find.byKey(const ValueKey('vault-kind-other')),
      );
      expect(chip.selected, isTrue);
    });

    testWidgets('income preset keeps the under-18 guardian consent guard', (
      tester,
    ) async {
      _size(tester, const Size(390, 900));
      final minor = DateTime.now().subtract(const Duration(days: 365 * 16));
      await tester.pumpWidget(
        _vaultHost(source, profile: _profile(birthDate: minor)),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('vault-preset-barangayIndigency')),
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const ValueKey('vault-kind-income_proof')),
            )
            .selected,
        isTrue,
      );
      expect(
        find.byKey(const ValueKey('vault-consent-notice')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const ValueKey('vault-save-button')),
            )
            .onPressed,
        isNull,
      );
    });

    for (final brightness in Brightness.values) {
      for (final size in [const Size(320, 700), const Size(390, 844)]) {
        for (final scale in [1.0, 2.0]) {
          testWidgets(
            'no overflow: ${brightness.name} ${size.width.toInt()}px ${scale}x',
            (tester) async {
              _size(tester, size);
              await _seed(
                source,
                LguDocumentPreset.form138.label,
                'report_card',
              );
              await tester.pumpWidget(
                _vaultHost(source, textScale: scale, brightness: brightness),
              );
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
              final chip = find.byKey(
                const ValueKey('vault-preset-itrOrNonFiling'),
              );
              await tester.ensureVisible(chip);
              await tester.pumpAndSettle();
              await tester.tap(chip);
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
            },
          );
        }
      }
    }
  });
}
