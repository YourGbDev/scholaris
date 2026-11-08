// Local presentation review only. Every record below is fictional.
//
// Fakes the admin screens' own queries (directory, programs, payments, audit
// log, analytics). Without these overrides those screens reached for Supabase
// in the preview and could only ever show their error state.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../admin/screens/audit_trail_screen.dart';
import '../../../admin/screens/disbursements_oversight_screen.dart';
import '../../../admin/screens/reports_analytics_screen.dart';
import '../../../features/admin/presentation/admin_scholarships_provider.dart';
import '../../../features/admin/presentation/admin_users_provider.dart';
import '../../../features/applications/models/application.dart';
import '../../../features/profile/models/student_profile.dart';
import '../../../features/scholarships/models/scholarship.dart';

/// Fictional timestamps: [perWeek] counts for the complete weeks before the
/// current one (oldest first), plus [thisWeek] early in the current week.
List<DateTime> _spreadOverWeeks(
  DateTime now,
  List<int> perWeek, {
  required int thisWeek,
}) {
  final local = now.toLocal();
  final monday = DateTime(local.year, local.month, local.day - (local.weekday - 1));
  final dates = <DateTime>[];
  for (var w = 0; w < perWeek.length; w++) {
    final weeksBack = perWeek.length - w;
    for (var k = 0; k < perWeek[w]; k++) {
      dates.add(DateTime(monday.year, monday.month, monday.day - 7 * weeksBack + k % 5, 9 + k % 8));
    }
  }
  for (var k = 0; k < thisWeek; k++) {
    dates.add(monday.add(Duration(minutes: 1 + k)));
  }
  return dates;
}

