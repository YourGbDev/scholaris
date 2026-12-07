import '../models/scholarship.dart';
import '../../profile/models/residency.dart';
import '../../profile/models/student_profile.dart';
import 'grade_scale.dart';

/// The profile-vs-scholarship eligibility criteria the engine applies, in its
/// canonical evaluation order. Exposed so other consumers (e.g. the application
/// readiness service) can explain outcomes without re-implementing — and
/// potentially diverging from — the engine's semantics.
///
/// [city] and [barangay] are the LGU residency restrictions (migration 0054):
/// null/empty means any; otherwise the student's stored value must equal one
/// entry ignoring case and extra whitespace (see residency.dart).
enum EligibilityCriterion {
  gpa,
  yearLevel,
  course,
  region,
  city,
  barangay,
  income,
  pwd,
  indigenous,
}

class MatchingEngine {
  List<Scholarship> getEligible(
    StudentProfile student,
    List<Scholarship> all, {
    DateTime? now,
  }) {
    final referenceNow = now ?? DateTime.now();
    return all.where((s) {
      if (!s.isActive) {
        return false;
      }
      if (!s.deadline.isAfter(referenceNow)) {
        return false;
      }
      return failedCriteria(student, s).isEmpty;
    }).toList();
  }

  /// The eligibility criteria [student] fails for [scholarship], in canonical
  /// order; empty when the student qualifies. This is the single definition of
  /// profile-based eligibility — [getEligible] and the readiness service both
  /// derive their verdicts from it.
  static List<EligibilityCriterion> failedCriteria(
    StudentProfile student,
    Scholarship scholarship,
  ) {
    final failed = <EligibilityCriterion>[];
    if (!isGpaEligible(student.gpa, scholarship.minGpa, student.gpaScale)) {
      failed.add(EligibilityCriterion.gpa);
    }
    // Null or empty year levels mean "Any year level": senior high Grades
    // 11-12 and college years 1-5 all qualify.
    final years = scholarship.requiredYearLevels;
    if (years != null && years.isNotEmpty && !years.contains(student.yearLevel)) {
      failed.add(EligibilityCriterion.yearLevel);
    }
    if (scholarship.requiredCourses != null &&
        scholarship.requiredCourses!.isNotEmpty &&
        !scholarship.requiredCourses!.contains(student.course)) {
      failed.add(EligibilityCriterion.course);
    }
    if (scholarship.locationRestriction != null &&
        scholarship.locationRestriction != student.region) {
      failed.add(EligibilityCriterion.region);
    }
    if (!placeMatches(student.cityMunicipality, scholarship.requiredCities)) {
      failed.add(EligibilityCriterion.city);
    }
    if (!placeMatches(student.barangay, scholarship.requiredBarangays)) {
      failed.add(EligibilityCriterion.barangay);
    }
    final income = student.monthlyFamilyIncome;
    final limit = scholarship.maxMonthlyIncome;
    if (limit != null && (income == null || income > limit)) {
      failed.add(EligibilityCriterion.income);
    }
    // Targeted programs: a PWD-only or indigenous-only scholarship requires
    // the matching self-declared profile attribute.
    if (scholarship.forPwd == true && !student.hasDisability) {
      failed.add(EligibilityCriterion.pwd);
    }
    if (scholarship.forIndigenous == true && !student.isIndigenous) {
      failed.add(EligibilityCriterion.indigenous);
    }
    return failed;
  }

  /// Scale-aware GPA check. The cutoff's scale is read from its value (<= 1.75
  /// is a 1.0–5.0 honors cutoff where lower is better, above 5 is a
  /// percentage, otherwise a 4.0 GPA). [studentScale] is the student's stored
  /// `gpa_scale`; when it differs from the cutoff's, both grades are converted
  /// to a percentage equivalent (see grade_scale.dart). Without a scale the
  /// old same-scale comparison applies.
  static bool isGpaEligible(
    double studentGpa,
    double minGpa, [
    String? studentScale,
  ]) =>
      meetsGradeCutoff(studentGpa, minGpa, gradeScaleFromCode(studentScale));

  List<Scholarship> rank(
    List<Scholarship> eligible,
    StudentProfile student,
  ) {
    final ranked = List<Scholarship>.of(eligible);
    ranked.sort((a, b) {
      final deadlineCmp = a.deadline.compareTo(b.deadline);
      if (deadlineCmp != 0) return deadlineCmp;
      return 0;
    });
    return ranked;
  }
}
