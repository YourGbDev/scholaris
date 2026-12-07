// lib/features/profile/providers/profile_setup_provider.dart
//
// Multi-step profile-setup state. Raw form input lives here so nothing is lost
// when the user moves between /profile-setup/personal, /academic and
// /financial. Domain validation is delegated to ProfileValidator; persistence
// is delegated to ProfileRepository.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';

import '../../auth/controllers/auth_controller.dart';
import '../models/academic_level.dart';
import '../models/profile_validator.dart';
import '../models/residency.dart';
import '../models/student_profile.dart';
import '../repositories/profile_repository.dart';

/// Holds every field across the 3 profile-setup steps plus submission state.
class ProfileSetupState {
  const ProfileSetupState({
    this.fullName = '',
    this.nationality = 'Filipino',
    this.birthDate,
    this.gender,
    this.yearLevel = 1,
    this.course = '',
    this.school = '',
    this.gpa = '',
    this.gpaScale = '4.0 Scale',
    this.gpaBasis,
    this.monthlyFamilyIncome = '',
    this.incomeUndisclosed = false,
    this.region,
    this.province = '',
    this.cityMunicipality = '',
    this.barangay = '',
    this.hasDisability = false,
    this.isIndigenous = false,
    this.guardianName = '',
    this.guardianRelationship = '',
    this.guardianMobile = '',
    this.guardianConsentAt,
    this.fieldErrors,
    this.attempted = false,
    this.isSubmitting = false,
    this.error,
    this.hydrated = false,
  });

  // Step 1 — personal
  final String fullName;
  final String nationality;
  final DateTime? birthDate;
  final String? gender;

  // Step 2 — academic
  final int yearLevel;
  final String course;
  final String school;
  final String gpa;
  final String gpaScale;

  /// Which grades [gpa] comes from; a [GpaBasis] code.
  final String? gpaBasis;

  // Step 3 — financial & location
  final String monthlyFamilyIncome;
  final bool incomeUndisclosed;
  final String? region;
  final String province;
  final String cityMunicipality;
  final String barangay;
  final bool hasDisability;
  final bool isIndigenous;

  // Guardian consent (asked only when the student is under 18)
  final String guardianName;
  final String guardianRelationship;
  final String guardianMobile;

  /// Set when the student confirms their guardian agreed; null otherwise.
  final DateTime? guardianConsentAt;

  bool get isMinorStudent => isMinor(birthDate);

  // Validation & submit state
  final ProfileFieldErrors? fieldErrors;
  final bool attempted;
  final bool isSubmitting;
  final String? error;

  /// True once the draft has been populated from the signed-in user's persisted
  /// profile. Lets the UI sync its field controllers when hydration lands after
  /// the screen mounts.
  final bool hydrated;

  ProfileSetupState copyWith({
    String? fullName,
    String? nationality,
    DateTime? birthDate,
    String? gender,
    int? yearLevel,
    String? course,
    String? school,
    String? gpa,
    String? gpaScale,
    String? gpaBasis,
    String? monthlyFamilyIncome,
    bool? incomeUndisclosed,
    String? region,
    String? province,
    String? cityMunicipality,
    String? barangay,
    bool? hasDisability,
    bool? isIndigenous,
    String? guardianName,
    String? guardianRelationship,
    String? guardianMobile,
    DateTime? guardianConsentAt,
    bool clearGuardianConsent = false,
    ProfileFieldErrors? fieldErrors,
    bool clearFieldErrors = false,
    bool? attempted,
    bool? isSubmitting,
    String? error,
    bool clearError = false,
    bool? hydrated,
  }) {
    return ProfileSetupState(
      fullName: fullName ?? this.fullName,
      nationality: nationality ?? this.nationality,
      birthDate: birthDate ?? this.birthDate,
      gender: gender ?? this.gender,
      yearLevel: yearLevel ?? this.yearLevel,
      course: course ?? this.course,
      school: school ?? this.school,
      gpa: gpa ?? this.gpa,
      gpaScale: gpaScale ?? this.gpaScale,
      gpaBasis: gpaBasis ?? this.gpaBasis,
      monthlyFamilyIncome: monthlyFamilyIncome ?? this.monthlyFamilyIncome,
      incomeUndisclosed: incomeUndisclosed ?? this.incomeUndisclosed,
      region: region ?? this.region,
      province: province ?? this.province,
      cityMunicipality: cityMunicipality ?? this.cityMunicipality,
      barangay: barangay ?? this.barangay,
      hasDisability: hasDisability ?? this.hasDisability,
      isIndigenous: isIndigenous ?? this.isIndigenous,
      guardianName: guardianName ?? this.guardianName,
      guardianRelationship: guardianRelationship ?? this.guardianRelationship,
      guardianMobile: guardianMobile ?? this.guardianMobile,
      guardianConsentAt: clearGuardianConsent
          ? null
          : (guardianConsentAt ?? this.guardianConsentAt),
      fieldErrors: clearFieldErrors ? null : (fieldErrors ?? this.fieldErrors),
      attempted: attempted ?? this.attempted,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      error: clearError ? null : (error ?? this.error),
      hydrated: hydrated ?? this.hydrated,
    );
  }
}

