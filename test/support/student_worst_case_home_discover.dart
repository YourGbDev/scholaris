// Worst-case fixtures for the student Home and Discover break-UI test.

String _inDays(int d) =>
    DateTime.now().add(Duration(days: d)).toIso8601String().split('T').first;

Map<String, dynamic> _row(
  String id,
  String title, {
  String? provider = 'Philippine Nurses Association',
  num? amount,
  int? days = 10,
  List<int>? years = const [1, 2, 3, 4, 5],
  List<String> courses = const [],
  String? location,
  int? slots = 120,
  String? coverage,
  String? frequency,
}) => {
  'id': id,
  'title': title,
  'provider': provider,
  'description': 'Supports students in priority programs.',
  'min_gpa': 3.0,
  'required_year_levels': years,
  'required_courses': courses,
  'location_restriction': location,
  'max_monthly_income': null,
  'for_pwd': false,
  'for_indigenous': false,
  'slots': slots,
  'deadline': days == null ? null : _inDays(days),
  'application_url': 'https://example.org',
  'is_active': true,
  'amount': ?amount,
  'coverage': ?coverage,
  'frequency': ?frequency,
};

final String longTitle =
    'The Extraordinarily Comprehensive National Merit Excellence Leadership '
    'Scholarship Grant Program for Outstanding Students 2027';
final String unbreakable = 'Supercalifragilisticexpialidocious' * 2;

List<Map<String, dynamic>> worstRows() => [
  _row('w1', longTitle,
      provider: 'The Honourable Association of Provincial Governors and Municipal Mayors of the Republic of the Philippines Foundation Inc.',
      amount: 9999999999,
      days: 0,
      courses: ['Bachelor of Science in Information Technology and Computer Engineering'],
      location: 'Autonomous Region in Muslim Mindanao (Bangsamoro)',
      coverage: 'Full tuition, monthly stipend, book allowance, thesis grant and travel',
      frequency: 'per_semester'),
  _row('w2', unbreakable, provider: unbreakable, amount: 9999999999, days: 1),
  _row('w3', 'Peña Niño Scholarship ng Bayan para sa mga Mag-aaral', days: -5),
  _row('w4', '国家优秀学生奖学金计划 — 面向所有大学生的全额资助项目', provider: '教育部基金会', days: 2),
  _row('w5', 'منحة التميز الدراسي الوطنية للطلاب المتفوقين في جميع التخصصات', provider: 'مؤسسة التعليم العالي', days: 3),
  _row('w6', '🎓🎉 Emoji Scholars Grant 🚀✨💸', provider: '🏛️', days: 4),
  _row('w7', 'No amount no provider no years', provider: null, days: 30, years: null, slots: null),
  _row('w8', 'Zero amount', amount: 0, days: 400),
  _row('w9', 'X', provider: 'Y', amount: 1, days: 6),
  for (var i = 0; i < 50; i++)
    _row('m$i', 'Bulk scholarship number $i with a moderately long name', days: 5 + i),
];

List<Map<String, dynamic>> oneRow() => [_row('o1', 'Only Scholarship')];

List<Map<String, dynamic>> emptyRows() => [];

const longStudentName =
    'Maria Concepcion Alessandra Villanueva-Dela Cruz de los Santos Jr';
