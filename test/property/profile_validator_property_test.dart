// Property tests for ProfileValidator (profile_validator.dart).
//
// Behavior pinned (read from source): guardian fields are required for EVERY
// minor when checkGuardian is true, regardless of income; income is validated
// independently. Adults are never blocked on guardian fields.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/features/profile/models/academic_level.dart';
import 'package:scholaris/features/profile/models/profile_validator.dart';

import '../helpers/property.dart';

const _v = ProfileValidator();
final _now = DateTime(2026, 6, 15, 12);

const _scales = [
  '4.0 Scale', '1.0 – 5.0', '1.0 - 5.0', 'PH Standard (1.0-5.0)',
  'Percentage', '100%', '', 'weird', '5.0 Scale',
];

DateTime _birthForAge(int years, {int extraDays = 0}) {
  // Birthday `years` ago today, shifted by extraDays (positive = younger).
  return DateTime(_now.year - years, _now.month, _now.day + extraDays);
}

typedef _In = ({
  String name,
  String nationality,
  double? gpa,
  String scale,
  int? year,
  String course,
  String income,
  bool undisclosed,
  String? region,
  DateTime? birth,
  String? basis,
  String gName,
  String gRel,
  String gMobile,
  bool consent,
  bool checkGuardian,
});

String _genIncome(Random r) => weighted(r, {
  '${intIn(r, 0, 500000)}': 3,
  doubleIn(r, 0, 99999).toStringAsFixed(2): 2,
  stringOf(r, maxLen: 6): 2,
  '-${intIn(r, 1, 9999)}': 1,
  '': 1,
  ' 12000 ': 1,
});

String _genMobile(Random r) => weighted(r, {
  '09${stringOf(r, minLen: 9, maxLen: 9, alphabet: '0123456789')}': 3,
  '639${stringOf(r, minLen: 9, maxLen: 9, alphabet: '0123456789')}': 2,
  '0917 123 4567': 1,
  stringOf(r, maxLen: 14, alphabet: '0123456789+- '): 3,
  '': 1,
});

_In _gen(Random r) => (
  name: pick(r, ['', '  ', 'Maria Santos', stringOf(r, maxLen: 30)]),
  nationality: pick(r, ['', 'Filipino', ' ']),
  gpa: weighted<double?>(r, {
    null: 1,
    doubleIn(r, -1, 110): 6,
    pick(r, [1.0, 4.0, 5.0, 60.0, 100.0, 0.99, 100.01]): 3,
  }),
  scale: pick(r, _scales),
  year: weighted<int?>(r, {
    null: 1,
    intIn(r, -2, 8): 3,
    pick(r, [kGrade11, kGrade12, 1, 5]): 3,
  }),
  course: pick(r, ['', 'BSCS', ' ', stringOf(r, maxLen: 8)]),
  income: _genIncome(r),
  undisclosed: r.nextBool(),
  region: pick<String?>(r, [null, '', ' ', 'NCR']),
  birth: weighted<DateTime?>(r, {
    null: 1,
    dateTimeIn(r, DateTime(1900), DateTime(2030)): 3,
    _birthForAge(intIn(r, 5, 30), extraDays: intIn(r, -3, 3)): 5,
  }),
  basis: pick<String?>(r, [null, '', 'bogus', ...GpaBasis.values.map((b) => b.code)]),
  gName: pick(r, ['', ' ', 'Juan Santos']),
  gRel: pick(r, ['', 'Mother', ' ']),
  gMobile: _genMobile(r),
  consent: r.nextBool(),
  checkGuardian: r.nextBool(),
);

ProfileFieldErrors _run(_In i, {DateTime? birth, bool? checkGuardian}) =>
    _v.validate(
      fullName: i.name,
      nationality: i.nationality,
      gpa: i.gpa,
      yearLevel: i.year,
      course: i.course,
      monthlyFamilyIncome: i.income,
      incomeUndisclosed: i.undisclosed,
      region: i.region,
      gpaScale: i.scale,
      birthDate: birth ?? i.birth,
      checkBirthDate: true,
      gpaBasis: i.basis,
      checkGpaBasis: true,
      checkGuardian: checkGuardian ?? i.checkGuardian,
      guardianName: i.gName,
      guardianRelationship: i.gRel,
      guardianMobile: i.gMobile,
      guardianConsent: i.consent,
      now: _now,
    );

bool _guardianClean(ProfileFieldErrors e) =>
    e.guardianName == null &&
    e.guardianRelationship == null &&
    e.guardianMobile == null &&
    e.guardianConsent == null;

