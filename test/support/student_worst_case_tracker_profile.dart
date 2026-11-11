// Worst-case fixtures for the student Tracker, Profile, Scholarship detail and
// Application detail break-UI stress test.

import 'package:scholaris/features/applications/models/application_document.dart';
import 'package:scholaris/features/profile/models/student_profile.dart';

import '../helpers/fake_application_data_source.dart';

const String kLongTitle =
    'Presidential Excellence Scholarship for Outstanding Interdisciplinary '
    'Research Innovators in Science, Technology, Engineering and Mathematics';

final String kUnbreakable60 = 'W' * 60;
final String kLongEmail =
    '${'verylongemailaddress' * 3}@extremelylongdomainnameexample.edu.ph';
const String kNonLatin =
    'Beca de Excelencia Académica Niño 奖学金 منحة دراسية للطلاب 🎓🎉';

String _deadline(Duration d) =>
    DateTime.now().add(d).toIso8601String().split('T').first;

/// Scholarship rows (production schema) covering the worst-case matrix.
List<Map<String, dynamic>> worstCaseScholarshipRows() => [
  {
    'id': 'sch-long',
    'title': kLongTitle,
    'provider':
        'The Very Long Named Foundation for the Advancement of Higher '
        'Education and Research in the Republic of the Philippines Inc.',
    'description': List.filled(
      12,
      'This scholarship supports outstanding students across many programs.',
    ).join(' '),
    'min_gpa': 4.0,
    'required_year_levels': [1, 2, 3, 4, 5],
    'required_courses': [
      for (var i = 0; i < 24; i++)
        'Bachelor of Science in Interdisciplinary Studies Track ${i + 1}',
    ],
    'location_restriction':
        'Region IV-A (CALABARZON) / MIMAROPA / Region V / Region VI / Region VII',
    'max_monthly_income': 9999999999,
    'for_pwd': true,
    'for_indigenous': true,
    'slots': 999999999,
    'deadline': _deadline(const Duration(days: 3)),
    'application_url': 'https://example.com/${'a' * 120}',
    'is_active': true,
    'amount': 9999999999,
    'coverage':
        'Tuition + Allowance + Books + Laptop + Housing + Travel + Stipend',
    'frequency': 'per_semester',
  },
  {
    'id': 'sch-unbreakable',
    'title': 'Grant $kUnbreakable60',
    'provider': kUnbreakable60,
    'description': kUnbreakable60 * 3,
    'min_gpa': 1.0,
    'required_year_levels': [1],
    'required_courses': [kUnbreakable60],
    'location_restriction': kUnbreakable60,
    'max_monthly_income': 1,
    'for_pwd': false,
    'for_indigenous': false,
    'slots': 1,
    'deadline': _deadline(const Duration(days: 400)),
    'application_url': null,
    'is_active': true,
    'amount': 9999999999,
    'coverage': kUnbreakable60,
    'frequency': 'one_time',
  },
  {
    'id': 'sch-intl',
    'title': kNonLatin,
    'provider': 'Fundación Ñandú 基金会 مؤسسة 🌏',
    'description': 'Descripción larga con ñ, 中文说明, وصف عربي 😀 emoji 🎉🎉🎉',
    'min_gpa': 2.5,
    'required_year_levels': [2, 3],
    'required_courses': ['Ingeniería Informática', '计算机科学', 'علوم الحاسوب'],
    'location_restriction': 'Región de Ñuble',
    'max_monthly_income': 15000,
    'for_pwd': false,
    'for_indigenous': false,
    'slots': 10,
    'deadline': _deadline(const Duration(days: 30)),
    'application_url': null,
    'is_active': true,
    'amount': 25000,
    'coverage': 'Matrícula + 生活费',
    'frequency': 'annual',
  },
  {
    // Minimal: no provider, description, amount 0, "no deadline" (far future).
    'id': 'sch-min',
    'title': 'A',
    'provider': null,
    'description': null,
    'min_gpa': 0.0,
    'required_year_levels': null,
    'required_courses': null,
    'location_restriction': null,
    'max_monthly_income': null,
    'for_pwd': false,
    'for_indigenous': false,
    'slots': null,
    'deadline': '9999-12-31',
    'application_url': null,
    'is_active': true,
    'amount': 0,
    'coverage': '',
    'frequency': 'annual',
  },
  {
    'id': 'sch-past',
    'title': 'Expired Scholarship With Past Deadline',
    'provider': 'Old Provider',
    'description': 'Closed.',
    'min_gpa': 3.0,
    'required_year_levels': [1, 2, 3, 4],
    'required_courses': <String>[],
    'location_restriction': null,
    'max_monthly_income': null,
    'for_pwd': false,
    'for_indigenous': false,
    'slots': 5,
    'deadline': '2001-01-01',
    'application_url': null,
    'is_active': true,
    'amount': 100000,
    'coverage': 'Tuition',
    'frequency': 'annual',
  },
];

