// lib/features/scholarships/services/grade_scale.dart
//
// Compares grades across the three scales students use (November 10, 2026):
//   * five_point  — Philippine 1.0–5.0 GWA, where LOWER is better (1.0 best,
//                   3.0 passing).
//   * four_point  — 4.0 GPA, where higher is better.
//   * percentage  — DepEd report cards and many colleges, 60–100.
//
// Scholarships store only a number (min_gpa). Its scale is read from the value
// with the rule matching has always used: <= 1.75 is a 1.0–5.0 honors cutoff,
// above 5 is a percentage, anything else is a 4.0 GPA.
//
// When the student's scale matches the cutoff's, grades are compared exactly.
// Otherwise both are converted to an approximate percentage with the common
// Philippine equivalence tables below. Schools differ slightly, so a close
// call may differ from a school's own table; matching only helps students find
// scholarships and never decides eligibility.

import '../../profile/models/student_profile.dart' show gradingScaleCode;

enum GradeScale { fivePoint, fourPoint, percentage }

/// The student's scale from a stored code (`five_point`) or a setup label
/// (`1.0 – 5.0`), or null when unknown (legacy rows) or unrecognized.
GradeScale? gradeScaleFromCode(String? value) {
  String? code;
  try {
    code = gradingScaleCode(value);
  } on ArgumentError {
    return null;
  }
  return switch (code) {
    'five_point' => GradeScale.fivePoint,
    'four_point' => GradeScale.fourPoint,
    'percentage' => GradeScale.percentage,
    _ => null,
  };
}

/// The scale a scholarship cutoff is written in, read from its value.
GradeScale cutoffScale(double minGpa) {
  if (minGpa > 5) return GradeScale.percentage;
  if (minGpa <= 1.75) return GradeScale.fivePoint;
  return GradeScale.fourPoint;
}

// (grade, approximate percentage) pairs, ordered by grade.
const _fivePointTable = <(double, double)>[
  (1.00, 99),
  (1.25, 96),
  (1.50, 93),
  (1.75, 90),
  (2.00, 87),
  (2.25, 84),
  (2.50, 81),
  (2.75, 78),
  (3.00, 75),
  (5.00, 65),
];

const _fourPointTable = <(double, double)>[
  (1.0, 72),
  (2.0, 77),
  (2.5, 81),
  (3.0, 85),
  (3.5, 90),
  (4.0, 96),
];

double _interpolate(List<(double, double)> table, double x) {
  if (x <= table.first.$1) return table.first.$2;
  if (x >= table.last.$1) return table.last.$2;
  for (var i = 1; i < table.length; i++) {
    final (x0, y0) = table[i - 1];
    final (x1, y1) = table[i];
    if (x <= x1) return y0 + (y1 - y0) * ((x - x0) / (x1 - x0));
  }
  return table.last.$2;
}

/// Approximate percentage equivalent of [grade] on [scale].
double toPercentEquivalent(double grade, GradeScale scale) => switch (scale) {
  GradeScale.percentage => grade,
  GradeScale.fivePoint => _interpolate(_fivePointTable, grade),
  GradeScale.fourPoint => _interpolate(_fourPointTable, grade),
};

/// True when [grade] on [studentScale] meets [minGpa]. A null scale keeps the
/// old same-scale comparison, so legacy profiles behave exactly as before.
bool meetsGradeCutoff(double grade, double minGpa, GradeScale? studentScale) {
  if (grade <= 0) return false;
  if (minGpa <= 0) return true;
  final cut = cutoffScale(minGpa);
  final scale = studentScale ?? (grade > 5 ? GradeScale.percentage : cut);
  if (scale == cut) {
    return scale == GradeScale.fivePoint ? grade <= minGpa : grade >= minGpa;
  }
  // Small tolerance so a grade that converts to the cutoff counts as meeting it.
  return toPercentEquivalent(grade, scale) + 0.01 >=
      toPercentEquivalent(minGpa, cut);
}

/// Short label for a cutoff, written the way students read that scale.
String gradeCutoffLabel(double minGpa) => switch (cutoffScale(minGpa)) {
  GradeScale.percentage => '${minGpa.toStringAsFixed(0)}% avg+',
  GradeScale.fivePoint => 'GWA ${minGpa.toStringAsFixed(2)} or better',
  GradeScale.fourPoint => 'GPA ${minGpa.toStringAsFixed(1)}+',
};
