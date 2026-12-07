// Property tests for closingSoonScholarships (dashboard_provider.dart),
// isClosingSoon and isDeadlinePassed (constants.dart).
//
// NOTE: the real "closing soon" window is 14 days (isClosingSoon(days) is
// days <= 14), not 7. The window is measured with Duration.inDays (truncated
// 24h blocks) while "passed" is calendar-day based, so a deadline exactly
// 15 calendar days out is included late in the day and excluded early in the
// day (documented below, asserted as current behavior).
//
// closingSoonScholarships does not look at Scholarship.isActive; the catalog
// it receives is expected to be pre-filtered. A test pins that behavior.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/features/scholarships/models/scholarship.dart';
import 'package:scholaris/features/scholarships/providers/dashboard_provider.dart';
import 'package:scholaris/shared/utils/constants.dart';

import '../helpers/property.dart';

Scholarship _s(String id, DateTime deadline, {bool isActive = true}) =>
    Scholarship(
      id: id,
      title: id,
      minGpa: 2.0,
      deadline: deadline,
      isActive: isActive,
    );

/// Independent oracle: open on its calendar day, and less than 15 full days
/// away (Duration.inDays <= 14 for non-negative differences).
bool _expectedIncluded(DateTime deadline, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(deadline.year, deadline.month, deadline.day);
  if (day.isBefore(today)) return false;
  return deadline.difference(now) < const Duration(days: 15);
}

final _lo = DateTime(2026, 1, 1);
final _hi = DateTime(2028, 12, 31, 23, 59, 59);

/// Times of day weighted toward the awkward edges.
DateTime _withTimeOfDay(Random r, DateTime date) {
  final t = weighted(r, {
    const Duration(): 2,
    const Duration(hours: 23, minutes: 59, seconds: 59): 2,
    Duration(seconds: intIn(r, 0, 86399)): 4,
  });
  return DateTime(date.year, date.month, date.day).add(t);
}

typedef _World = ({DateTime now, List<Scholarship> catalog});

_World _genWorld(Random r) {
  final now = _withTimeOfDay(r, dateTimeIn(r, _lo, _hi));
  final n = intIn(r, 0, 12);
  final catalog = List.generate(n, (i) {
    final offsetDays = weighted(r, {
      intIn(r, -40, 40): 4,
      pick(r, [-1, 0, 7, 8, 13, 14, 15, 16]): 4,
    });
    final base = DateTime(now.year, now.month, now.day + offsetDays);
    return _s('s$i', _withTimeOfDay(r, base), isActive: r.nextBool());
  });
  return (now: now, catalog: catalog);
}

void main() {
  forAll<_World>(
    'result equals the independent oracle, sorted soonest-first',
    _genWorld,
    (w) {
      final got = closingSoonScholarships(w.catalog, now: w.now);
      final want = w.catalog
          .where((s) => _expectedIncluded(s.deadline, w.now))
          .map((s) => s.id)
          .toSet();
      expect(got.map((s) => s.id).toSet(), want);
      for (var i = 1; i < got.length; i++) {
        expect(
          got[i - 1].deadline.isAfter(got[i].deadline),
          isFalse,
          reason: 'must be sorted by deadline ascending',
        );
      }
    },
    runs: 500,
  );

  forAll<DateTime>(
    'never includes a deadline whose calendar day has passed',
    (r) => _withTimeOfDay(r, dateTimeIn(r, _lo, _hi)),
    (now) {
      final yesterdayLastSecond = DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(const Duration(seconds: 1));
      final got = closingSoonScholarships([
        _s('past', yesterdayLastSecond),
      ], now: now);
      expect(got, isEmpty);
      expect(isDeadlinePassed(yesterdayLastSecond, now: now), isTrue);
    },
  );

  forAll<DateTime>(
    'a deadline earlier today (00:00) is still open and closing soon, '
    'whatever the current time of day',
    (r) => _withTimeOfDay(r, dateTimeIn(r, _lo, _hi)),
    (now) {
      final startOfToday = DateTime(now.year, now.month, now.day);
      expect(isDeadlinePassed(startOfToday, now: now), isFalse);
      expect(
        closingSoonScholarships([_s('today', startOfToday)], now: now),
        hasLength(1),
      );
    },
  );

  forAll<({DateTime now, int k})>(
    'calendar offsets: 0..14 always in, 16+ always out, <0 always out',
    (r) => (
      now: _withTimeOfDay(r, dateTimeIn(r, _lo, _hi)),
      k: weighted(r, {
        intIn(r, 0, 14): 3,
        intIn(r, 16, 60): 2,
        intIn(r, -60, -1): 2,
        pick(r, [7, 8, 14, 16]): 2,
      }),
    ),
    (c) {
      // Latest possible moment of the target day; also check the earliest.
      for (final time in [
        const Duration(),
        const Duration(hours: 23, minutes: 59, seconds: 59),
      ]) {
        final d = DateTime(c.now.year, c.now.month, c.now.day + c.k).add(time);
        final included = closingSoonScholarships([_s('x', d)], now: c.now)
            .isNotEmpty;
        expect(included, c.k >= 0 && c.k <= 14, reason: 'k=${c.k}, time=$time');
      }
    },
    runs: 400,
  );

  test('15 calendar days out depends on the time of day (documented quirk)', () {
    final deadline = DateTime(2026, 6, 16); // 00:00, 15 days after Jun 1
    expect(
      closingSoonScholarships([_s('x', deadline)], now: DateTime(2026, 6, 1)),
      isEmpty,
    );
    expect(
      closingSoonScholarships([
        _s('x', deadline),
      ], now: DateTime(2026, 6, 1, 23, 59, 59)),
      hasLength(1),
    );
  });

  test('7- and 8-day deadlines are both inside the 14-day window', () {
    final now = DateTime(2026, 6, 1, 12);
    expect(
      closingSoonScholarships([
        _s('7', DateTime(2026, 6, 8)),
        _s('8', DateTime(2026, 6, 9)),
      ], now: now),
      hasLength(2),
    );
  });

  test('inactive scholarships are NOT filtered here (catalog is pre-filtered)', () {
    final now = DateTime(2026, 6, 1);
    final got = closingSoonScholarships([
      _s('off', DateTime(2026, 6, 5), isActive: false),
    ], now: now);
    expect(got.map((s) => s.id), ['off']);
  });

  forAll<_World>('never throws, never mutates input order', _genWorld, (w) {
    final before = w.catalog.map((s) => s.id).toList();
    closingSoonScholarships(w.catalog, now: w.now);
    expect(w.catalog.map((s) => s.id).toList(), before);
  });

  forAll<int>('isClosingSoon is a threshold at 14 days', (r) => intIn(r, -100, 100), (
    d,
  ) {
    expect(isClosingSoon(d), d <= 14);
  });
}
