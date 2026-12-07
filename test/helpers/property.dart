// test/helpers/property.dart
//
// Zero-dependency property-based testing harness (pure Dart, dart:math only).
//
// Usage:
//   forAll<int>('abs is non-negative', (r) => intIn(r, -50, 50),
//       (n) => expect(n.abs(), greaterThanOrEqualTo(0)));
//
// Determinism: every run derives from `PROP_SEED` (default 20261207), so CI is
// stable. Replay a failure with
//   flutter test --dart-define=PROP_SEED=<seed from the failure message>
// Explicit regression `seeds` (known-tricky inputs) always run first.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart' show test;

const int kPropSeed = int.fromEnvironment('PROP_SEED', defaultValue: 20261207);

/// Registers a test (call at `main`/`group` level) that runs [prop] against
/// every value in [seeds], then [runs] generated inputs. A failure is rethrown as a [PropertyFailure] naming the seed, the run
/// index (`seed[i]` for explicit seeds) and the input's `toString()`.
void forAll<T>(
  String name,
  T Function(Random) gen,
  void Function(T) prop, {
  int runs = 200,
  int? seed,
  List<T> seeds = const [],
}) {
  test('$name [property]', () {
    final base = seed ?? kPropSeed;
    for (var i = 0; i < seeds.length; i++) {
      _check(name, base, 'seed[$i]', seeds[i], prop);
    }
    final random = Random(base);
    for (var i = 0; i < runs; i++) {
      final input = gen(random);
      _check(name, base, 'run $i', input, prop);
    }
  });
}

void _check<T>(
  String name,
  int seed,
  String label,
  T input,
  void Function(T) prop,
) {
  try {
    prop(input);
  } catch (error, stack) {
    throw PropertyFailure(
      'Property "$name" failed (PROP_SEED=$seed, $label)\n'
      'Input: $input\n'
      'Cause: $error\n$stack',
    );
  }
}

class PropertyFailure implements Exception {
  PropertyFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

// ---------------------------------------------------------------- generators

/// Uniform integer in [min, max] (inclusive).
int intIn(Random r, int min, int max) => min + r.nextInt(max - min + 1);

/// Uniform double in [min, max).
double doubleIn(Random r, double min, double max) =>
    min + r.nextDouble() * (max - min);

/// A uniformly chosen element of [items].
T pick<T>(Random r, List<T> items) => items[r.nextInt(items.length)];

/// An element chosen with probability proportional to its weight.
T weighted<T>(Random r, Map<T, int> weights) {
  final total = weights.values.fold<int>(0, (a, b) => a + b);
  var roll = r.nextInt(total);
  for (final e in weights.entries) {
    if (roll < e.value) return e.key;
    roll -= e.value;
  }
  return weights.keys.last;
}

const String kAlphanumeric =
    'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';

/// A string of [minLen]..[maxLen] characters drawn from [alphabet].
String stringOf(
  Random r, {
  int minLen = 0,
  int maxLen = 12,
  String alphabet = kAlphanumeric,
}) {
  final len = intIn(r, minLen, maxLen);
  return String.fromCharCodes(
    List.generate(len, (_) => alphabet.codeUnitAt(r.nextInt(alphabet.length))),
  );
}

/// A local DateTime between [min] and [max] (inclusive, second precision).
DateTime dateTimeIn(Random r, DateTime min, DateTime max) {
  final span = max.difference(min).inSeconds;
  return min.add(Duration(seconds: span <= 0 ? 0 : r.nextInt(span + 1)));
}
