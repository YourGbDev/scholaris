import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/features/applications/models/application.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/profile/models/applicant_profile.dart';
import 'package:scholaris/features/provider/models/provider_verification.dart';
import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/provider/presentation/org/org_incoming_applications_tab.dart';
import 'package:scholaris/features/provider/providers/provider_scholarships_provider.dart';
import 'package:scholaris/features/provider/providers/provider_sub_role_provider.dart';
import 'package:scholaris/features/provider/presentation/scholarship_form_screen.dart';
import 'package:scholaris/features/provider/presentation/widgets/masterlist_export_sheet.dart';
import 'package:scholaris/features/provider/providers/provider_verification_provider.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/features/scholarships/repositories/scholarship_repository.dart';
import 'package:scholaris/shared/theme/app_theme.dart';

import 'helpers/fake_scholarship_data_source.dart';

class _FakeIncoming extends IncomingApplicationsNotifier {
  _FakeIncoming(this._apps);
  final List<Application> _apps;
  @override
  Future<List<Application>> build() async => _apps;
}

class _FakeProviderScholarships extends ProviderScholarshipsNotifier {
  _FakeProviderScholarships(this._items);
  final List<Scholarship> _items;
  @override
  Future<List<Scholarship>> build() async => _items;
}

final _scholarship = Scholarship(
  id: 's1',
  title: 'Ormoc Mayor Grant',
  minGpa: 2.0,
  deadline: DateTime(2030, 1, 1),
  amount: 10000,
);

Application _app(String id, String user, ApplicationStatus status) =>
    Application(
      id: id,
      userId: user,
      scholarshipId: 's1',
      status: status,
      appliedAt: DateTime.utc(2026, 11, 1),
    );

ApplicantProfile _profile(
  String id,
  String name,
  String school,
  String? barangay,
) => ApplicantProfile(
  id: id,
  fullName: name,
  school: school,
  gpa: 1.5,
  cityMunicipality: 'Ormoc City',
  barangay: barangay,
  monthlyFamilyIncome: 12345,
);

final _apps = [
  _app('a1', 'u1', ApplicationStatus.approved),
  _app('a2', 'u2', ApplicationStatus.submitted),
  _app('a3', 'u3', ApplicationStatus.awarded),
  _app('a4', 'u4', ApplicationStatus.draft),
  _app('a5', 'u5', ApplicationStatus.withdrawn),
];
final _profiles = {
  'u1': _profile('u1', 'Ana Cruz', 'Ormoc State', 'Cogon'),
  'u2': _profile('u2', 'Ben Lim', 'Ormoc State', 'Linao'),
  'u3': _profile('u3', 'Cy Diaz', 'Leyte Tech', 'Cogon'),
  'u4': _profile('u4', 'Draft Dan', 'Hidden U', 'Secret'),
  'u5': _profile('u5', 'Wd Wes', 'Hidden U', 'Secret'),
};

Widget _sheet({
  List<Application>? apps,
  ThemeMode mode = ThemeMode.light,
  double textScale = 1,
}) => MaterialApp(
  theme: scholarisTheme(),
  darkTheme: scholarisDarkTheme(),
  themeMode: mode,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: Scaffold(
    body: MasterlistExportSheet(
      scholarships: [_scholarship],
      applications: apps ?? _apps,
      profiles: _profiles,
      now: () => DateTime.utc(2026, 12, 1),
    ),
  ),
);

void _size(WidgetTester t, Size s) {
  t.view.physicalSize = s;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
}

