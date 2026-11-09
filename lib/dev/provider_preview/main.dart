import 'package:scholaris/shared/theme/app_theme.dart'
    show applyScholarisTypography, scholarisDarkTheme;
import 'package:scholaris/shared/theme/app_typography.dart';
import 'package:scholaris/features/applications/providers/application_document_provider.dart';
import 'package:scholaris/features/applications/models/application_document.dart';
import 'package:scholaris/features/provider/repositories/support_concern_repository.dart';
import 'package:scholaris/admin/screens/support_concerns_screen.dart';

import 'fake_support_concerns.dart';

import 'package:scholaris/features/provider/repositories/support_repository.dart';

import 'fake_support_repository.dart';
import 'fake_verification_repository.dart';
import 'package:scholaris/features/applications/repositories/verification_repository.dart';

// Local UI review only. Fictional fixtures; no Supabase connection.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:scholaris/features/applications/providers/applications_provider.dart';
import 'package:scholaris/features/applications/repositories/application_repository.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/profile/repositories/profile_repository.dart';
import 'package:scholaris/features/provider/presentation/org/org_provider_shell.dart';
import 'package:scholaris/features/provider/providers/provider_sub_role_provider.dart';
import 'package:scholaris/features/provider/providers/provider_type_provider.dart';
import 'package:scholaris/features/provider/providers/organization_team_provider.dart';
import 'package:scholaris/features/provider/providers/organization_activity_provider.dart';
import 'package:scholaris/features/scholarships/providers/scholarships_provider.dart';
import 'package:scholaris/features/scholarships/repositories/scholarship_repository.dart';

import 'package:scholaris/dev/provider_preview/fake_application_data_source.dart';
import 'package:scholaris/dev/provider_preview/fake_profile_data_source.dart';
import 'package:scholaris/dev/provider_preview/fake_scholarship_data_source.dart';
import 'package:scholaris/dev/provider_preview/data_toggle.dart';
import 'package:scholaris/dev/provider_preview/preview_url_stub.dart'
    if (dart.library.js_interop) 'package:scholaris/dev/provider_preview/preview_url_web.dart';
import 'package:scholaris/dev/provider_preview/worst_case_fixtures.dart';

import 'package:scholaris/features/provider/presentation/individual/individual_provider_shell.dart';

void main() => runApp(buildApp());

/// `?data=demo|worst|empty|one|huge` swaps the fictional records (see
/// worst_case_fixtures.dart). [data], [tab] and [showDataToggle] exist for
/// tests; in the browser they come from the URL and the bottom-center toggle.
Widget buildApp({
  bool? individualPreview,
  PreviewData? data,
  int? tab,
  bool? showDataToggle,
}) => _PreviewApp(
  individualPreview: individualPreview,
  initialData:
      data ??
      (individualPreview == null
          ? PreviewData.parse(Uri.base.queryParameters['data'])
          : PreviewData.demo),
  tab: tab,
  showDataToggle: showDataToggle ?? individualPreview == null,
);

class _PreviewApp extends StatefulWidget {
  const _PreviewApp({
    required this.individualPreview,
    required this.initialData,
    required this.tab,
    required this.showDataToggle,
  });
  final bool? individualPreview;
  final PreviewData initialData;
  final int? tab;
  final bool showDataToggle;

  @override
  State<_PreviewApp> createState() => _PreviewAppState();
}

class _PreviewAppState extends State<_PreviewApp> {
  late PreviewData _data = widget.initialData;

  @override
  Widget build(BuildContext context) => _buildScope(
    individualPreview: widget.individualPreview,
    data: _data,
    tab: widget.tab,
    onData: widget.showDataToggle
        ? (d) {
            writeDataParam(d.name);
            setState(() => _data = d);
          }
        : null,
  );
}