List<Override> adminDirectoryOverrides({
  required DateTime now,
  required bool errors,
  required List<Scholarship> programs,
  required List<Application> applications,
}) {
  Never fail(String what) => throw StateError('Fictional $what failure');

  final users = <StudentProfile>[
    const StudentProfile(
      id: 'preview-admin',
      fullName: 'Platform owner',
      email: 'owner@scholaris.ph',
      role: 'admin',
      setupComplete: true,
    ),
    const StudentProfile(
      id: 'provider-1',
      fullName: 'Elena Reyes',
      email: 'elena@example.com',
      role: 'provider',
      status: 'pending',
      setupComplete: true,
    ),
    const StudentProfile(
      id: 'provider-2',
      fullName: 'Bukas Foundation',
      email: 'mika@example.com',
      role: 'provider',
      setupComplete: true,
    ),
    for (final (i, s) in const [
      ('Sofia Cruz', 'University of Santo Tomas', 'BS Nursing'),
      ('Miguel Santos', 'Bicol University', 'BS Civil Engineering'),
      ('Andrea Lim', 'Mindanao State University – Iligan Institute of Technology', 'BS Chemistry'),
      ('Paolo Garcia', 'Polytechnic University of the Philippines', 'BS Accountancy'),
      ('Ricardo Gabriel Santos III', 'University of the Philippines Diliman', 'BS Computer Science'),
    ].indexed)
      StudentProfile(
        id: 'student-${i + 1}',
        fullName: s.$1,
        email: '${s.$1.split(' ').first.toLowerCase()}@example.com',
        school: s.$2,
        course: s.$3,
        role: 'student',
        status: i == 4 ? 'deactivated' : 'active',
        setupComplete: i != 3,
        createdAt: now.subtract(Duration(days: 3 + i * 9)),
      ),
  ];

  final allPrograms = [
    ...programs,
    Scholarship(
      id: 'closed-program',
      title: 'Kabataan STEM Grant 2025',
      provider: 'Bukas Foundation',
      createdBy: 'provider-2',
      minGpa: 2,
      deadline: now.subtract(const Duration(days: 30)),
      amount: 20000,
      isActive: false,
    ),
  ];

  final disbursements = [
    for (final (i, d) in const [
      ('released', 'Sofia Cruz', 'student-1', 'Bright Futures Scholarship', 'individual-program', 30000.0),
      ('pending', 'Miguel Santos', 'student-2', 'Bright Futures Scholarship', 'individual-program', 30000.0),
      ('pending', 'Paolo Garcia', 'student-4', 'Bukas Access Award', 'org-program', 50000.0),
      ('failed', 'Andrea Lim', 'student-3', 'Bright Futures Scholarship', 'individual-program', 30000.0),
    ].indexed)
      DisbursementRecord(
        id: 'disb-${i + 1}',
        applicationId: 'application-${i + 1}',
        scholarshipId: d.$5,
        recipientId: d.$3,
        amount: d.$6,
        status: d.$1,
        createdAt: now.subtract(Duration(days: 6 - i)),
        updatedAt: now.subtract(Duration(days: 5 - i)),
        paymentMethod: i.isEven ? 'GCash' : 'Bank transfer',
        referenceNumber: d.$1 == 'released' ? 'REF-2026-00${i + 41}' : null,
        releasedAt: d.$1 == 'released' ? now.subtract(const Duration(days: 4)) : null,
        releasedByName: d.$1 == 'released' ? 'Elena Reyes' : null,
        recipientName: d.$2,
        recipientEmail: '${d.$2.split(' ').first.toLowerCase()}@example.com',
        scholarshipTitle: d.$4,
        providerName: d.$5 == 'org-program' ? 'Bukas Foundation' : 'Elena Reyes',
        notes: d.$1 == 'failed' ? 'Account name did not match the recipient.' : null,
      ),
  ];

  final audit = [
    for (final (i, a) in const [
      ('admin', 'owner@scholaris.ph', 'provider_verify', 'provider', {'decision': 'approved'}),
      ('provider', 'elena@example.com', 'scholarship_create', 'scholarship', {'title': 'Bright Futures Scholarship'}),
      ('provider', 'mika@example.com', 'status_transition_approved', 'application', {'from': 'under_review', 'to': 'approved'}),
      ('admin', 'owner@scholaris.ph', 'user_deactivated', 'profile', {'reason': 'Duplicate account'}),
      ('admin', 'owner@scholaris.ph', 'scholarship_flagged', 'scholarship', {'reason': 'Fee requested from applicants'}),
      ('admin', 'owner@scholaris.ph', 'role_and_status_updated', 'profile', {'role': 'provider', 'status': 'active'}),
    ].indexed)
      AuditLogEntry(
        id: 'audit-${i + 1}',
        actorId: 'actor-$i',
        actorEmail: a.$2,
        actorRole: a.$1,
        action: a.$3,
        targetType: a.$4,
        targetId: 'target-${i + 1}',
        details: a.$5,
        ipAddress: null,
        createdAt: now.subtract(Duration(hours: 3 + i * 7)),
      ),
  ];

  return [
    adminUsersProvider.overrideWith((ref) async => errors ? fail('directory') : users),
    adminScholarshipsProvider.overrideWith(
      (ref) async => errors ? fail('programs') : allPrograms,
    ),
    adminScholarshipDemandProvider.overrideWith((ref) async {
      final counts = <String, int>{};
      for (final a in applications) {
        counts[a.scholarshipId] = (counts[a.scholarshipId] ?? 0) + 1;
      }
      return counts;
    }),
    adminScholarshipProvidersMapProvider.overrideWith(
      (ref) async => {
        'provider-1': {'id': 'provider-1', 'full_name': 'Elena Reyes', 'organization': null, 'role': 'provider'},
        'provider-2': {'id': 'provider-2', 'full_name': 'Bukas Foundation', 'organization': 'Bukas Foundation', 'role': 'provider'},
      },
    ),
    adminDisbursementsProvider.overrideWith(
      (ref) async => errors ? fail('payments') : disbursements,
    ),
    auditTrailLogsProvider.overrideWith((ref) async => errors ? fail('audit') : audit),
    reportsAnalyticsDataProvider.overrideWith((ref) async {
      if (errors) fail('analytics');
      // A fuller fictional platform than the four rows above, so the weekly
      // trends have shape. Every figure on the Analytics page derives from
      // these same dates, so the page agrees with itself. `?data=empty`
      // shows the quiet state a young platform really has.
      final empty = Uri.base.queryParameters['data'] == 'empty';
      final applicationDates = empty
          ? <DateTime>[]
          : _spreadOverWeeks(now, const [2, 3, 1, 4, 6, 5, 8, 7, 9, 12, 10, 14], thisWeek: 3);
      final accountDates = empty
          ? <DateTime>[]
          : _spreadOverWeeks(now, const [4, 2, 3, 5, 3, 6, 4, 7, 9, 6, 8, 11], thisWeek: 2);
      final apps = applicationDates.length;
      final statusCounts = <String, int>{
        'submitted': (apps * 0.35).round(),
        'under_review': (apps * 0.2).round(),
        'approved': (apps * 0.2).round(),
        'awarded': (apps * 0.08).round(),
        'rejected': (apps * 0.12).round(),
      };
      statusCounts['withdrawn'] =
          apps - statusCounts.values.fold(0, (a, b) => a + b);
      final accounts = accountDates.length;
      final roleCounts = <String, int>{
        if (accounts > 0) ...{
          'admin': 1,
          'provider': 6,
          'student': accounts - 7,
        },
      };
      return ReportsAnalyticsData(
        applicationStatusCounts: statusCounts,
        profileRoleCounts: roleCounts,
        totalScholarshipValue: allPrograms.fold(0.0, (sum, p) => sum + p.amount),
        scholarshipCount: allPrograms.length,
        recentAuditLogs: audit.take(5).toList(),
        applicationDates: applicationDates,
        accountDates: accountDates,
      );
    }),
  ];
}
