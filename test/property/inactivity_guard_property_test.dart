// Property tests for InactivityGuard
// (lib/core/security/inactivity_guard.dart).
//
// The guard is a widget, so each property drives it with a controllable clock
// (inactivityClockProvider), an in-memory storage and a counting sign-out,
// using seeded random sequences from the shared property harness.

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/core/security/inactivity_guard.dart';
import 'package:scholaris/core/security/inactivity_storage.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';

import '../helpers/property.dart';

const _userKey = 'inactivity_deadline_student';
const _timeout = Duration(minutes: 15);
const _warning = Duration(minutes: 14);

class _SignedIn extends AuthSessionNotifier {
  @override
  AuthSession? build() => const AuthSession(userId: 'student');
}

class _Storage extends InactivityStorage {
  final Map<String, int> data = {};
  bool failRead = false;
  bool failWrite = false;

  @override
  Future<int?> read(String key) async {
    if (failRead) throw StateError('storage read failure');
    return data[key];
  }

  @override
  Future<void> write(String key, int value) async {
    if (failWrite) throw StateError('storage write failure');
    data[key] = value;
  }

  @override
  Future<void> remove(String key) async => data.remove(key);
}

class _Harness {
  _Harness(this.tester, {DateTime? start})
    : clock = start ?? DateTime(2026, 12, 7, 9);

  final WidgetTester tester;
  DateTime clock;
  final storage = _Storage();
  int signOuts = 0;

  Future<void> mount() async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authSessionProvider.overrideWith(_SignedIn.new),
          inactivityStorageProvider.overrideWithValue(storage),
          inactivityClockProvider.overrideWithValue(() => clock),
          inactivitySignOutProvider.overrideWithValue(() async => signOuts++),
        ],
        child: const MaterialApp(
          home: InactivityGuard(child: Scaffold(body: Text('CHILD'))),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  /// Advances both the injected clock and the fake-async timers.
  Future<void> elapse(Duration d) async {
    clock = clock.add(d);
    await tester.pump(d);
    await tester.pump();
  }

  Future<void> activity() async {
    await tester.tapAt(const Offset(5, 5));
    await tester.pump();
    await tester.pump();
  }

  bool get childVisible => find.text('CHILD').evaluate().isNotEmpty;
  bool get warningShown =>
      find.text('Your session is about to expire').evaluate().isNotEmpty;
  bool get expiredShown =>
      find.text('Your session has expired').evaluate().isNotEmpty;
  bool get storageDialogShown =>
      find.text('Security check unavailable').evaluate().isNotEmpty;
}

void _property(
  String name,
  Future<void> Function(_Harness h, Random r) body, {
  int runs = 20,
}) {
  testWidgets('$name [property]', (tester) async {
    final base = Random(kPropSeed);
    for (var i = 0; i < runs; i++) {
      final seed = base.nextInt(1 << 30);
      try {
        await body(_Harness(tester), Random(seed));
      } catch (error, stack) {
        throw PropertyFailure(
          'Property "$name" failed (PROP_SEED=$kPropSeed, run $i, '
          'sub-seed $seed)\nCause: $error\n$stack',
        );
      }
      await tester.pumpWidget(const SizedBox());
    }
  });
}

void main() {
  _property('activity inside the warning window keeps resetting the deadline', (
    h,
    r,
  ) async {
    await h.mount();
    expect(h.storage.data[_userKey], h.clock.add(_timeout).millisecondsSinceEpoch);
    for (var i = 0; i < intIn(r, 1, 8); i++) {
      await h.elapse(Duration(seconds: intIn(r, 1, _warning.inSeconds - 1)));
      expect(h.warningShown, isFalse);
      await h.activity();
      expect(
        h.storage.data[_userKey],
        h.clock.add(_timeout).millisecondsSinceEpoch,
        reason: 'activity must push the deadline to now + 15 min',
      );
    }
    expect(h.signOuts, 0);
    expect(h.childVisible, isTrue);
  });

  _property('idle timeout boundaries: warn at 14 min, sign out at 15 min', (
    h,
    r,
  ) async {
    await h.mount();
    final idle = pick<Duration>(r, [
      _warning - const Duration(seconds: 1),
      _warning,
      _timeout - const Duration(seconds: 1),
      _timeout,
      Duration(seconds: intIn(r, 0, 1200)),
    ]);
    await h.elapse(idle);
    if (idle < _warning) {
      expect(h.warningShown, isFalse);
      expect(h.signOuts, 0);
    } else if (idle < _timeout) {
      expect(h.warningShown, isTrue);
      expect(h.signOuts, 0);
    } else {
      expect(h.expiredShown, isTrue);
      expect(h.signOuts, 1);
      expect(h.childVisible, isFalse);
    }
  });

  _property('activity after expiry or during warning never resets the timer', (
    h,
    r,
  ) async {
    await h.mount();
    final deadline = h.storage.data[_userKey];
    await h.elapse(_warning + Duration(seconds: intIn(r, 0, 59)));
    expect(h.warningShown, isTrue);
    await h.activity();
    expect(h.storage.data[_userKey], deadline);
    await h.elapse(_timeout);
    expect(h.signOuts, 1);
    await h.activity();
    expect(h.storage.data[_userKey], deadline);
    expect(h.signOuts, 1);
  });

  _property('restored deadline is validated: past / >24h fail closed, else clamped', (
    h,
    r,
  ) async {
    final offset = weighted<Duration>(r, {
      Duration(seconds: -intIn(r, 0, 86400)): 3,
      Duration(hours: 24, seconds: intIn(r, 1, 86400)): 3,
      Duration(seconds: intIn(r, 1, _timeout.inSeconds)): 3,
      Duration(seconds: intIn(r, _timeout.inSeconds + 1, 86400)): 3,
    });
    h.storage.data[_userKey] = h.clock.add(offset).millisecondsSinceEpoch;
    await h.mount();
    final invalid = offset <= Duration.zero || offset > const Duration(hours: 24);
    if (invalid) {
      expect(h.signOuts, 1, reason: 'offset $offset must fail closed');
      expect(h.childVisible, isFalse);
    } else {
      expect(h.signOuts, 0, reason: 'offset $offset is valid');
      expect(h.childVisible, isTrue);
      final stored = h.storage.data[_userKey]!;
      final remaining = DateTime.fromMillisecondsSinceEpoch(stored)
          .difference(h.clock);
      expect(remaining, lessThanOrEqualTo(_timeout), reason: 'clamped to 15m');
    }
  });

  _property('storage read/write errors fail closed and never reset the timer', (
    h,
    r,
  ) async {
    final mode = pick(r, ['read', 'initial-write', 'reset-write']);
    if (mode == 'read') h.storage.failRead = true;
    if (mode == 'initial-write') h.storage.failWrite = true;
    await h.mount();
    if (mode == 'reset-write') {
      expect(h.childVisible, isTrue);
      h.storage.failWrite = true;
      await h.elapse(Duration(seconds: intIn(r, 1, 600)));
      await h.activity();
    }
    expect(h.storageDialogShown, isTrue, reason: 'mode $mode');
    expect(h.childVisible, isFalse, reason: 'content stays concealed');
    final before = Map<String, int>.of(h.storage.data);
    await h.activity();
    await h.elapse(Duration(seconds: intIn(r, 0, 120)));
    expect(h.storage.data, before, reason: 'no write while failed');
    expect(h.childVisible, isFalse);
  });
}