Widget _buildScope({
  bool? individualPreview,
  required PreviewData data,
  int? tab,
  ValueChanged<PreviewData>? onData,
}) {
  final fixtures = previewFixtures(data);
  final individual =
      individualPreview ?? (Uri.base.queryParameters['type'] == 'individual');
  // Browser-only accessibility/error probes; this entry point uses fictional data.
  final probe = individualPreview == null
      ? Uri.base.queryParameters
      : <String, String>{};
  final textScale = double.tryParse(probe['textScale'] ?? '')?.clamp(1.0, 2.5);
  final support = PreviewSupportRepository();
  final concerns = PreviewSupportConcerns();
  final showAdminSupport =
      individualPreview == null &&
      Uri.base.queryParameters['type'] == 'admin-support';
  if (showAdminSupport) {
    concerns.report(
      'app-1',
      'unsafe_request',
      'Fictional preview report: a student received a request for a private meeting.',
    );
  }
  final fakeProfileDs = FakeProfileDataSource();
  fakeProfileDs.rows['prov-1'] = {
    'id': 'prov-1',
    'email': 'ayala.provider@scholaris.ph',
    'full_name': individual ? fixtures.personName : fixtures.orgName,
    'role': 'provider',
    'status': 'active',
    'setup_complete': true,
    'region': 'NCR',
    'provider_type': individual ? 'individual' : 'organization',
    if (individual && fixtures.personGender != null)
      'gender': fixtures.personGender,
  };
  for (final row in fixtures.applicants) {
    fakeProfileDs.rows[row['id'] as String] = row;
  }

  final fakeAppDs = _PreviewApplications(support);
  for (final s in fixtures.scholarships) {
    fakeAppDs.scholarshipIndex[s['id'] as String] = {
      'id': s['id'],
      'title': s['title'],
      'created_by': 'prov-1',
      'award_amount': s['award_amount'],
    };
  }
  for (final a in fixtures.applications) {
    fakeAppDs.insertApplication(a['user_id'] as String, a);
  }

  final fakeScholDs = FakeScholarshipDataSource(fixtures.scholarships);

  return ProviderScope(
    key: ValueKey(data),
    overrides: [
      applicationDocumentsProvider.overrideWith(
        () => _PreviewApplicationDocuments(fakeAppDs, fixtures.documents),
      ),
      verificationRepositoryProvider.overrideWithValue(
        PreviewVerificationRepository(
          actorName: individual
              ? fixtures.personName
              : fixtures.roster
                        .where((m) => m.role == 'org_admin')
                        .firstOrNull
                        ?.fullName ??
                    fixtures.orgName,
          userOf: (id) async => (await fakeAppDs.fetchAllApplications())
              .where((a) => a['id'] == id)
              .firstOrNull?['user_id'] as String?,
          seeds: fixtures.verifications,
        ),
      ),
      // Offline: fictional endorsed rubric rows instead of a Supabase query.
      endorsedEvaluationProvider.overrideWith((ref, id) async {
        if (fixtures.evaluations.isEmpty) return null;
        final rows = await fakeAppDs.fetchAllApplications();
        final app = rows.where((a) => a['id'] == id).firstOrNull;
        return fixtures.evaluations[app?['user_id']];
      }),
      supportConcernRepositoryProvider.overrideWithValue(concerns),
      supportRepositoryProvider.overrideWithValue(support),
      currentProviderTypeProvider.overrideWith(
        (ref) async => individual ? 'individual' : 'organization',
      ),
      organizationRosterProvider.overrideWith((ref) async {
        if (probe['errors'] == 'true') {
          throw StateError('Fictional roster failure');
        }
        return fixtures.roster;
      }),
      organizationActivityLogsProvider.overrideWith((ref) async {
        if (probe['errors'] == 'true') {
          throw StateError('Fictional activity failure');
        }
        return fixtures.activity;
      }),
      organizationMembershipProvider.overrideWith(
        (ref) async => individual
            ? null
            : {
                'user_id': 'prov-1',
                'organization_id': 'prov-1',
                'role': 'org_admin',
              },
      ),
      currentUserIdProvider.overrideWithValue('prov-1'),
      profileRepositoryProvider.overrideWith(
        (ref) => ProfileRepository(
          dataSource: fakeProfileDs,
          currentUserId: () => 'prov-1',
        ),
      ),
      scholarshipRepositoryProvider.overrideWith(
        (ref) => ScholarshipRepository(dataSource: fakeScholDs),
      ),
      applicationRepositoryProvider.overrideWith(
        (ref) => ApplicationRepository(
          dataSource: fakeAppDs,
          currentUserId: () => 'prov-1',
        ),
      ),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        final content = MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: textScale == null ? null : TextScaler.linear(textScale),
            disableAnimations: probe['reducedMotion'] == 'true' ? true : null,
          ),
          child: child!,
        );
        if (onData == null) return content;
        return Stack(
          children: [
            Positioned.fill(child: content),
            Positioned(
              left: 12,
              right: 12,
              bottom: 0,
              child: Align(
                alignment: Alignment.bottomCenter,
                heightFactor: 1,
                child: PreviewDataToggle(value: data, onChanged: onData),
              ),
            ),
          ],
        );
      },
      theme: applyScholarisTypography(
        ThemeData(
          fontFamily: AppTypography.familyFor(14),
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0F4D2E)),
        ),
      ),
      // `?appearance=dark` previews the dark-mode rollout.
      darkTheme: scholarisDarkTheme(),
      themeMode:
          debugPreviewThemeMode ??
          (Uri.base.queryParameters['appearance'] == 'dark'
              ? ThemeMode.dark
              : ThemeMode.light),
      home: showAdminSupport
          ? const Scaffold(body: SupportConcernsScreen())
          : individual
          ? IndividualProviderShell(
              initialIndex: tab ?? int.tryParse(probe['tab'] ?? '') ?? 3,
            )
          : OrgProviderShell(
              initialTab: tab ?? int.tryParse(probe['tab'] ?? '') ?? 8,
            ),
    ),
  );
}

