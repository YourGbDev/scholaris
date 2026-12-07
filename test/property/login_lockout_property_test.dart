// Property tests for LoginLockoutService
// (lib/core/security/login_lockout_service.dart).
//
// The service has no injectable clock, so expiry is exercised through the
// persisted epoch-millisecond (UTC) lockout deadline it reloads from
// SharedPreferences.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/core/security/login_lockout_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/property.dart';

enum _Kind { credential, credentialNoCode, captcha, rateLimit, network, other }

typedef _Event = ({_Kind kind, AuthException error});

_Event _event(Random r) {
  final kind = pick(r, _Kind.values);
  final error = switch (kind) {
    _Kind.credential => const AuthException(
      'Invalid login credentials',
      code: 'invalid_credentials',
    ),
    _Kind.credentialNoCode => const AuthException('Invalid login credentials'),
    _Kind.captcha => pick(r, [
      const AuthException('captcha verification failed', code: 'captcha_failed'),
      const AuthException('captcha protection: request disallowed'),
    ]),
    _Kind.rateLimit => const AuthException(
      'Too many requests',
      code: 'over_request_rate_limit',
    ),
    _Kind.network => AuthException(
      pick(r, ['SocketException: Failed host lookup', 'Connection timed out']),
    ),
    _Kind.other => AuthException(
      stringOf(r, minLen: 1, maxLen: 20),
      code: pick(r, ['email_not_confirmed', 'unexpected_failure', null]),
    ),
  };
  return (kind: kind, error: error);
}

String _email(Random r) => '${stringOf(r, minLen: 1, maxLen: 8)}@example.ph';

Duration _expectedLock(int attempts) {
  if (attempts >= 5) return const Duration(minutes: 60);
  if (attempts == 4) return const Duration(minutes: 15);
  if (attempts == 3) return const Duration(minutes: 5);
  return Duration.zero;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final service = LoginLockoutService.instance;
  late SharedPreferences prefs;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await service.initPrefs();
    prefs = await SharedPreferences.getInstance();
  });
  setUp(service.resetState);

  forAll<List<_Event>>(
    'only credential failures count; lockout starts at exactly 3 and escalates',
    (r) => List.generate(intIn(r, 0, 25), (_) => _event(r)),
    (events) {
      service.resetState();
      const email = 'student@example.ph';
      var credentialFailures = 0;
      for (final e in events) {
        final counts = LoginLockoutService.isCredentialFailure(e.error);
        expect(
          counts,
          e.kind == _Kind.credential || e.kind == _Kind.credentialNoCode,
          reason: '${e.kind} classified wrongly',
        );
        if (counts) {
          credentialFailures++;
          final status = service.recordFailedAttempt(email);
          expect(status.failedAttempts, credentialFailures);
          expect(status.isLocked, credentialFailures >= 3);
          expect(status.remainingTime, _expectedLock(credentialFailures));
        }
        // Non-credential errors never touch the counter or the lock.
        final check = service.checkLockout(email);
        expect(check.failedAttempts, credentialFailures);
        expect(check.isLocked, credentialFailures >= 3);
      }
    },
    runs: 300,
  );

  forAll<String>(
    'lockout is per email and normalized (case / whitespace)',
    _email,
    (email) {
      service.resetState();
      for (var i = 0; i < 3; i++) {
        service.recordFailedAttempt('  ${email.toUpperCase()} ');
      }
      expect(service.isAccountLocked(email), isTrue);
      expect(service.isAccountLocked('other-$email'), isFalse);
      service.recordSuccessfulLoginForTest(email);
    },
  );

  forAll<({int attempts, int agoSeconds})>(
    'an expired UTC deadline unlocks cleanly and keeps the attempt count',
    (r) => (attempts: intIn(r, 3, 9), agoSeconds: intIn(r, 1, 7200)),
    (c) {
      service.resetState();
      const key = 'expired@example.ph';
      final past = DateTime.now().toUtc().subtract(
        Duration(seconds: c.agoSeconds),
      );
      prefs.setInt('lockout_attempts_$key', c.attempts);
      prefs.setInt('lockout_until_$key', past.millisecondsSinceEpoch);
      final status = service.checkLockout(key);
      expect(status.isLocked, isFalse);
      expect(status.remainingTime, Duration.zero);
      expect(status.failedAttempts, c.attempts);
      expect(prefs.getInt('lockout_until_$key'), isNull);
      // Stays unlocked on re-check.
      expect(service.checkLockout(key).isLocked, isFalse);
    },
    runs: 200,
  );

  forAll<({int attempts, int aheadSeconds})>(
    'an unexpired UTC deadline stays locked with a bounded remaining time',
    (r) => (attempts: intIn(r, 3, 9), aheadSeconds: intIn(r, 30, 3600)),
    (c) {
      service.resetState();
      const key = 'active@example.ph';
      final future = DateTime.now().toUtc().add(
        Duration(seconds: c.aheadSeconds),
      );
      prefs.setInt('lockout_attempts_$key', c.attempts);
      prefs.setInt('lockout_until_$key', future.millisecondsSinceEpoch);
      final status = service.checkLockout(key);
      expect(status.isLocked, isTrue);
      expect(status.failedAttempts, c.attempts);
      expect(
        status.remainingTime,
        lessThanOrEqualTo(Duration(seconds: c.aheadSeconds)),
      );
      expect(status.remainingTime, greaterThan(Duration.zero));
      expect(status.lockoutMessage, isNotEmpty);
    },
    runs: 200,
  );
}

extension on LoginLockoutService {
  /// Local clear that avoids the Supabase RPC in `recordSuccessfulLogin`.
  void recordSuccessfulLoginForTest(String email) => resetState();
}
