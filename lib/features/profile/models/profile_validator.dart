// lib/features/profile/models/profile_validator.dart
//
// Domain-layer validation for StudentProfile fields. Used by the profile-setup
// provider AND by tests. The UI merely surfaces errors returned here.

import 'academic_level.dart';

/// Per-field validation errors returned by [ProfileValidator].
class ProfileFieldErrors {
  const ProfileFieldErrors({
    this.fullName,
    this.nationality,
    this.birthDate,
    this.gpa,
    this.gpaBasis,
    this.yearLevel,
    this.course,
    this.monthlyFamilyIncome,
    this.region,
    this.guardianName,
    this.guardianRelationship,
    this.guardianMobile,
    this.guardianConsent,
  });

  final String? fullName;
  final String? nationality;
  final String? birthDate;
  final String? gpa;
  final String? gpaBasis;
  final String? yearLevel;
  final String? course;
  final String? monthlyFamilyIncome;
  final String? region;
  final String? guardianName;
  final String? guardianRelationship;
  final String? guardianMobile;
  final String? guardianConsent;

  bool get isValid =>
      fullName == null &&
      nationality == null &&
      birthDate == null &&
      gpa == null &&
      gpaBasis == null &&
      yearLevel == null &&
      course == null &&
      monthlyFamilyIncome == null &&
      region == null &&
      guardianName == null &&
      guardianRelationship == null &&
      guardianMobile == null &&
      guardianConsent == null;

  /// Returns a copy with the given fields replaced.
  ProfileFieldErrors copyWith({
    String? fullName,
    String? nationality,
    String? birthDate,
    String? gpa,
    String? gpaBasis,
    String? yearLevel,
    String? course,
    String? monthlyFamilyIncome,
    String? region,
    String? guardianName,
    String? guardianRelationship,
    String? guardianMobile,
    String? guardianConsent,
  }) =>
      ProfileFieldErrors(
        fullName: fullName ?? this.fullName,
        nationality: nationality ?? this.nationality,
        birthDate: birthDate ?? this.birthDate,
        gpa: gpa ?? this.gpa,
        gpaBasis: gpaBasis ?? this.gpaBasis,
        yearLevel: yearLevel ?? this.yearLevel,
        course: course ?? this.course,
        monthlyFamilyIncome: monthlyFamilyIncome ?? this.monthlyFamilyIncome,
        region: region ?? this.region,
        guardianName: guardianName ?? this.guardianName,
        guardianRelationship: guardianRelationship ?? this.guardianRelationship,
        guardianMobile: guardianMobile ?? this.guardianMobile,
        guardianConsent: guardianConsent ?? this.guardianConsent,
      );
}

/// Pure domain validation. Every method is stateless and testable.
class ProfileValidator {
  const ProfileValidator();

  /// [birthDate], [gpaBasis] and the guardian fields are checked only when
  /// [checkBirthDate] / [checkGpaBasis] / [checkGuardian] are true, so older
  /// callers and tests keep their behavior.
  ProfileFieldErrors validate({
    required String fullName,
    required String nationality,
    required double? gpa,
    required int? yearLevel,
    required String course,
    required String monthlyFamilyIncome,
    required bool incomeUndisclosed,
    required String? region,
    String gpaScale = '4.0 Scale',
    DateTime? birthDate,
    bool checkBirthDate = false,
    String? gpaBasis,
    bool checkGpaBasis = false,
    bool checkGuardian = false,
    String guardianName = '',
    String guardianRelationship = '',
    String guardianMobile = '',
    bool guardianConsent = false,
    DateTime? now,
  }) {
    final minor = checkGuardian && isMinor(birthDate, now: now);
    return ProfileFieldErrors(
      fullName: _fullNameError(fullName),
      nationality: _nationalityError(nationality),
      birthDate: checkBirthDate ? _birthDateError(birthDate, now) : null,
      gpa: _gpaError(gpa, gpaScale),
      gpaBasis: checkGpaBasis ? _gpaBasisError(gpaBasis, yearLevel) : null,
      yearLevel: _yearLevelError(yearLevel),
      course: _courseError(course, yearLevel),
      monthlyFamilyIncome: _incomeError(monthlyFamilyIncome, incomeUndisclosed),
      region: _regionError(region),
      guardianName: minor && guardianName.trim().isEmpty
          ? 'Enter your parent or guardian\'s name.'
          : null,
      guardianRelationship: minor && guardianRelationship.trim().isEmpty
          ? 'Select how they are related to you.'
          : null,
      guardianMobile: minor ? _mobileError(guardianMobile) : null,
      guardianConsent: minor && !guardianConsent
          ? 'Your parent or guardian needs to agree before you continue.'
          : null,
    );
  }