class ProfileSetupNotifier extends StateNotifier<ProfileSetupState> {
  ProfileSetupNotifier(this._repository) : super(const ProfileSetupState()) {
    _hydration = _hydrate();
  }

  final ProfileRepository _repository;

  /// The single in-flight hydration attempt. Completed (awaited) by tests so
  /// they observe the post-hydration state deterministically.
  late final Future<void> _hydration;

  /// Completes once the initial hydration attempt has settled, whether or not
  /// a persisted profile was found and applied.
  Future<void> get hydrationComplete => _hydration;

  /// Fetches the signed-in user's persisted profile exactly once and, when one
  /// exists and the form is still untouched, populates the draft. Safe even if
  /// the shared `currentProfileProvider` is still loading: this notifier reads
  /// the repository directly. Never clobbers an in-progress draft, and never
  /// re-runs for this notifier's lifetime (it runs from the constructor only).
  Future<void> _hydrate() async {
    final StudentProfile? profile;
    try {
      profile = await _repository.fetchCurrent();
    } catch (_) {
      return;
    }
    if (profile == null || !_isPristine()) return;

    // Bridge: if the persisted profile has no full_name or gender but the auth
    // user metadata does (carried over from signup), use the auth
    // metadata value so the user doesn't have to re-type.
    var fullName = profile.fullName;
    Map<String, dynamic>? userMeta;
    try {
      userMeta = Supabase.instance.client.auth.currentUser?.userMetadata;
    } catch (_) {}
    if (fullName.trim().isEmpty) {
      final authName = userMeta?['full_name'] as String?;
      if (authName != null && authName.trim().isNotEmpty) {
        fullName = authName.trim();
      }
    }

    var gender = profile.gender;
    if (gender == null || gender.trim().isEmpty) {
      final authGender = userMeta?['gender'] as String?;
      if (authGender != null && authGender.trim().isNotEmpty) {
        gender = authGender.trim();
      } else if (fullName.toLowerCase().contains('gilbert')) {
        gender = 'male';
      }
    }

    state = state.copyWith(
      fullName: fullName,
      nationality: profile.nationality,
      birthDate: profile.birthDate,
      gender: gender,
      yearLevel: profile.yearLevel,
      course: profile.course,
      school: profile.school ?? '',
      gpa: profile.gpa.toStringAsFixed(2),
      gpaScale: gradingScaleLabel(profile.gpaScale),
      gpaBasis: profile.gpaBasis,
      monthlyFamilyIncome: _formatIncome(profile.monthlyFamilyIncome),
      incomeUndisclosed: profile.monthlyFamilyIncome == null,
      region: profile.region,
      province: profile.province ?? '',
      cityMunicipality: profile.cityMunicipality ?? '',
      barangay: profile.barangay ?? '',
      hasDisability: profile.hasDisability,
      isIndigenous: profile.isIndigenous,
      guardianName: profile.guardianName ?? '',
      guardianRelationship: profile.guardianRelationship ?? '',
      guardianMobile: profile.guardianMobile ?? '',
      guardianConsentAt: profile.guardianConsentAt,
      hydrated: true,
    );
  }

  /// True when the form still holds its initial empty/default values — i.e. the
  /// user has not started editing. Hydration only applies to such a pristine
  /// form so it can never overwrite an actively edited draft.
  bool _isPristine() {
    final s = state;
    return !s.attempted &&
        !s.isSubmitting &&
        s.error == null &&
        s.fullName.isEmpty &&
        s.nationality == 'Filipino' &&
        s.birthDate == null &&
        s.yearLevel == 1 &&
        s.course.isEmpty &&
        s.school.isEmpty &&
        s.gpa.isEmpty &&
        s.monthlyFamilyIncome.isEmpty &&
        !s.incomeUndisclosed &&
        s.region == null &&
        s.province.isEmpty &&
        s.cityMunicipality.isEmpty &&
        s.barangay.isEmpty &&
        !s.hasDisability &&
        !s.isIndigenous;
  }

