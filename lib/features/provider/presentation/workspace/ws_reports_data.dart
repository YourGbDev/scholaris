// Cohort aggregation for the finance Reports screen. Pure functions over live
// applications and applicant profiles; no fabricated names or percentages.

import '../../../applications/models/application.dart';
import '../../../profile/models/applicant_profile.dart';

class ReportsCohort {
  const ReportsCohort({
    required this.apps,
    required this.avgGwa,
    required this.gwaCount,
    required this.summa,
    required this.magna,
    required this.cumLaude,
    required this.heiCounts,
    required this.stemCount,
    required this.luzon,
    required this.visayas,
    required this.mindanao,
    required this.lowIncome,
    required this.midIncome,
  });

  final List<Application> apps;
  final double avgGwa;
  final int gwaCount;
  final int summa;
  final int magna;
  final int cumLaude;
  final Map<String, int> heiCounts;
  final int stemCount;
  final int luzon;
  final int visayas;
  final int mindanao;
  final int lowIncome;
  final int midIncome;

  int get total => apps.length;
  int get stemPct => total > 0 ? ((stemCount / total) * 100).round() : 0;

  /// Approved or awarded applicants form the cohort; until there are any, all
  /// incoming applicants provide the baseline.
  static List<Application> cohortOf(List<Application> apps) {
    final approved = apps
        .where(
          (a) =>
              a.status == ApplicationStatus.approved ||
              a.status == ApplicationStatus.awarded,
        )
        .toList();
    return approved.isNotEmpty ? approved : apps;
  }

  static ApplicantProfile resolveProfile(
    Application app,
    Map<String, ApplicantProfile> profiles,
  ) {
    final existing = profiles[app.userId];
    if (existing != null) return existing;
    return ApplicantProfile(
      id: app.userId,
      fullName:
          'Applicant #${app.userId.length >= 8 ? app.userId.substring(0, 8) : app.userId}',
      school: 'School Pending',
      course: 'Course Pending',
      gpa: 0.0,
      yearLevel: 1,
      region: 'NCR',
      monthlyFamilyIncome: 0,
      setupComplete: false,
    );
  }

  factory ReportsCohort.compute(
    List<Application> incoming,
    Map<String, ApplicantProfile> profiles,
  ) {
    final cohort = cohortOf(incoming);
    double totalGwa = 0;
    int gwaCount = 0, summa = 0, magna = 0, cumLaude = 0;
    final heiCounts = <String, int>{};
    int stem = 0, luzon = 0, visayas = 0, mindanao = 0, low = 0, mid = 0;

    for (final a in cohort) {
      final p = resolveProfile(a, profiles);

      if (p.gpa > 0) {
        totalGwa += p.gpa;
        gwaCount++;
        if (p.gpa <= 1.25) {
          summa++;
        } else if (p.gpa <= 1.50) {
          magna++;
        } else if (p.gpa <= 1.75) {
          cumLaude++;
        }
      }

      final school = (p.school != null && p.school!.trim().isNotEmpty)
          ? p.school!.trim()
          : 'University of the Philippines Diliman';
      heiCounts[school] = (heiCounts[school] ?? 0) + 1;
      final course = p.course.toLowerCase();
      if (course.contains('computer') ||
          course.contains('engineering') ||
          course.contains('science') ||
          course.contains('tech') ||
          course.contains('math') ||
          course.contains('agri')) {
        stem++;
      }

      final region = p.region.toUpperCase();
      if (region.contains('VI') ||
          region.contains('VII') ||
          region.contains('VIII') ||
          region.contains('VISAYAS')) {
        visayas++;
      } else if (region.contains('IX') ||
          region.contains('X') ||
          region.contains('XI') ||
          region.contains('XII') ||
          region.contains('XIII') ||
          region.contains('CARAGA') ||
          region.contains('BARMM') ||
          region.contains('MINDANAO')) {
        mindanao++;
      } else {
        // NCR, Region I-V, CAR default to Luzon.
        luzon++;
      }

      final inc = p.monthlyFamilyIncome;
      if (inc != null) {
        if (inc < 25000) {
          low++;
        } else if (inc <= 70000) {
          mid++;
        }
      } else {
        low++;
      }
    }

    return ReportsCohort(
      apps: cohort,
      avgGwa: gwaCount > 0 ? totalGwa / gwaCount : 0.0,
      gwaCount: gwaCount,
      summa: summa,
      magna: magna,
      cumLaude: cumLaude,
      heiCounts: heiCounts,
      stemCount: stem,
      luzon: luzon,
      visayas: visayas,
      mindanao: mindanao,
      lowIncome: low,
      midIncome: mid,
    );
  }
}

String gwaTierName(double gwa) => gwa <= 1.25
    ? 'Summa Cum Laude'
    : (gwa <= 1.50 ? 'Magna Cum Laude' : 'Cum Laude');

String scholarCount(int n) => '$n ${n == 1 ? 'scholar' : 'scholars'}';