  String? _fullNameError(String v) =>
      v.trim().isEmpty ? 'Enter your full name.' : null;

  String? _nationalityError(String v) =>
      v.trim().isEmpty ? 'Nationality is required.' : null;

  String? _birthDateError(DateTime? birthDate, DateTime? now) {
    if (birthDate == null) return 'Select your date of birth.';
    final age = ageOn(birthDate, now ?? DateTime.now());
    if (age < 12 || age > 100) return 'Check your date of birth.';
    return null;
  }

  String? validateGpa(double? gpa, [String gpaScale = '4.0 Scale']) =>
      _gpaError(gpa, gpaScale);

  String? _gpaError(double? gpa, [String gpaScale = '4.0 Scale']) {
    if (gpa == null) return 'Enter your GPA.';
    final normalizedScale = gpaScale.toLowerCase();
    if (normalizedScale.contains('5.0') ||
        normalizedScale.contains('ph standard') ||
        normalizedScale.contains('1.0 – 5.0') ||
        normalizedScale.contains('1.0 - 5.0')) {
      if (gpa < 1.0 || gpa > 5.0) return 'GPA must be between 1.0 and 5.0.';
      return null;
    }
    if (normalizedScale.contains('%') ||
        normalizedScale.contains('percentage')) {
      if (gpa < 60.0 || gpa > 100.0) {
        return 'Percentage grade must be between 60.0 and 100.0.';
      }
      return null;
    }
    if (gpa < 1.0 || gpa > 4.0) return 'GPA must be between 1.0 and 4.0.';
    return null;
  }

  String? _gpaBasisError(String? code, int? yearLevel) {
    final basis = GpaBasis.fromCode(code);
    if (basis == null) return 'Choose which grades you entered.';
    if (yearLevel != null && !gpaBasisOptionsFor(yearLevel).contains(basis)) {
      return 'Choose which grades you entered.';
    }
    return null;
  }

  String? _yearLevelError(int? yearLevel) {
    if (yearLevel == null ||
        !(isSeniorHighLevel(yearLevel) || (yearLevel >= 1 && yearLevel <= 5))) {
      return 'Select a valid year level.';
    }
    return null;
  }

  String? _courseError(String v, int? yearLevel) {
    if (v.trim().isNotEmpty) return null;
    return yearLevel != null && isSeniorHighLevel(yearLevel)
        ? 'Strand is required.'
        : 'Course is required.';
  }

  String? _mobileError(String v) {
    final digits = v.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return 'Enter their mobile number.';
    // PH mobile: 09XXXXXXXXX or 639XXXXXXXXX.
    final ok = RegExp(r'^(09\d{9}|639\d{9})$').hasMatch(digits);
    return ok ? null : 'Enter an 11-digit mobile number, like 0917 123 4567.';
  }

  String? _incomeError(String input, bool undisclosed) {
    if (undisclosed) return null;
    final value = double.tryParse(input.trim());
    if (value == null) {
      return 'Enter your monthly family income, or choose "Prefer not to say".';
    }
    if (value < 0) return 'Income cannot be negative.';
    return null;
  }

  String? _regionError(String? v) =>
      v == null || v.trim().isEmpty ? 'Select your region.' : null;
}
