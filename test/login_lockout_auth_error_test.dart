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
  test(
      'the lockout stays on this device: failures are never sent to the '
      'server and no shared lockout is read (migration 0049)', () async {
    SharedPreferences.setMockInitialValues({});
    await LoginLockoutService.instance.initPrefs();
    LoginLockoutService.instance.resetState();
    final serverCalls = <String>[];
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      publishableKey: 'test',
      httpClient: MockClient((request) async {
        serverCalls.add(request.url.path);
        return http.Response(
          '[]',
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    const email = 'test@example.com';
    for (var i = 0; i < 3; i++) {
      LoginLockoutService.instance.recordFailedAttempt(email);
    }
    // Three wrong passwords on this device pause sign-in here.
    expect(LoginLockoutService.instance.checkLockout(email).isLocked, isTrue);
    final status =
        await LoginLockoutService.instance.checkLockoutRemote(email);
    expect(status.isLocked, isTrue);
    expect(status.failedAttempts, 3);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(
      serverCalls.where((p) =>
          p.contains('record_login_failure') ||
          p.contains('get_login_lockout_status') ||
          p.endsWith('/login_attempts')),
      isEmpty,
    );
    // A success clears the device lockout and is the only thing recorded.
    LoginLockoutService.instance.recordSuccessfulLogin(email);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(LoginLockoutService.instance.checkLockout(email).isLocked, isFalse);
    expect(serverCalls.single, endsWith('/rpc/record_login_success'));
    LoginLockoutService.instance.resetState();
    await Supabase.instance.dispose();
  });
}