class _PreviewApplications extends FakeApplicationDataSource {
  _PreviewApplications(this.support);
  final PreviewSupportRepository support;
  @override
  Future<Map<String, dynamic>> reviewApplication(
    Map<String, dynamic> params,
  ) async {
    final rows = await fetchAllApplications();
    final app = rows.firstWhere((a) => a['id'] == params['p_application_id']);
    if (app['status'] != params['p_expected_status']) {
      throw StateError('Application changed');
    }
    final action = params['p_action'];
    final status = action == 'approve'
        ? 'approved'
        : action == 'reject'
        ? 'rejected'
        : 'under_review';
    await updateApplicationStatus(app['id'] as String, status);
    if (action == 'approve') {
      await support.recordCommitment(app['id'] as String, 5000000);
    }
    return {...app, 'status': status};
  }
}

/// Fictional file records only; nothing is uploaded or downloaded.
class _PreviewApplicationDocuments extends ApplicationDocumentsNotifier {
  _PreviewApplicationDocuments(this.applications, this.files);
  final _PreviewApplications applications;
  final Map<String, List<String>> files;

  @override
  Future<List<ApplicationDocument>> build(String arg) async {
    if (files.isEmpty) return [];
    final rows = await applications.fetchAllApplications();
    final app = rows.where((a) => a['id'] == arg).firstOrNull;
    final names = files[app?['user_id']] ?? const <String>[];
    return [
      for (var i = 0; i < names.length; i++)
        ApplicationDocument(
          id: '$arg-doc-$i',
          applicationId: arg,
          documentType: 'supporting_document',
          fileName: names[i],
          filePath: 'preview/$arg/${names[i]}',
          fileSizeBytes: 180000 + i * 95000,
          mimeType: 'application/pdf',
          uploadedAt: DateTime.utc(2026, 11, 2 + i),
        ),
    ];
  }
}

/// Test hook: forces the preview theme mode (the URL decides otherwise).
ThemeMode? debugPreviewThemeMode;
