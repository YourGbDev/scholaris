// lib/features/profile/models/student_profile.dart
//
// Canonical domain object for a student's profile. This is the object the
// future eligibility engine and matching system consume.
//
// Serialization is explicit: every Dart field that differs from the `profiles`
// table column name carries a @JsonKey(name: 'snake_case') so fromJson/toJson
// round-trip a real Supabase row. Nothing is written to Supabase with camelCase
// keys.
//
// Deterministic eligibility inputs (required):
//   - gpa                 (GPA)
//   - yearLevel           (Year Level)
//   - course              (Course)
//   - monthlyFamilyIncome (Household/Family Income)
//   - region              (Location)
//   - nationality         (citizenship-based eligibility)
// Personalization inputs (optional):
//   - fullName, birthDate, gender, school, province, cityMunicipality
// Eligibility modifiers (optional, default false):
//   - hasDisability, isIndigenous

import 'package:freezed_annotation/freezed_annotation.dart';

import 'portfolio.dart';
import 'residency.dart';

part 'student_profile.freezed.dart';
part 'student_profile.g.dart';

/// Coarse income brackets used by the deterministic matching rules. These are
/// derived from [monthlyFamilyIncome] at read time; they are NOT stored.
enum IncomeBracket { low, mid, high }

/// Monthly family income (PHP) below which a family is considered `low`.
const double kLowIncomeThreshold = 25000;

/// Monthly family income (PHP) at or below which a family is considered `mid`.
const double kMidIncomeThreshold = 70000;

/// Philippine regions offered in the location selector. The values are kept
/// stable so scholarship `regions_eligible` entries can match exactly.
const List<String> kPhilippineRegions = [
  'NCR',
  'CAR',
  'Region I',
  'Region II',
  'Region III',
  'Region IV-A (CALABARZON)',
  'MIMAROPA',
  'Region V',
  'Region VI',
  'Region VII',
  'Region VIII',
  'Region IX',
  'Region X',
  'Region XI',
  'Region XII',
  'Region XIII (Caraga)',
  'BARMM',
];

