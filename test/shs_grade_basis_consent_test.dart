// Senior high levels, grade basis and under-18 guardian consent
// (owner-approved November 10, 2026).

import 'package:flutter_test/flutter_test.dart';

import 'package:scholaris/features/profile/models/academic_level.dart';
import 'package:scholaris/features/profile/models/profile_validator.dart';
import 'package:scholaris/features/profile/providers/profile_setup_provider.dart';
import 'package:scholaris/features/profile/repositories/profile_repository.dart';

import 'helpers/fake_profile_data_source.dart';

ProfileSetupNotifier _notifier(FakeProfileDataSource source) =>
    ProfileSetupNotifier(
      ProfileRepository(dataSource: source, currentUserId: () => 'student-a'),
    );

/// A Grade 12 STEM student born 16 years ago.
void _fillMinorShs(ProfileSetupNotifier n) {
  final now = DateTime.now();
  n.setFullName('Juan Dela Cruz');
  n.setNationality('Filipino');
  n.setBirthDate(DateTime(now.year - 16, 1, 1));
  n.setYearLevel(kGrade12);
  n.setCourse('STEM');
  n.setGpaBasis(GpaBasis.g11Final);
  n.setGpa('91');
  n.setMonthlyFamilyIncome('18000');
  n.setRegion('Region VIII');
}

void main() {
  group('academic levels', () {
    test('labels senior high and college levels', () {
      expect(yearLevelLabel(kGrade11), 'Grade 11');
      expect(yearLevelLabel(kGrade12), 'Grade 12');
      expect(yearLevelLabel(1), '1st year');
      expect(yearLevelLabel(4), '4th year');
    });

    test('an incoming freshman is offered the Grade 12 average first', () {
      expect(gpaBasisOptionsFor(1).first, GpaBasis.g12Final);
      expect(gpaBasisOptionsFor(2), isNot(contains(GpaBasis.g12Final)));
      expect(gpaBasisOptionsFor(kGrade11).first, GpaBasis.g10Final);
    });

    test('age and minor checks use the birthday, not just the year', () {
      final now = DateTime(2026, 11, 10);
      expect(isMinor(DateTime(2008, 11, 11), now: now), isTrue);
      expect(isMinor(DateTime(2008, 11, 10), now: now), isFalse);
      expect(isMinor(null, now: now), isFalse);
    });
  });

  group('validator', () {
    const v = ProfileValidator();
    ProfileFieldErrors run({
      int yearLevel = 1,
      String course = 'BSIT',
      String? basis,
      DateTime? birthDate,
      bool consent = false,
      String mobile = '',
    }) => v.validate(
      fullName: 'A',
      nationality: 'Filipino',
      gpa: 90,
      gpaScale: '% Percentage',
      yearLevel: yearLevel,
      course: course,
      monthlyFamilyIncome: '1000',
      incomeUndisclosed: false,
      region: 'NCR',
      birthDate: birthDate,
      checkBirthDate: true,
      gpaBasis: basis,
      checkGpaBasis: true,
      checkGuardian: true,
      guardianName: 'Maria',
      guardianRelationship: 'Mother',
      guardianMobile: mobile,
      guardianConsent: consent,
      now: DateTime(2026, 11, 10),
    );

    test('requires birth date and a grade basis that fits the level', () {
      final e = run(basis: GpaBasis.g10Final.code);
      expect(e.birthDate, isNotNull);
      expect(e.gpaBasis, isNotNull);
      final ok = run(basis: GpaBasis.g12Final.code, birthDate: DateTime(2007));
      expect(ok.isValid, isTrue);
    });

    test('Grade 11 and 12 are valid levels and ask for a strand', () {
      final e = run(yearLevel: kGrade12, course: '', birthDate: DateTime(2000));
      expect(e.yearLevel, isNull);
      expect(e.course, 'Strand is required.');
    });

    test('a minor needs a valid PH mobile and consent', () {
      final minor = DateTime(2010, 1, 1);
      final e = run(basis: GpaBasis.g12Final.code, birthDate: minor, mobile: '123');
      expect(e.guardianMobile, isNotNull);
      expect(e.guardianConsent, isNotNull);
      final ok = run(
        basis: GpaBasis.g12Final.code,
        birthDate: minor,
        mobile: '0917 123 4567',
        consent: true,
      );
      expect(ok.isValid, isTrue);
    });

    test('an adult is never asked for guardian details', () {
      final e = run(basis: GpaBasis.g12Final.code, birthDate: DateTime(2000));
      expect(e.guardianName, isNull);
      expect(e.guardianConsent, isNull);
    });
  });

  group('setup notifier', () {
    test('a DepEd grade basis switches the scale to percentage', () {
      final n = _notifier(FakeProfileDataSource());
      n.setYearLevel(1);
      n.setGpaBasis(GpaBasis.g12Final);
      expect(n.state.gpaScale, '% Percentage');
      n.dispose();
    });

    test('moving between senior high and college clears strand and basis', () {
      final n = _notifier(FakeProfileDataSource());
      n.setYearLevel(kGrade12);
      n.setCourse('STEM');
      n.setGpaBasis(GpaBasis.g11Final);
      n.setYearLevel(kGrade11);
      expect(n.state.course, 'STEM', reason: 'still senior high');
      expect(n.state.gpaBasis, isNull, reason: 'Grade 11 final is not offered');
      n.setYearLevel(1);
      expect(n.state.course, isEmpty);
      n.dispose();
    });

    test('a minor cannot submit without guardian consent', () async {
      final source = FakeProfileDataSource();
      final n = _notifier(source);
      await n.hydrationComplete;
      _fillMinorShs(n);
      expect(await n.submit(), isFalse);
      expect(n.state.fieldErrors!.guardianConsent, isNotNull);
      expect(source.rows, isEmpty);
      n.dispose();
    });

    test('a minor with consent saves guardian details and grade basis', () async {
      final source = FakeProfileDataSource();
      final n = _notifier(source);
      await n.hydrationComplete;
      _fillMinorShs(n);
      n.setGuardianName('Maria Dela Cruz');
      n.setGuardianRelationship('Mother');
      n.setGuardianMobile('0917 123 4567');
      n.setGuardianConsent(true);
      expect(await n.submit(), isTrue);
      final row = source.rows['student-a']!;
      expect(row['year_level'], kGrade12);
      expect(row['course'], 'STEM');
      expect(row['gpa_basis'], 'g11_final');
      expect(row['guardian_name'], 'Maria Dela Cruz');
      expect(row['guardian_mobile'], '0917 123 4567');
      expect(row['guardian_consent_at'], isNotNull);
      n.dispose();
    });

    test('an adult never stores guardian details', () async {
      final source = FakeProfileDataSource();
      final n = _notifier(source);
      await n.hydrationComplete;
      _fillMinorShs(n);
      n.setGuardianName('Leftover');
      n.setBirthDate(DateTime(2000, 1, 1));
      expect(await n.submit(), isTrue);
      final row = source.rows['student-a']!;
      expect(row['guardian_name'], isNull);
      expect(row['guardian_consent_at'], isNull);
      n.dispose();
    });
  });
}