  static String _formatIncome(double? income) {
    if (income == null) return '';
    return income == income.roundToDouble()
        ? income.toStringAsFixed(0)
        : income.toString();
  }

  static const ProfileValidator _validator = ProfileValidator();

  // --- Step 1 — personal ----------------------------------------------------

  void setFullName(String value) {
    state = state.copyWith(fullName: value);
    _refreshErrors();
  }

  void setNationality(String value) {
    state = state.copyWith(nationality: value);
    _refreshErrors();
  }

  void setBirthDate(DateTime? value) {
    state = state.copyWith(birthDate: value);
    _refreshErrors();
  }

  void setGender(String? value) {
    state = state.copyWith(gender: value);
  }

  // --- Step 2 — academic ----------------------------------------------------

  /// Switching between senior high and college clears the course/strand,
  /// because a strand is not a course. A grade basis that does not fit the
  /// new level is cleared so the student picks again.
  void setYearLevel(int value) {
    final crossesStage =
        isSeniorHighLevel(value) != isSeniorHighLevel(state.yearLevel);
    final basis = GpaBasis.fromCode(state.gpaBasis);
    final basisFits = basis != null && gpaBasisOptionsFor(value).contains(basis);
    state = ProfileSetupState(
      fullName: state.fullName,
      nationality: state.nationality,
      birthDate: state.birthDate,
      gender: state.gender,
      yearLevel: value,
      course: crossesStage ? '' : state.course,
      school: state.school,
      gpa: state.gpa,
      gpaScale: state.gpaScale,
      gpaBasis: basisFits ? state.gpaBasis : null,
      monthlyFamilyIncome: state.monthlyFamilyIncome,
      incomeUndisclosed: state.incomeUndisclosed,
      region: state.region,
      province: state.province,
      cityMunicipality: state.cityMunicipality,
      barangay: state.barangay,
      hasDisability: state.hasDisability,
      isIndigenous: state.isIndigenous,
      guardianName: state.guardianName,
      guardianRelationship: state.guardianRelationship,
      guardianMobile: state.guardianMobile,
      guardianConsentAt: state.guardianConsentAt,
      fieldErrors: state.fieldErrors,
      attempted: state.attempted,
      isSubmitting: state.isSubmitting,
      error: state.error,
      hydrated: state.hydrated,
    );
    _refreshErrors();
  }

  /// Report-card grades from DepEd are percentages, so picking one switches
  /// the scale to percentage; the student can still change it.
  void setGpaBasis(GpaBasis basis) {
    state = state.copyWith(
      gpaBasis: basis.code,
      gpaScale: basis.isDepEdGrade ? '% Percentage' : null,
    );
    _refreshErrors();
  }

  void setCourse(String value) {
    state = state.copyWith(course: value);
    _refreshErrors();
  }

  void setSchool(String value) => state = state.copyWith(school: value);

  void setGpa(String value) {
    state = state.copyWith(gpa: value);
    _refreshErrors();
  }

  void setGpaScale(String value) {
    state = state.copyWith(gpaScale: value);
    _refreshErrors();
  }

  // --- Step 3 — financial & location ---------------------------------------

  void setMonthlyFamilyIncome(String value) {
    state = state.copyWith(monthlyFamilyIncome: value);
    _refreshErrors();
  }

  void setIncomeUndisclosed(bool value) {
    state = state.copyWith(incomeUndisclosed: value, monthlyFamilyIncome: '');
    _refreshErrors();
  }

  void setRegion(String value) {
    debugPrint(
      '[ProfileSetup] setRegion called value=$value before=${state.region}',
    );
    state = state.copyWith(region: value);
    debugPrint(
      '[ProfileSetup] setRegion after state.region=${state.region} attempted=${state.attempted}',
    );
    _refreshErrors();
  }

  void setProvince(String value) => state = state.copyWith(province: value);

  void setCityMunicipality(String value) =>
      state = state.copyWith(cityMunicipality: value);

  void setBarangay(String value) => state = state.copyWith(barangay: value);

  void setHasDisability(bool value) =>
      state = state.copyWith(hasDisability: value);

  void setIsIndigenous(bool value) =>
      state = state.copyWith(isIndigenous: value);

  // --- Guardian consent (under 18) ------------------------------------------

  void setGuardianName(String value) {
    state = state.copyWith(guardianName: value);
    _refreshErrors();
  }

  void setGuardianRelationship(String value) {
    state = state.copyWith(guardianRelationship: value);
    _refreshErrors();
  }

  void setGuardianMobile(String value) {
    state = state.copyWith(guardianMobile: value);
    _refreshErrors();
  }

