import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:scholaris/core/security/login_lockout_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('only invalid credentials count as password failures', () {
    expect(
      LoginLockoutService.isCredentialFailure(
        const AuthException(
          'Invalid login credentials',
          code: 'invalid_credentials',
        ),
      ),
      isTrue,
    );
    for (final code in [
      'captcha_failed',
      'over_request_rate_limit',
      'email_not_confirmed',
      'unexpected_failure',
    ]) {
      expect(
        LoginLockoutService.isCredentialFailure(
          AuthException('Failure', code: code),
        ),
        isFalse,
      );
    }
    expect(
      LoginLockoutService.isCredentialFailure(
        const AuthException('captcha protection: request disallowed'),
      ),
      isFalse,
    );
    expect(
      LoginLockoutService.isCredentialFailure(
        const AuthException('Invalid login credentials'),
      ),
      isTrue,
    );
  });
  test('failed attempts go through record_login_failure, never a direct insert', () async {
    SharedPreferences.setMockInitialValues({});
    final recorded = Completer<Map<String, dynamic>>();
    var delayStatus = false;
    var directInserts = 0;
    final pending =
        <({Completer<http.Response> response, http.Request request})>[];
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      publishableKey: 'test',
      httpClient: MockClient((request) async {
        if (request.url.path.endsWith('/get_login_lockout_status')) {
          if (delayStatus) {
            final response = Completer<http.Response>();
            pending.add((response: response, request: request));
            return response.future;
          }
          return http.Response(
            '{"is_locked":false,"failed_attempts":0,"locked_until":null}',
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/login_attempts')) {
          directInserts++;
        }
        if (request.url.path.endsWith('/rpc/record_login_failure') &&
            !recorded.isCompleted) {
          recorded.complete(jsonDecode(request.body) as Map<String, dynamic>);
        }
        return http.Response(
          '[]',
          201,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    LoginLockoutService.instance.recordFailedAttempt('test@example.com');
    final params = await recorded.future.timeout(const Duration(seconds: 5));
    expect(params, {'p_email': 'test@example.com'});
    expect(directInserts, 0);
    LoginLockoutService.instance.recordFailedAttempt('test@example.com');
    LoginLockoutService.instance.recordFailedAttempt('test@example.com');
    expect(
      LoginLockoutService.instance.checkLockout('test@example.com').isLocked,
      isTrue,
    );
    expect(
      (await LoginLockoutService.instance.checkLockoutRemote(
        'test@example.com',
      )).isLocked,
      isFalse,
    );
    expect(
      LoginLockoutService.instance.checkLockout('test@example.com').isLocked,
      isFalse,
    );
    delayStatus = true;
    final older = LoginLockoutService.instance.checkLockoutRemote(
      'test@example.com',
    );
    final newer = LoginLockoutService.instance.checkLockoutRemote(
      'test@example.com',
    );
    while (pending.length < 2) {
      await Future<void>.delayed(Duration.zero);
    }
    pending[1].response.complete(
      http.Response(
        '{"is_locked":false,"failed_attempts":0}',
        200,
        request: pending[1].request,
        headers: {'content-type': 'application/json'},
      ),
    );
    expect((await newer).isLocked, isFalse);
    pending[0].response.complete(
      http.Response(
        jsonEncode({
          'is_locked': true,
          'failed_attempts': 3,
          'locked_until': DateTime.now()
              .toUtc()
              .add(const Duration(hours: 8))
              .toIso8601String(),
        }),
        200,
        request: pending[0].request,
        headers: {'content-type': 'application/json'},
      ),
    );
    expect((await older).isLocked, isFalse);
    expect(
      LoginLockoutService.instance.checkLockout('test@example.com').isLocked,
      isFalse,
    );
    await Supabase.instance.dispose();
  });
}