void main() {
  group('Scholarship form residency fields', () {
    Widget app(FakeScholarshipDataSource ds) => ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('prov-1'),
        scholarshipRepositoryProvider.overrideWith(
          (ref) => ScholarshipRepository(dataSource: ds),
        ),
        currentUserVerificationProvider.overrideWith(
          (ref) async => ProviderVerification.fromJson(const {
            'user_id': 'prov-1',
            'status': 'approved',
          }),
        ),
      ],
      child: const MaterialApp(home: ScholarshipFormScreen()),
    );

    testWidgets('saves cleaned cities and barangays; shows tip until city set',
        (t) async {
      _size(t, const Size(1000, 3000));
      final ds = FakeScholarshipDataSource([]);
      await t.pumpWidget(app(ds));
      await t.pumpAndSettle();
      const tip = 'Tip: also set a city/municipality so common barangay '
          'names (like Poblacion) match only your area.';
      expect(find.text(tip), findsNothing);

      await t.enterText(
        find.widgetWithText(TextFormField, 'Scholarship Title *'),
        'Ormoc Grant',
      );
      await t.enterText(
        find.widgetWithText(
          TextFormField,
          'Eligible barangays (optional)',
        ),
        ' Cogon ,  linao, COGON, ',
      );
      await t.pump();
      expect(find.text(tip), findsOneWidget);

      await t.enterText(
        find.widgetWithText(
          TextFormField,
          'Eligible cities / municipalities (optional)',
        ),
        'Ormoc City',
      );
      await t.pump();
      expect(find.text(tip), findsNothing);

      await t.tap(find.text('Publish Listing'));
      await t.pumpAndSettle();
      final row = ds.rows.single;
      expect(row['required_cities'], ['Ormoc City']);
      expect(row['required_barangays'], ['Cogon', 'linao']);
    });

    testWidgets('blank fields save null (any city / barangay)', (t) async {
      _size(t, const Size(1000, 3000));
      final ds = FakeScholarshipDataSource([]);
      await t.pumpWidget(app(ds));
      await t.pumpAndSettle();
      await t.enterText(
        find.widgetWithText(TextFormField, 'Scholarship Title *'),
        'Open Grant',
      );
      await t.tap(find.text('Publish Listing'));
      await t.pumpAndSettle();
      expect(ds.rows.single['required_cities'], isNull);
      expect(ds.rows.single['required_barangays'], isNull);
    });
  });

  group('Org applications tab export', () {
    final closed = Scholarship(
      id: 's2',
      title: 'Closed Mayor Grant',
      minGpa: 2.0,
      deadline: DateTime(2020, 1, 1),
      amount: 5000,
      isActive: false,
    );
    final tabApps = [
      _app('a1', 'u1', ApplicationStatus.approved),
      Application(
        id: 'a6',
        userId: 'u2',
        scholarshipId: 's2',
        status: ApplicationStatus.submitted,
        appliedAt: DateTime.utc(2026, 11, 2),
      ),
    ];

    Widget tab(ProviderSubRole role) => ProviderScope(
      overrides: [
        providerSubRoleProvider.overrideWithValue(
          ProviderIdentityInfo(
            role: role,
            name: 'Tester',
            initials: 'T',
            roleSubtitle: '',
            topEyebrow: '',
          ),
        ),
        incomingApplicationsProvider.overrideWith(() => _FakeIncoming(tabApps)),
        providerScholarshipsProvider.overrideWith(
          () => _FakeProviderScholarships([_scholarship, closed]),
        ),
        providerApplicantProfilesProvider.overrideWith((ref) async => _profiles),
      ],
      child: MaterialApp(
        theme: scholarisTheme(),
        home: const Scaffold(body: OrgIncomingApplicationsTab()),
      ),
    );

    testWidgets('org admin export includes closed-program applicants', (t) async {
      _size(t, const Size(1280, 1600));
      await t.pumpWidget(tab(ProviderSubRole.orgAdmin));
      await t.pumpAndSettle();
      await t.tap(find.text('Export masterlist'));
      await t.pumpAndSettle();
      // Linao belongs to the applicant of the closed (inactive) program.
      expect(find.text('Linao'), findsOneWidget);
      expect(find.text('Cogon'), findsOneWidget);
    });

    testWidgets('evaluators do not see the export button', (t) async {
      _size(t, const Size(1280, 1600));
      await t.pumpWidget(tab(ProviderSubRole.evaluator));
      await t.pumpAndSettle();
      expect(find.text('Export masterlist'), findsNothing);
    });
  });

  group('MasterlistExportSheet', () {
    testWidgets('filters and shows barangay and school numbers', (t) async {
      _size(t, const Size(1280, 1600));
      await t.pumpWidget(_sheet());
      expect(find.text('Cogon'), findsOneWidget);
      expect(find.text('Linao'), findsOneWidget);
      expect(find.text('Secret'), findsNothing); // draft/withdrawn excluded
      expect(find.text('Ormoc State'), findsOneWidget);
      expect(find.text('20,000.00'), findsNWidgets(2)); // metric + Cogon row
      expect(find.text('3'), findsOneWidget); // applicants

      await t.tap(find.text('Approved & awarded'));
      await t.pumpAndSettle();
      expect(find.text('Linao'), findsNothing); // submitted-only barangay
      expect(find.text('Cogon'), findsOneWidget);

      await t.tap(find.text('All submitted'));
      await t.pumpAndSettle();
      expect(find.text('Linao'), findsOneWidget);
    });

    testWidgets('Copy CSV puts Excel-ready CSV without sensitive fields',
        (t) async {
      _size(t, const Size(1280, 1600));
      String? copied;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await t.pumpWidget(_sheet());
      await t.tap(find.text('Copy CSV (Excel-ready)'));
      await t.pump();
      expect(find.text('CSV copied — ready to paste or save as .csv'),
          findsOneWidget);
      final csv = copied!;
      // Clipboard text carries no BOM (it would corrupt the first header).
      expect(csv.startsWith('\uFEFF'), isFalse);
      expect(csv.startsWith('Application ID,Applicant Name'), isTrue);
      expect(csv, contains('Ana Cruz'));
      expect(csv, isNot(contains('Draft Dan')));
      expect(csv, isNot(contains('Wd Wes')));
      expect(csv, isNot(contains('12345'))); // household income
      for (final banned in ['birth', 'phone', 'email', 'gender', 'income']) {
        expect(csv.toLowerCase(), isNot(contains(banned)));
      }
      await t.pump(const Duration(seconds: 4));
      expect(find.textContaining('CSV copied'), findsNothing);
    });

    testWidgets('empty state when nothing matches', (t) async {
      _size(t, const Size(1280, 1600));
      await t.pumpWidget(
        _sheet(apps: [_app('d', 'u4', ApplicationStatus.draft)]),
      );
      expect(find.textContaining('No submitted applications yet'),
          findsOneWidget);
      expect(
        t.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Copy summary')).onPressed,
        isNull,
      );
      await t.tap(find.text('Approved & awarded'));
      await t.pumpAndSettle();
      expect(find.textContaining('No approved or awarded'), findsOneWidget);
    });

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      for (final size in const [Size(360, 800), Size(1280, 800)]) {
        testWidgets('no overflow $mode ${size.width}px at 2x text', (t) async {
          _size(t, size);
          await t.pumpWidget(_sheet(mode: mode, textScale: 2));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          await t.tap(find.text('Approved & awarded'));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
        });
      }
    }
  });
}
