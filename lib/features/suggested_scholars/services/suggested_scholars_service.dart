// lib/features/suggested_scholars/services/suggested_scholars_service.dart
//
// Pure-Dart reverse matching for Suggested Scholars. The database already
// limits candidates to opted-in adults who have not applied or been invited,
// filtered by year level, course, region and eligible schools. This service
// re-applies the shared MatchingEngine rules (adding the scale-aware GPA
// cutoff) so the provider list and the student-side matches never diverge.
//
// Privacy: income, PWD and indigenous criteria are NEVER evaluated here, since
// sponsors cannot see those attributes. When a scholarship uses them they are
// reported as [SuggestedScholarMatch.toConfirmOnApplication] — the student
// confirms them when applying.

import 'package:flutter/foundation.dart';

import '../../profile/models/residency.dart';
import '../../scholarships/models/scholarship.dart';
import '../../scholarships/services/matching_engine.dart';
import '../models/suggested_scholar.dart';

/// Criteria a sponsor can check from academic data alone.
const Set<EligibilityCriterion> kScoutableCriteria = {
  EligibilityCriterion.gpa,
  EligibilityCriterion.yearLevel,
  EligibilityCriterion.course,
  EligibilityCriterion.region,
};

/// LGU residency criteria (migration 0054). The database filters candidates
/// by them, but never returns the scholar's city or barangay to the sponsor,
/// so they cannot be re-checked here. They are reported as matched because
/// every candidate the server returns already meets them.
const Set<EligibilityCriterion> kServerEnforcedCriteria = {
  EligibilityCriterion.city,
  EligibilityCriterion.barangay,
};

@immutable
class SuggestedScholarMatch {
  const SuggestedScholarMatch({
    required this.scholar,
    required this.matchedCriteria,
    required this.toConfirmOnApplication,
  });

  final SuggestedScholar scholar;

  /// Scoutable criteria the scholarship actually restricts and the scholar
  /// meets (e.g. a GPA cutoff, a course list). Unrestricted criteria are
  /// omitted, so this describes real matched requirements only.
  final List<EligibilityCriterion> matchedCriteria;

  /// Sensitive criteria the scholarship uses (income, PWD, indigenous) that
  /// were not evaluated and must be confirmed by the student on application.
  final List<EligibilityCriterion> toConfirmOnApplication;

  @override
  bool operator ==(Object other) =>
      other is SuggestedScholarMatch &&
      other.scholar == scholar &&
      listEquals(other.matchedCriteria, matchedCriteria) &&
      listEquals(other.toConfirmOnApplication, toConfirmOnApplication);

  @override
  int get hashCode => Object.hash(
    scholar,
    Object.hashAll(matchedCriteria),
    Object.hashAll(toConfirmOnApplication),
  );
}

class SuggestedScholarsService {
  const SuggestedScholarsService();

  /// Scholars from [candidates] who meet every scoutable criterion of
  /// [scholarship], in the server's order (most recently updated first).
  /// Empty when the scholarship is inactive or past its deadline. Duplicate
  /// ids are dropped.
  List<SuggestedScholarMatch> match(
    Scholarship scholarship,
    List<SuggestedScholar> candidates, {
    DateTime? now,
  }) {
    if (!isOpen(scholarship, now: now)) return const [];
    final restricted = restrictedCriteria(scholarship);
    final sensitive = [
      for (final c in restricted)
        if (!kScoutableCriteria.contains(c) &&
            !kServerEnforcedCriteria.contains(c))
          c,
    ];
    final seen = <String>{};
    final matches = <SuggestedScholarMatch>[];
    for (final scholar in candidates) {
      if (!seen.add(scholar.id)) continue;
      final failed = MatchingEngine.failedCriteria(
        scholar.toMatchingProfile(),
        scholarship,
      ).where(kScoutableCriteria.contains);
      if (failed.isNotEmpty) continue;
      matches.add(
        SuggestedScholarMatch(
          scholar: scholar,
          matchedCriteria: [
            for (final c in restricted)
              if (kScoutableCriteria.contains(c) ||
                  kServerEnforcedCriteria.contains(c))
                c,
          ],
          toConfirmOnApplication: sensitive,
        ),
      );
    }
    return List.unmodifiable(matches);
  }

  /// Same open-window rule as the database: active, and the deadline is today
  /// or later (date-only comparison in local time).
  static bool isOpen(Scholarship scholarship, {DateTime? now}) {
    if (!scholarship.isActive) return false;
    final today = _dateOnly(now ?? DateTime.now());
    final deadline = _dateOnly(scholarship.deadline);
    return !deadline.isBefore(today);
  }

  /// Criteria [scholarship] actually restricts, in canonical engine order.
  static List<EligibilityCriterion> restrictedCriteria(Scholarship s) => [
    if (s.minGpa > 0) EligibilityCriterion.gpa,
    if (s.requiredYearLevels?.isNotEmpty ?? false)
      EligibilityCriterion.yearLevel,
    if (s.requiredCourses?.isNotEmpty ?? false) EligibilityCriterion.course,
    if (s.locationRestriction != null) EligibilityCriterion.region,
    if (isPlaceRestricted(s.requiredCities)) EligibilityCriterion.city,
    if (isPlaceRestricted(s.requiredBarangays)) EligibilityCriterion.barangay,
    if (s.maxMonthlyIncome != null) EligibilityCriterion.income,
    if (s.forPwd == true) EligibilityCriterion.pwd,
    if (s.forIndigenous == true) EligibilityCriterion.indigenous,
  ];
}

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
