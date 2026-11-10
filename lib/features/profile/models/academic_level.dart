// lib/features/profile/models/academic_level.dart
//
// Shared rules for senior high and college levels, which grades a student
// entered (the "grade basis"), and the under-18 guardian-consent check.
//
// Owner-approved November 10, 2026: an incoming 1st-year student has no
// college grades yet, so they enter their Grade 12 final average. Senior high
// students (Grade 11 and 12) store their strand in the `course` field.

/// Year-level values stored in `profiles.year_level` for senior high.
const int kGrade11 = 11;
const int kGrade12 = 12;

/// College year levels offered in profile setup and the provider form.
const List<int> kCollegeYearLevels = [1, 2, 3, 4];

/// Senior high year levels.
const List<int> kSeniorHighYearLevels = [kGrade11, kGrade12];

/// DepEd senior high strands, used in place of a college course.
const List<String> kShsStrands = [
  'STEM',
  'ABM',
  'HUMSS',
  'GAS',
  'TVL',
  'Arts and Design',
  'Sports',
];

bool isSeniorHighLevel(int yearLevel) =>
    yearLevel == kGrade11 || yearLevel == kGrade12;

/// Short label such as "Grade 12" or "1st year".
String yearLevelLabel(int yearLevel) => switch (yearLevel) {
  kGrade11 => 'Grade 11',
  kGrade12 => 'Grade 12',
  1 => '1st year',
  2 => '2nd year',
  3 => '3rd year',
  4 => '4th year',
  5 => '5th year',
  _ => 'Year $yearLevel',
};

/// Which grades the entered GPA/average comes from.
enum GpaBasis {
  g10Final('g10_final', 'Grade 10 final average'),
  g11Final('g11_final', 'Grade 11 final average'),
  g12Final('g12_final', 'Grade 12 final average'),
  shsLatestTerm('shs_latest_term', 'Latest semester average (senior high)'),
  collegeLatestTerm('college_latest_term', 'Latest semester GWA (college)'),
  collegeCumulative('college_cumulative', 'Cumulative GWA (all college terms)');

  const GpaBasis(this.code, this.label);
  final String code;
  final String label;

  /// DepEd report-card grades, which are percentages.
  bool get isDepEdGrade => this != collegeLatestTerm && this != collegeCumulative;

  static GpaBasis? fromCode(String? code) {
    for (final b in values) {
      if (b.code == code) return b;
    }
    return null;
  }
}

/// The grade bases that make sense for a year level, most likely first.
/// A 1st-year college student may have no college grades yet, so the Grade 12
/// final average comes first for them.
List<GpaBasis> gpaBasisOptionsFor(int yearLevel) => switch (yearLevel) {
  kGrade11 => const [GpaBasis.g10Final, GpaBasis.shsLatestTerm],
  kGrade12 => const [GpaBasis.g11Final, GpaBasis.shsLatestTerm],
  1 => const [
    GpaBasis.g12Final,
    GpaBasis.collegeLatestTerm,
    GpaBasis.collegeCumulative,
  ],
  _ => const [GpaBasis.collegeLatestTerm, GpaBasis.collegeCumulative],
};

/// Age in whole years on [now].
int ageOn(DateTime birthDate, DateTime now) {
  var age = now.year - birthDate.year;
  if (now.month < birthDate.month ||
      (now.month == birthDate.month && now.day < birthDate.day)) {
    age--;
  }
  return age;
}

/// True when the student is under 18. Unknown birth date is not a minor here;
/// the birth date is required on the first setup step.
bool isMinor(DateTime? birthDate, {DateTime? now}) =>
    birthDate != null && ageOn(birthDate, now ?? DateTime.now()) < 18;