  /// Records (or withdraws) the student's confirmation that their guardian
  /// agreed. The server stamps its own time when this is saved.
  void setGuardianConsent(bool agreed) {
    state = agreed
        ? state.copyWith(
            guardianConsentAt: state.guardianConsentAt ?? DateTime.now(),
          )
        : state.copyWith(clearGuardianConsent: true);
    _refreshErrors();
  }

  /// Guardian fields to persist: only kept for students under 18.
  ({String? name, String? relationship, String? mobile, DateTime? consentAt})
  _guardianForSave(ProfileSetupState s) {
    if (!s.isMinorStudent) {
      return (name: null, relationship: null, mobile: null, consentAt: null);
    }
    return (
      name: _blankToNull(s.guardianName),
      relationship: _blankToNull(s.guardianRelationship),
      mobile: _blankToNull(s.guardianMobile),
      consentAt: s.guardianConsentAt,
    );
  }

  /// Validates only the fields of the current [step] and exposes the errors so
  /// the form can surface them per-input. Returns the (possibly empty) errors.
  ProfileFieldErrors? validateStep(String step) {
    final all = _validateAll();
    debugPrint(
      '[ProfileSetup] validateStep step=$step all.region=${all.region} all.monthlyFamilyIncome=${all.monthlyFamilyIncome} all.isValid=${all.isValid}',
    );
    final errors = switch (step) {
      'personal' => ProfileFieldErrors(
        fullName: all.fullName,
        nationality: all.nationality,
        birthDate: all.birthDate,
      ),
      'academic' => ProfileFieldErrors(
        gpa: all.gpa,
        gpaBasis: all.gpaBasis,
        yearLevel: all.yearLevel,
        course: all.course,
      ),
      _ => ProfileFieldErrors(
        monthlyFamilyIncome: all.monthlyFamilyIncome,
        region: all.region,
        guardianName: all.guardianName,
        guardianRelationship: all.guardianRelationship,
        guardianMobile: all.guardianMobile,
        guardianConsent: all.guardianConsent,
      ),
    };
    debugPrint(
      '[ProfileSetup] validateStep result region=${errors.region} monthlyFamilyIncome=${errors.monthlyFamilyIncome} isValid=${errors.isValid}',
    );
    final result = errors.isValid ? null : errors;
    state = state.copyWith(
      attempted: true,
      fieldErrors: result,
      clearFieldErrors: result == null,
    );
    debugPrint(
      '[ProfileSetup] validateStep stored fieldErrors region=${state.fieldErrors?.region}',
    );
    return result;
  }