const List<String> kAllStatuses = [
  'draft',
  'submitted',
  'under_review',
  'approved',
  'rejected',
  'withdrawn',
  'awarded',
];

/// Seeds [count] applications for [userId], cycling scholarships and statuses.
Future<void> seedApplications(
  FakeApplicationDataSource ds,
  String userId,
  int count, {
  List<String>? scholarshipIds,
  List<String>? statuses,
  String? notes,
}) async {
  final ids =
      scholarshipIds ??
      worstCaseScholarshipRows().map((r) => r['id'] as String).toList();
  final sts = statuses ?? kAllStatuses;
  for (var i = 0; i < count; i++) {
    await ds.insertApplication(userId, {
      'user_id': userId,
      'scholarship_id': ids[i % ids.length],
      'status': sts[i % sts.length],
      'notes': notes,
      'applied_at': DateTime(2026, 8, 1 + i % 27).toUtc().toIso8601String(),
    });
  }
}

List<ApplicationDocument> worstCaseDocuments(String applicationId, int n) => [
  for (var i = 0; i < n; i++)
    ApplicationDocument(
      id: 'doc-$i',
      applicationId: applicationId,
      documentType: i.isEven ? 'transcript' : 'certificate_of_registration',
      fileName: i % 3 == 0
          ? '${'transcript_of_records_final_final_v2_' * 4}.pdf'
          : i % 3 == 1
          ? '${'W' * 80}.pdf'
          : 'Niño 成绩单 كشف الدرجات 🎓.pdf',
      filePath: 'x/y/z',
      fileSizeBytes: i == 0 ? 99999999999 : 1024 * (i + 1),
      mimeType: 'application/pdf',
      uploadedAt: DateTime(2026, 8, 1),
    ),
];

class WorstProfile {
  const WorstProfile(this.name, this.profile);
  final String name;
  final StudentProfile profile;
}

List<WorstProfile> worstProfiles() => [
  WorstProfile(
    'long-name-60',
    StudentProfile(
      id: 'user-a',
      fullName:
          'Maria Cristina Esperanza Dela Cruz-Santos de los Reyes y Ocampo',
      region: 'Region IV-A (CALABARZON)',
      province: 'Camarines Norte Province of the Philippines',
      cityMunicipality: 'San Pedro de Alcantara de la Nueva Ciudad Real',
      gpa: 3.99,
      yearLevel: 5,
      course:
          'Bachelor of Science in Computer Engineering major in Embedded Systems and Robotics',
      school:
          'Polytechnic University of the Philippines Sta. Mesa Manila Main Campus Extension',
      monthlyFamilyIncome: 9999999999,
      hasDisability: true,
      isIndigenous: true,
      setupComplete: true,
      email: kLongEmail,
    ),
  ),
  const WorstProfile(
    'one-letter',
    StudentProfile(id: 'user-a', fullName: 'X', setupComplete: true),
  ),
  WorstProfile(
    'unbreakable',
    StudentProfile(
      id: 'user-a',
      fullName: 'A' * 60,
      course: 'C' * 60,
      school: 'S' * 70,
      region: 'R' * 50,
      setupComplete: true,
      email: kLongEmail,
    ),
  ),
  const WorstProfile(
    'non-latin',
    StudentProfile(
      id: 'user-a',
      fullName: 'Niño Ñoño 王小明 أحمد محمد 🎓🎉',
      course: 'Ingeniería 计算机科学 علوم الحاسوب',
      school: 'Universidad de Ñuble 大学 جامعة 🏫',
      region: 'NCR',
      gpa: 3.2,
      yearLevel: 2,
      setupComplete: true,
    ),
  ),
  const WorstProfile(
    'empty-fields',
    StudentProfile(id: 'user-a', fullName: '', setupComplete: false),
  ),
];
