// Property tests for lib/features/scholarships/services/grade_scale.dart.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/features/scholarships/services/grade_scale.dart';

import '../helpers/property.dart';

typedef _Case = ({double grade, double cut, GradeScale? scale});

_Case _genCase(Random r) => (
  grade: weighted(r, {
    doubleIn(r, 0.5, 5.5): 3,
    doubleIn(r, 0.5, 4.2): 3,
    doubleIn(r, 50, 105): 3,
    pick(r, [1.0, 1.75, 3.0, 4.0, 5.0, 75.0, 100.0]): 2,
  }),
  cut: weighted(r, {
    doubleIn(r, 1.0, 1.75): 2,
    doubleIn(r, 1.75, 4.0): 2,
    doubleIn(r, 60, 100): 2,
    pick(r, [1.0, 1.75, 3.0, 4.0, 5.0, 75.0, 100.0, 0.0, -1.0]): 2,
  }),
  scale: pick<GradeScale?>(r, [null, ...GradeScale.values]),
);

void main() {
  group('cutoffScale', () {
    test('boundaries', () {
      expect(cutoffScale(1.0), GradeScale.fivePoint);
      expect(cutoffScale(1.75), GradeScale.fivePoint);
      expect(cutoffScale(1.7501), GradeScale.fourPoint);
      expect(cutoffScale(3.0), GradeScale.fourPoint);
      expect(cutoffScale(4.0), GradeScale.fourPoint);
      expect(cutoffScale(5.0), GradeScale.fourPoint); // 5 is NOT a percentage
      expect(cutoffScale(5.01), GradeScale.percentage);
      expect(cutoffScale(75), GradeScale.percentage);
      expect(cutoffScale(100), GradeScale.percentage);
    });

    forAll<double>(
      'is a monotone step function: five < four < percentage',
      (r) => doubleIn(r, 0, 120),
      (v) {
        final expected = v > 5
            ? GradeScale.percentage
            : v <= 1.75
            ? GradeScale.fivePoint
            : GradeScale.fourPoint;
        expect(cutoffScale(v), expected);
      },
      runs: 400,
    );

    forAll<List<double>>(
      'scale index never decreases (except five-point is the low band)',
      (r) => [doubleIn(r, 1.76, 120), doubleIn(r, 1.76, 120)],
      (p) {
        final lo = p[0] < p[1] ? p[0] : p[1];
        final hi = p[0] < p[1] ? p[1] : p[0];
        // Above 1.75 the order is fourPoint (<=5) then percentage (>5).
        if (cutoffScale(lo) == GradeScale.percentage) {
          expect(cutoffScale(hi), GradeScale.percentage);
        }
      },
    );
  });

  group('toPercentEquivalent', () {
    test('anchors', () {
      expect(toPercentEquivalent(1.0, GradeScale.fivePoint), 99);
      expect(toPercentEquivalent(1.75, GradeScale.fivePoint), 90);
      expect(toPercentEquivalent(3.0, GradeScale.fivePoint), 75);
      expect(toPercentEquivalent(5.0, GradeScale.fivePoint), 65);
      expect(toPercentEquivalent(4.0, GradeScale.fourPoint), 96);
      expect(toPercentEquivalent(75, GradeScale.percentage), 75);
      expect(toPercentEquivalent(100, GradeScale.percentage), 100);
    });

    forAll<double>(
      'five-point: lower grade => higher-or-equal percent (monotone)',
      (r) => doubleIn(r, 0.5, 6),
      (g) {
        final better = toPercentEquivalent(g, GradeScale.fivePoint);
        final worse = toPercentEquivalent(g + 0.25, GradeScale.fivePoint);
        expect(better, greaterThanOrEqualTo(worse));
      },
      runs: 400,
    );

    forAll<double>(
      'four-point: higher grade => higher-or-equal percent (monotone)',
      (r) => doubleIn(r, 0, 4.5),
      (g) {
        expect(
          toPercentEquivalent(g + 0.25, GradeScale.fourPoint),
          greaterThanOrEqualTo(toPercentEquivalent(g, GradeScale.fourPoint)),
        );
      },
      runs: 400,
    );

    forAll<double>(
      'stays inside the table range and is finite',
      (r) => doubleIn(r, -10, 200),
      (g) {
        final five = toPercentEquivalent(g, GradeScale.fivePoint);
        final four = toPercentEquivalent(g, GradeScale.fourPoint);
        expect(five, inInclusiveRange(65, 99));
        expect(four, inInclusiveRange(72, 96));
        expect(toPercentEquivalent(g, GradeScale.percentage), g);
      },
    );
  });

  group('meetsGradeCutoff', () {
    forAll<_Case>('never throws and returns a bool', _genCase, (c) {
      meetsGradeCutoff(c.grade, c.cut, c.scale);
    }, runs: 500);

    forAll<_Case>('non-positive grade never qualifies', _genCase, (c) {
      expect(meetsGradeCutoff(-c.grade.abs(), c.cut, c.scale), isFalse);
      expect(meetsGradeCutoff(0, c.cut, c.scale), isFalse);
    });

    forAll<_Case>('non-positive cutoff always qualifies a positive grade', _genCase, (
      c,
    ) {
      if (c.grade > 0) {
        expect(meetsGradeCutoff(c.grade, -c.cut.abs(), c.scale), isTrue);
        expect(meetsGradeCutoff(c.grade, 0, c.scale), isTrue);
      }
    });

    forAll<double>(
      'same scale five-point: lower-or-equal grade meets the cutoff',
      (r) => doubleIn(r, 1.0, 1.75),
      (cut) {
        expect(meetsGradeCutoff(cut, cut, GradeScale.fivePoint), isTrue);
        expect(
          meetsGradeCutoff(cut + 0.01, cut, GradeScale.fivePoint),
          isFalse,
        );
        expect(
          meetsGradeCutoff(cut - 0.001, cut, GradeScale.fivePoint),
          isTrue,
        );
      },
    );

    forAll<double>(
      'same scale percentage: higher-or-equal grade meets the cutoff',
      (r) => doubleIn(r, 60, 100),
      (cut) {
        expect(meetsGradeCutoff(cut, cut, GradeScale.percentage), isTrue);
        expect(
          meetsGradeCutoff(cut - 0.01, cut, GradeScale.percentage),
          isFalse,
        );
      },
    );

    forAll<double>(
      'same scale four-point: higher-or-equal grade meets the cutoff',
      (r) => doubleIn(r, 1.76, 4.0),
      (cut) {
        expect(meetsGradeCutoff(cut, cut, GradeScale.fourPoint), isTrue);
        expect(
          meetsGradeCutoff(cut - 0.01, cut, GradeScale.fourPoint),
          isFalse,
        );
      },
    );

    forAll<_Case>(
      'monotone: a better grade never loses a cutoff the worse grade met',
      (r) => (
        grade: doubleIn(r, 1.0, 5.0),
        cut: weighted(r, {
          doubleIn(r, 1.0, 1.75): 1,
          doubleIn(r, 1.76, 4.0): 1,
          doubleIn(r, 60, 100): 1,
        }),
        scale: pick<GradeScale?>(r, [GradeScale.fivePoint, GradeScale.fourPoint]),
      ),
      (c) {
        final delta = 0.1;
        // For five-point a LOWER number is better; for four-point higher.
        final better = c.scale == GradeScale.fivePoint
            ? c.grade - delta
            : c.grade + delta;
        if (better <= 0) return;
        if (meetsGradeCutoff(c.grade, c.cut, c.scale)) {
          expect(meetsGradeCutoff(better, c.cut, c.scale), isTrue);
        }
      },
      runs: 500,
    );

    forAll<double>(
      'percentage student: higher percentage never loses a cutoff',
      (r) => doubleIn(r, 60, 99),
      (g) {
        for (final cut in [1.0, 1.75, 3.0, 4.0, 75.0, 90.0]) {
          if (meetsGradeCutoff(g, cut, GradeScale.percentage)) {
            expect(meetsGradeCutoff(g + 1, cut, GradeScale.percentage), isTrue);
          }
        }
      },
    );

    test('boundary values', () {
      expect(meetsGradeCutoff(1.0, 1.75, GradeScale.fivePoint), isTrue);
      expect(meetsGradeCutoff(1.75, 1.75, GradeScale.fivePoint), isTrue);
      expect(meetsGradeCutoff(3.0, 1.75, GradeScale.fivePoint), isFalse);
      expect(meetsGradeCutoff(4.0, 3.0, GradeScale.fourPoint), isTrue);
      expect(meetsGradeCutoff(75, 75, GradeScale.percentage), isTrue);
      expect(meetsGradeCutoff(100, 90, GradeScale.percentage), isTrue);
      // Cross-scale: 1.0 GWA (99%) clears a 4.0 cutoff (96%); 5.0 (65%) does not.
      expect(meetsGradeCutoff(1.0, 4.0, GradeScale.fivePoint), isTrue);
      expect(meetsGradeCutoff(5.0, 4.0, GradeScale.fivePoint), isFalse);
      // Null scale and a >5 grade is read as a percentage.
      expect(meetsGradeCutoff(88, 85, null), isTrue);
    });
  });

  group('gradeCutoffLabel', () {
    forAll<double>('never throws, never empty', (r) => doubleIn(r, 0, 120), (v) {
      expect(gradeCutoffLabel(v), isNotEmpty);
    });
  });
}