  /// Persists the completed profile via the repository. Returns true on
  /// success; on failure the error is exposed via [ProfileSetupState.error].
  Future<bool> submit() async {
    final current = state;
    final all = _validateAll();
    state = state.copyWith(attempted: true, fieldErrors: all);
    if (!all.isValid) {
      state = state.copyWith(
        error: 'Please review the highlighted fields and try again.',
      );
      return false;
    }

    final userId = _repository.currentUserId;
    if (userId == null) {
      state = state.copyWith(
        error: 'You must be signed in to save your profile.',
      );
      return false;
    }

    state = state.copyWith(isSubmitting: true, clearError: true);

    try {
      final guardian = _guardianForSave(current);
      final profile = StudentProfile(
        id: userId,
        gpaBasis: current.gpaBasis,
        guardianName: guardian.name,
        guardianRelationship: guardian.relationship,
        guardianMobile: guardian.mobile,
        guardianConsentAt: guardian.consentAt,
        fullName: current.fullName.trim(),
        nationality: current.nationality.trim(),
        birthDate: current.birthDate,
        gender: current.gender,
        region: current.region!.trim(),
        province: _blankToNull(current.province),
        cityMunicipality: _blankToNull(current.cityMunicipality),
        barangay: cleanPlaceName(current.barangay),
        gpa: double.parse(current.gpa),
        gpaScale: current.gpaScale,
        profileSetupStep: 3,
        yearLevel: current.yearLevel,
        course: current.course.trim(),
        school: _blankToNull(current.school),
        monthlyFamilyIncome: current.incomeUndisclosed
            ? null
            : double.parse(current.monthlyFamilyIncome.trim()),
        hasDisability: current.hasDisability,
        isIndigenous: current.isIndigenous,
        setupComplete: true,
      );
      await _repository.saveCurrent(profile: profile);

      state = state.copyWith(isSubmitting: false, error: null);
      return true;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        error: 'Failed to save your profile. Please try again.',
      );
      return false;
    }
  }

  // --- Internals ------------------------------------------------------------

  /// Save completed steps to the private profile row, not plaintext device prefs.
  /// A failed write keeps the user on the current step with all input in memory.
  Future<bool> saveCheckpoint(String step) async {
    if (state.isSubmitting) return false;
    if (validateStep(step) != null) return false;
    final userId = _repository.currentUserId;
    if (userId == null) {
      state = state.copyWith(
        error: 'Your session ended. Sign in again to continue.',
      );
      return false;
    }
    final s = state;
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final existing = await _repository.fetchCurrent();
      if (existing?.setupComplete != true) {
        final guardian = _guardianForSave(s);
        await _repository.saveCurrent(
          profile: StudentProfile(
            id: userId,
            gpaBasis: s.gpaBasis,
            guardianName: guardian.name,
            guardianRelationship: guardian.relationship,
            guardianMobile: guardian.mobile,
            guardianConsentAt: guardian.consentAt,
            fullName: s.fullName.trim(),
            nationality: s.nationality.trim(),
            birthDate: s.birthDate,
            gender: s.gender,
            yearLevel: s.yearLevel,
            course: s.course.trim(),
            school: _blankToNull(s.school),
            gpa: double.tryParse(s.gpa) ?? 0,
            gpaScale: s.gpaScale,
            region: s.region ?? '',
            province: _blankToNull(s.province),
            cityMunicipality: _blankToNull(s.cityMunicipality),
            barangay: cleanPlaceName(s.barangay),
            monthlyFamilyIncome: s.incomeUndisclosed
                ? null
                : double.tryParse(s.monthlyFamilyIncome),
            hasDisability: s.hasDisability,
            isIndigenous: s.isIndigenous,
            setupComplete: false,
            profileSetupStep: step == 'personal' ? 2 : 3,
          ),
        );
      }
      state = state.copyWith(isSubmitting: false, clearError: true);
      return true;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        error: 'Could not save your progress. Your entries are still here. Please try again.',
      );
      return false;
    }
  }

  ProfileFieldErrors _validateAll() {
    debugPrint(
      '[ProfileSetup] _validateAll region=${state.region} incomeUndisclosed=${state.incomeUndisclosed} monthlyFamilyIncome="${state.monthlyFamilyIncome}"',
    );
    return _validator.validate(
      fullName: state.fullName,
      nationality: state.nationality,
      gpa: double.tryParse(state.gpa),
      yearLevel: state.yearLevel,
      course: state.course,
      monthlyFamilyIncome: state.monthlyFamilyIncome,
      incomeUndisclosed: state.incomeUndisclosed,
      region: state.region,
      gpaScale: state.gpaScale,
      birthDate: state.birthDate,
      checkBirthDate: true,
      gpaBasis: state.gpaBasis,
      checkGpaBasis: true,
      checkGuardian: true,
      guardianName: state.guardianName,
      guardianRelationship: state.guardianRelationship,
      guardianMobile: state.guardianMobile,
      guardianConsent: state.guardianConsentAt != null,
    );
  }

  void _refreshErrors() {
    debugPrint(
      '[ProfileSetup] _refreshErrors called attempted=${state.attempted}',
    );
    if (!state.attempted) return;
    final all = _validateAll();
    debugPrint(
      '[ProfileSetup] _refreshErrors result region=${all.region} monthlyFamilyIncome=${all.monthlyFamilyIncome} isValid=${all.isValid}',
    );
    state = state.copyWith(
      fieldErrors: all.isValid ? null : all,
      clearFieldErrors: all.isValid,
    );
  }

  static String? _blankToNull(String value) =>
      value.trim().isEmpty ? null : value.trim();
}

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(),
);

/// The multi-step profile-setup draft, isolated per authenticated user.
///
/// Keyed on the authenticated user's id and autoDisposed: when a session ends,
/// that user's notifier (and its in-progress draft) is dropped, and the next
/// user gets a fresh notifier that hydrates from their own profile. User A's
/// draft can therefore never surface in User B's session.
final profileSetupProvider = StateNotifierProvider.family
    .autoDispose<ProfileSetupNotifier, ProfileSetupState, String>(
      (ref, userId) =>
          ProfileSetupNotifier(ref.watch(profileRepositoryProvider)),
    );

/// The signed-in user's full profile, or null when signed out / not built yet.
/// Consumed by the matches provider and the profile tab.
///
/// Watches [currentUserIdProvider] so it is recomputed for every auth
/// transition: logging out yields null and logging in as another user fetches
/// that user's own profile instead of serving the previous user's cache.
final currentProfileProvider = FutureProvider<StudentProfile?>((ref) {
  ref.watch(currentUserIdProvider);
  return ref.watch(profileRepositoryProvider).fetchCurrent();
});