void main() {
  test('age boundary: 17y364d is a minor, 18y0d is an adult', () {
    expect(ageOn(_birthForAge(18, extraDays: 1), _now), 17); // 17y364d
    expect(isMinor(_birthForAge(18, extraDays: 1), now: _now), isTrue);
    expect(ageOn(_birthForAge(18), _now), 18);
    expect(isMinor(_birthForAge(18), now: _now), isFalse);
    expect(isMinor(null, now: _now), isFalse);
  });

  forAll<({int years, int extra})>(
    'ageOn / isMinor agree with an independent day-count oracle',
    (r) => (years: intIn(r, 1, 60), extra: intIn(r, -2, 2)),
    (c) {
      final birth = _birthForAge(c.years, extraDays: c.extra);
      // The n-th birthday has been reached iff birth + n years <= now.
      var age = 0;
      while (!DateTime(
        birth.year + age + 1,
        birth.month,
        birth.day,
      ).isAfter(_now)) {
        age++;
      }
      expect(ageOn(birth, _now), age);
      expect(isMinor(birth, now: _now), age < 18);
    },
    runs: 400,
  );

  forAll<_In>('validate never throws', _gen, (i) {
    final e = _run(i);
    expect(e.isValid, isA<bool>());
  }, runs: 500);

  forAll<_In>('minors (guardian check on) need complete guardian consent', _gen, (
    i,
  ) {
    final birth = _birthForAge(intIn(Random(i.toString().hashCode), 12, 17), extraDays: 0);
    final bare = _run(
      (
        name: i.name, nationality: i.nationality, gpa: i.gpa, scale: i.scale,
        year: i.year, course: i.course, income: i.income,
        undisclosed: i.undisclosed, region: i.region, birth: birth,
        basis: i.basis, gName: '', gRel: '', gMobile: '', consent: false,
        checkGuardian: true,
      ),
    );
    expect(bare.guardianName, isNotNull);
    expect(bare.guardianRelationship, isNotNull);
    expect(bare.guardianMobile, isNotNull);
    expect(bare.guardianConsent, isNotNull);
    expect(bare.isValid, isFalse);

    final complete = _run(
      (
        name: i.name, nationality: i.nationality, gpa: i.gpa, scale: i.scale,
        year: i.year, course: i.course, income: i.income,
        undisclosed: i.undisclosed, region: i.region, birth: birth,
        basis: i.basis, gName: 'Juan', gRel: 'Father', gMobile: '09171234567',
        consent: true, checkGuardian: true,
      ),
    );
    expect(_guardianClean(complete), isTrue);
    // Consent alone is not enough when another guardian field is missing.
    final noConsent = _run(
      (
        name: i.name, nationality: i.nationality, gpa: i.gpa, scale: i.scale,
        year: i.year, course: i.course, income: i.income,
        undisclosed: i.undisclosed, region: i.region, birth: birth,
        basis: i.basis, gName: 'Juan', gRel: 'Father', gMobile: '09171234567',
        consent: false, checkGuardian: true,
      ),
    );
    expect(noConsent.guardianConsent, isNotNull);
  }, runs: 300);

  forAll<_In>('adults are never blocked on guardian fields', _gen, (i) {
    final adult = _birthForAge(intIn(Random(i.toString().hashCode), 18, 60));
    final e = _run(i, birth: adult, checkGuardian: true);
    expect(_guardianClean(e), isTrue);
    // Unknown birth date is treated as not-a-minor too.
    final unknown = _v.validate(
      fullName: 'a', nationality: 'b', gpa: 3, yearLevel: 1, course: 'c',
      monthlyFamilyIncome: '1', incomeUndisclosed: false, region: 'r',
      checkGuardian: true, now: _now,
    );
    expect(_guardianClean(unknown), isTrue);
  }, runs: 300);

  forAll<_In>('guardian fields ignored unless checkGuardian is set', _gen, (i) {
    final e = _run(i, birth: _birthForAge(14), checkGuardian: false);
    expect(_guardianClean(e), isTrue);
  });

  forAll<_In>('income error is independent of age and guardian data', _gen, (i) {
    final minor = _run(i, birth: _birthForAge(15), checkGuardian: true);
    final adult = _run(i, birth: _birthForAge(30), checkGuardian: true);
    expect(minor.monthlyFamilyIncome, adult.monthlyFamilyIncome);
    final parsed = double.tryParse(i.income.trim());
    final expectError = !i.undisclosed && (parsed == null || parsed < 0);
    expect(adult.monthlyFamilyIncome != null, expectError);
  }, runs: 400);

  forAll<_In>('GPA error iff outside the scale range', _gen, (i) {
    final e = _run(i);
    final g = i.gpa;
    if (g == null) {
      expect(e.gpa, isNotNull);
      return;
    }
    final s = i.scale.toLowerCase();
    final (lo, hi) = (s.contains('5.0') ||
            s.contains('ph standard') ||
            s.contains('1.0 – 5.0') ||
            s.contains('1.0 - 5.0'))
        ? (1.0, 5.0)
        : (s.contains('%') || s.contains('percentage'))
        ? (60.0, 100.0)
        : (1.0, 4.0);
    expect(e.gpa == null, g >= lo && g <= hi);
  }, runs: 400);

  forAll<_In>('birth date: 12..100 only (when checked)', _gen, (i) {
    final e = _run(i);
    if (i.birth == null) {
      expect(e.birthDate, isNotNull);
    } else {
      final age = ageOn(i.birth!, _now);
      expect(e.birthDate == null, age >= 12 && age <= 100);
    }
  }, runs: 400);
}
