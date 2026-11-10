// Cross-scale grade matching (November 10, 2026): a student's grade is
// compared on its own scale, not as a raw number against any cutoff.

import 'package:flutter_test/flutter_test.dart';

import 'package:scholaris/features/profile/models/student_profile.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/features/scholarships/services/grade_scale.dart';
import 'package:scholaris/features/scholarships/services/matching_engine.dart';

void main() {
  group('cutoff scale is read from the value', () {
    test('honors, 4.0 and percentage cutoffs', () {
      expect(cutoffScale(1.75), GradeScale.fivePoint);
      expect(cutoffScale(3.0), GradeScale.fourPoint);
      expect(cutoffScale(85), GradeScale.percentage);
    });
  });

  group('the bugs this fixes', () {
    test('a strong 1.0-5.0 student meets a 4.0-scale cutoff', () {
      // 1.5 GWA ~ 93%; 3.0 GPA ~ 85%. The raw comparison said 1.5 < 3.0.
      expect(MatchingEngine.isGpaEligible(1.5, 3.0, 'five_point'), isTrue);
    });

    test('a 91% senior high student meets a 1.75 GWA cutoff', () {
      // The raw comparison checked 91 <= 1.75.
      expect(MatchingEngine.isGpaEligible(91, 1.75, 'percentage'), isTrue);
    });

    test('a 70% student no longer passes a 3.0 GPA cutoff', () {
      // The raw comparison checked 70 >= 3.0.
      expect(MatchingEngine.isGpaEligible(70, 3.0, 'percentage'), isFalse);
    });

    test('a weak 1.0-5.0 grade does not pass a 4.0-scale cutoff', () {
      // 2.75 GWA ~ 78% is below 3.0 GPA ~ 85%. 2.5 GWA ~ 81% does meet
      // 2.0 GPA ~ 77%. 3.0 GWA ~ 75% is below 3.5 GPA ~ 90%, which the raw
      // comparison (3.0 < 3.5) only got right by accident.
      expect(MatchingEngine.isGpaEligible(2.75, 3.0, 'five_point'), isFalse);
      expect(MatchingEngine.isGpaEligible(2.5, 2.0, 'five_point'), isTrue);
      expect(MatchingEngine.isGpaEligible(3.0, 3.5, 'five_point'), isFalse);
    });
  });

  group('same scale stays exact', () {
    test('1.0-5.0 lower is better', () {
      expect(MatchingEngine.isGpaEligible(1.75, 1.75, 'five_point'), isTrue);
      expect(MatchingEngine.isGpaEligible(1.76, 1.75, 'five_point'), isFalse);
    });
    test('percentage and 4.0 higher is better', () {
      expect(MatchingEngine.isGpaEligible(85, 85, 'percentage'), isTrue);
      expect(MatchingEngine.isGpaEligible(84.9, 85, 'percentage'), isFalse);
      expect(MatchingEngine.isGpaEligible(3.0, 3.0, 'four_point'), isTrue);
    });
  });

  group('safe defaults', () {
    test('no grade never matches; no cutoff always does', () {
      expect(MatchingEngine.isGpaEligible(0, 85, 'percentage'), isFalse);
      expect(MatchingEngine.isGpaEligible(90, 0, 'percentage'), isTrue);
    });
    test('unknown scale keeps the old raw comparison', () {
      expect(MatchingEngine.isGpaEligible(1.25, 1.75), isTrue);
      expect(MatchingEngine.isGpaEligible(3.5, 3.0), isTrue);
      expect(MatchingEngine.isGpaEligible(92, 85), isTrue);
    });
    test('setup labels are understood as well as stored codes', () {
      expect(gradeScaleFromCode('% Percentage'), GradeScale.percentage);
      expect(gradeScaleFromCode('1.0 – 5.0'), GradeScale.fivePoint);
      expect(gradeScaleFromCode('four_point'), GradeScale.fourPoint);
      expect(gradeScaleFromCode('something else'), isNull);
      expect(gradeScaleFromCode(null), isNull);
    });
  });

  test('cutoff labels read the way each scale is written', () {
    expect(gradeCutoffLabel(1.75), 'GWA 1.75 or better');
    expect(gradeCutoffLabel(3.0), 'GPA 3.0+');
    expect(gradeCutoffLabel(85), '85% avg+');
  });

  test('the senior high demo scholarship matches a 91% Grade 12 student', () {
    final student = StudentProfile(
      id: 's',
      gpa: 91,
      gpaScale: 'percentage',
      yearLevel: 12,
      course: 'STEM',
      region: 'Region VIII',
      monthlyFamilyIncome: 18000,
    );
    final tanglaw = Scholarship(
      id: 't',
      title: 'Tanglaw Senior High Scholarship',
      minGpa: 85,
      requiredYearLevels: const [11, 12],
      deadline: DateTime.now().add(const Duration(days: 30)),
      isActive: true,
    );
    expect(MatchingEngine.failedCriteria(student, tanglaw), isEmpty);
  });
}