/// Formats a [DateTime] as `yyyy-MM-dd` (matches the `date` DB column format).
String formatDate(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

/// Derives the income bracket from a monthly income, or null when the student
/// did not disclose their income. Null is safe for matching: income-based
/// scholarships simply do not match undisclosed profiles.
IncomeBracket? incomeBracketFor(double? monthlyIncome) {
  if (monthlyIncome == null) return null;
  if (monthlyIncome < kLowIncomeThreshold) return IncomeBracket.low;
  if (monthlyIncome <= kMidIncomeThreshold) return IncomeBracket.mid;
  return IncomeBracket.high;
}

String? incomeBracketName(double? monthlyIncome) =>
    incomeBracketFor(monthlyIncome)?.name;

DateTime? _dateFromJson(Object? value) =>
    value is String && value.isNotEmpty ? DateTime.parse(value) : null;

String? _dateToJson(DateTime? value) =>
    value == null ? null : formatDate(value);

@freezed
abstract class StudentProfile with _$StudentProfile {
  const factory StudentProfile({
    required String id,
    @JsonKey(name: 'full_name') @Default('') String fullName,
    @Default('Filipino') String nationality,
    @JsonKey(name: 'birth_date', fromJson: _dateFromJson, toJson: _dateToJson)
    DateTime? birthDate,
    String? gender,
    @Default('') String region,
    String? province,
    @JsonKey(name: 'city_municipality') String? cityMunicipality,
    // Barangay of residence (migration 0054). Not part of toDbRow(): the
    // column only exists once 0054 is live, so it is saved through
    // residencyDbRow() by the residency editor. Missing column decodes to null.
    @JsonKey(name: 'barangay') String? barangay,
    @Default(0.0) double gpa,
    @JsonKey(name: 'gpa_scale') String? gpaScale,
    // Which grades the GPA comes from (see GpaBasis in academic_level.dart).
    @JsonKey(name: 'gpa_basis') String? gpaBasis,
    // Recorded (not verified) guardian consent for students under 18. Never
    // exposed to providers.
    @JsonKey(name: 'guardian_name') String? guardianName,
    @JsonKey(name: 'guardian_relationship') String? guardianRelationship,
    @JsonKey(name: 'guardian_mobile') String? guardianMobile,
    @JsonKey(name: 'guardian_consent_at') DateTime? guardianConsentAt,
    @JsonKey(name: 'profile_setup_step') @Default(1) int profileSetupStep,
    @JsonKey(name: 'year_level') @Default(1) int yearLevel,
    @Default('') String course,
    String? school,
    @JsonKey(name: 'monthly_family_income') double? monthlyFamilyIncome,
    @JsonKey(name: 'has_disability') @Default(false) bool hasDisability,
    @JsonKey(name: 'is_indigenous') @Default(false) bool isIndigenous,
    @JsonKey(name: 'setup_complete') @Default(false) bool setupComplete,
    // READ-PATH ONLY: `role` is consumed by the router to choose the
    // post-login landing route ('student' → /home flow, 'provider' →
    // /provider-home). It is deliberately absent from toDbRow() so no
    // client write path can clobber it. Missing/NULL rows decode to
    // 'student', keeping the legacy behaviour byte-for-byte.
    @JsonKey(name: 'role') @Default('student') String role,
    @JsonKey(name: 'email') String? email,
    @JsonKey(name: 'status') @Default('active') String status,
    @JsonKey(name: 'created_at') DateTime? createdAt,
    @JsonKey(name: 'updated_at') DateTime? updatedAt,
    // Optional showcase (migration 0053). Never part of toDbRow(): it is
    // saved only through ProfileRepository.saveShowcase, so ordinary profile
    // saves can never clear it. Missing columns decode to empty/false.
    @JsonKey(name: 'bio', fromJson: optionalTextFromJson) String? bio,
    @JsonKey(
      name: 'portfolio_links',
      fromJson: portfolioLinksFromJson,
      toJson: portfolioLinksToJson,
    )
    @Default(<PortfolioLink>[])
    List<PortfolioLink> portfolioLinks,
    @JsonKey(
      name: 'showcase_items',
      fromJson: showcaseItemsFromJson,
      toJson: showcaseItemsToJson,
    )
    @Default(<ShowcaseItem>[])
    List<ShowcaseItem> showcaseItems,
    // Explicit Suggested Scholars opt-in. The database rejects it for
    // students who are not proven adults (RA 10173) and resets it if the
    // profile stops qualifying. Saved only via setDiscoverableBySponsors.
    @JsonKey(name: 'discoverable_by_sponsors', fromJson: boolOrFalseFromJson)
    @Default(false)
    bool discoverableBySponsors,
  }) = _StudentProfile;

  factory StudentProfile.fromJson(Map<String, dynamic> json) =>
      _$StudentProfileFromJson(json);

  const StudentProfile._();

  /// Maps this profile to the snake_case columns the `profiles` table accepts.
  /// System columns (`id`, `created_at`, `updated_at`) are excluded — they are
  /// managed by the database.
  Map<String, dynamic> toDbRow() => {
    'full_name': fullName,
    'birth_date': birthDate == null ? null : formatDate(birthDate!),
    'gender': gender,
    'nationality': nationality,
    'region': region,
    'province': province,
    'city_municipality': cityMunicipality,
    'gpa': gpa,
    'gpa_scale': gradingScaleCode(gpaScale),
    'gpa_basis': gpaBasis,
    'guardian_name': guardianName,
    'guardian_relationship': guardianRelationship,
    'guardian_mobile': guardianMobile,
    // The server replaces this with its own time whenever it changes.
    'guardian_consent_at': guardianConsentAt?.toUtc().toIso8601String(),
    'profile_setup_step': profileSetupStep,
    'year_level': yearLevel,
    'course': course,
    'school': school,
    'monthly_family_income': monthlyFamilyIncome,
    'has_disability': hasDisability,
    'is_indigenous': isIndigenous,
    'setup_complete': setupComplete,
  };

  /// Residency columns for an explicit residency save (requires migration
  /// 0054 for `barangay`). Values are trimmed with internal whitespace
  /// collapsed; blank becomes null, matching the database trigger.
  Map<String, dynamic> residencyDbRow() => {
    'city_municipality': cleanPlaceName(cityMunicipality),
    'barangay': cleanPlaceName(barangay),
  };

  /// Income bracket consumed by the matching engine (derived, never stored).
  String? get incomeBracket => incomeBracketName(monthlyFamilyIncome);
}

/// Persist a scale explicitly; never infer it from the numerical grade.
String? gradingScaleCode(String? value) {
  if (value == null) return null;
  final scale = value.toLowerCase();
  if (scale == 'percentage' || scale.contains('%')) return 'percentage';
  if (scale == 'five_point' || scale.contains('5.0')) return 'five_point';
  if (scale == 'four_point' || scale.contains('4.0')) return 'four_point';
  throw ArgumentError.value(value, 'gpaScale', 'Unsupported grading scale');
}

String gradingScaleLabel(String? value) => switch (gradingScaleCode(value)) {
  'percentage' => '% Percentage',
  'five_point' => '1.0 – 5.0',
  _ => '4.0 Scale',
};
