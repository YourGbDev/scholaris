// Property tests for formatPeso / formatCompactPeso (lib/shared/utils/constants.dart).
//
// Found by these tests: formatCompactPeso(999500) used to render "₱1000k"
// (and 1,999,999 rendered "₱2.0M"). Fixed in constants.dart.
//
// Also found: formatPeso mis-grouped NEGATIVE amounts (-100 -> "₱-,100")
// because the minus sign counted as a digit. Now "-₱100"; "-0" normalizes to
// "₱0". Negative coverage lives in the 'negative amounts' tests below.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/shared/utils/constants.dart';

import '../helpers/property.dart';

final _grouped = RegExp(r'^₱(0|[1-9]\d{0,2}(,\d{3})*)$');

double _genAmount(Random r) => weighted(r, {
  doubleIn(r, 0, 1000): 2,
  doubleIn(r, 0, 1e6): 3,
  doubleIn(r, 0, 1e9): 2,
  pick(r, [0.0, 0.4, 0.5, 0.6, 999.0, 999.5, 999.6, 1000.0, 1499.0, 1500.0,
      999499.0, 999500.0, 999999.0, 1000000.0, 1949999.0, 1950000.0,
      1999999.0, 2e6, 12345678.0]): 5,
});

void main() {
  group('formatPeso', () {
    forAll<double>('valid 3-digit comma grouping, never "-0"', _genAmount, (a) {
      final s = formatPeso(a);
      expect(s, matches(_grouped));
      expect(s.contains('-'), isFalse);
    }, runs: 500);

    forAll<double>('round-trips to the rounded amount', _genAmount, (a) {
      final digits = formatPeso(a).substring(1).replaceAll(',', '');
      expect(int.parse(digits), a.round());
    }, runs: 500);

    forAll<double>('monotone digits count', _genAmount, (a) {
      expect(
        formatPeso(a * 10).length,
        greaterThanOrEqualTo(formatPeso(a).length),
      );
    });

    forAll<double>('negative amounts: "-₱" + grouped digits, no "-₱0"', (r) {
      return -_genAmount(r);
    }, (a) {
      final s = formatPeso(a);
      if (a.round() == 0) {
        expect(s, '₱0');
      } else {
        expect(s, startsWith('-'));
        expect(s.substring(1), matches(_grouped));
        expect(s, isNot(contains('-,')));
        expect(s, isNot(contains('₱-')));
        expect(formatPeso(-a), s.substring(1));
      }
    }, runs: 500, seeds: [-0.0, -0.4, -0.5, -100.0, -999.0, -1000.0, -1234567.0]);

    test('boundaries', () {
      expect(formatPeso(-100), '-₱100');
      expect(formatPeso(-1000), '-₱1,000');
      expect(formatPeso(-0.0), '₱0');
      expect(formatPeso(0), '₱0');
      expect(formatPeso(999), '₱999');
      expect(formatPeso(1000), '₱1,000');
      expect(formatPeso(999999), '₱999,999');
      expect(formatPeso(1000000), '₱1,000,000');
      expect(formatPeso(-0.4), '₱0');
    });
  });

  group('formatCompactPeso', () {
    final compact = RegExp(r'^₱(\d{1,3}(,\d{3})*|\d{1,3}k|\d+(\.\d)?M)$');

    forAll<double>('matches an expected compact shape, never "-0"', _genAmount, (
      a,
    ) {
      final s = formatCompactPeso(a);
      expect(s, matches(compact));
      expect(s.contains('-'), isFalse);
      expect(s.contains('.0'), isFalse, reason: 'trailing ".0" is noise');
    }, runs: 500);

    forAll<double>('never shows 1000k or more in thousands', _genAmount, (a) {
      final s = formatCompactPeso(a);
      if (s.endsWith('k')) {
        final n = int.parse(s.substring(1, s.length - 1));
        expect(n, inInclusiveRange(1, 999));
      }
    }, runs: 500);

    forAll<double>('value is within rounding error of the input', _genAmount, (
      a,
    ) {
      final s = formatCompactPeso(a);
      double shown;
      double tolerance;
      if (s.endsWith('M')) {
        shown = double.parse(s.substring(1, s.length - 1)) * 1e6;
        tolerance = 50000; // one decimal of millions rounds to the nearest 0.1M
      } else if (s.endsWith('k')) {
        shown = double.parse(s.substring(1, s.length - 1)) * 1e3;
        tolerance = 500;
      } else {
        shown = double.parse(s.substring(1).replaceAll(',', ''));
        tolerance = 0.5;
      }
      expect((shown - a).abs(), lessThanOrEqualTo(tolerance + 1e-6));
    }, runs: 500);

    forAll<double>('non-decreasing in magnitude order of unit', _genAmount, (a) {
      // k < M ordering: any M result must come from >= 999,500.
      final s = formatCompactPeso(a);
      if (s.endsWith('M')) expect(a, greaterThanOrEqualTo(999500));
      if (s.endsWith('k')) {
        expect(a, inInclusiveRange(1000, 999500));
      }
    });

    test('regression: 999,500 and 1,999,999 roll over cleanly', () {
      expect(formatCompactPeso(999500), '₱1M');
      expect(formatCompactPeso(999499), '₱999k');
      expect(formatCompactPeso(999999), '₱1M');
      expect(formatCompactPeso(1999999), '₱2M');
      expect(formatCompactPeso(1500000), '₱1.5M');
      expect(formatCompactPeso(150000), '₱150k');
      expect(formatCompactPeso(1000), '₱1k');
      expect(formatCompactPeso(999), '₱999');
    });
  });
}
