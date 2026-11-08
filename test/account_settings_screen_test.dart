// Widget tests for Day 14 — the Account Settings screen.
//
// The screen is rendered inside a ProviderScope with:
//   * the auth session boundary overridden to a controllable notifier, so the
//     email / verification state comes through the REAL providers the app
//     uses (currentUserEmailProvider / emailConfirmedProvider);
//   * the account repository overridden to a fake-data-source-backed
//     repository, so resend and change-password flows run without network.
//
// No live Supabase involved.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:scholaris/features/account/presentation/account_settings_screen.dart';
import 'package:scholaris/features/account/providers/account_provider.dart';
import 'package:scholaris/features/account/repositories/account_repository.dart';
import 'package:scholaris/features/auth/controllers/auth_controller.dart';
import 'helpers/fake_account_data_source.dart';

/// Controllable auth session notifier mirroring the real boundary's state
/// shape. The initial session is returned from build() so it is bound before
/// any widget reads it.
class _TestAuthNotifier extends AuthSessionNotifier {
  _TestAuthNotifier({
    required this.userId,
    required this.email,
    required this.emailConfirmed,
  });

  final String userId;
  final String? email;
  final bool emailConfirmed;

  @override
  AuthSession? build() => AuthSession(
        userId: userId,
        email: email,
        emailConfirmed: emailConfirmed,
      );
}

class _FakeRevocationFailureRepository extends AccountRepository {
  _FakeRevocationFailureRepository({
    required super.dataSource,
    required super.currentUserId,
    required super.currentUserEmail,
  });

  @override
  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
    String? captchaToken,
  }) async {
    await super.changePassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
      captchaToken: captchaToken,
    );
    return false;
  }
}

class _Harness {
  _Harness({bool emailConfirmed = true, String? email = 'a@b.com', bool revocationSucceeds = true})
      : auth = _TestAuthNotifier(
          userId: 'user-a',
          email: email,
          emailConfirmed: emailConfirmed,
        ) {
    dataSource = FakeAccountDataSource();
    container = ProviderContainer(
      overrides: [
        authSessionProvider.overrideWith(() => auth),
        accountRepositoryProvider.overrideWithValue(
          revocationSucceeds
              ? AccountRepository(
            dataSource: dataSource,
            currentUserId: () => 'user-a',
            currentUserEmail: () => email,
          ) : _FakeRevocationFailureRepository(
            dataSource: dataSource,
            currentUserId: () => 'user-a',
            currentUserEmail: () => email,
          ),
        ),
      ],
    );
    // Bind the overridden auth notifier before any widget reads it.
    container.read(authSessionProvider);
  }

  late final _TestAuthNotifier auth;
  late final FakeAccountDataSource dataSource;
  late final ProviderContainer container;

  Widget get screen => UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: AccountSettingsScreen()),
      );

  void dispose() => container.dispose();
}

Future<void> _pump(WidgetTester tester, _Harness h) async {
  await tester.pumpWidget(h.screen);
  await tester.pumpAndSettle();
}

/// The change-password form is collapsed by default; expand it first.
Future<void> _pumpWithPasswordForm(WidgetTester tester, _Harness h) async {
  await _pump(tester, h);
  final toggle = find.byKey(const ValueKey('settings-change-password-toggle'));
  await tester.ensureVisible(toggle);
  await tester.pumpAndSettle();
  await tester.tap(toggle);
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.widgetWithText(TextFormField, label);

TextFormField _fieldWidget(WidgetTester tester, String label) =>
    tester.widget<TextFormField>(_field(label));

/// Scrolls the (off-screen) submit button into view, then taps it.
Future<void> _tapUpdatePassword(WidgetTester tester) async {
  await tester.ensureVisible(find.byType(ElevatedButton));
  await tester.pumpAndSettle();
  await tester.tap(find.byType(ElevatedButton), warnIfMissed: false);
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  tearDown(() {
    // Nothing to reset globally; harness containers are disposed per test.
  });

  group('account display', () {
    testWidgets('offers an email change from account settings', (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      await _pump(tester, h);
      expect(find.text('Change email'), findsOneWidget);
    });
    testWidgets('authenticated email is displayed', (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);

      await _pump(tester, h);

      expect(find.text('a@b.com'), findsOneWidget);
      expect(find.text('Account & security'), findsOneWidget);
      expect(find.text('Change password'), findsOneWidget);
    });

    testWidgets('verified account renders verified state without resend',
        (tester) async {
      final h = _Harness(emailConfirmed: true);
      addTearDown(h.dispose);

      await _pump(tester, h);

      expect(find.text('Verified'), findsOneWidget);
      expect(find.text('Not verified'), findsNothing);
      // No resend action for a verified account.
      expect(find.text('Resend verification email'), findsNothing);
    });

    testWidgets('unverified account renders unverified state with resend',
        (tester) async {
      final h = _Harness(emailConfirmed: false);
      addTearDown(h.dispose);

      await _pump(tester, h);

      expect(find.text('Not verified'), findsOneWidget);
      expect(find.text('Verified'), findsNothing);
      expect(find.text('Resend verification email'), findsOneWidget);
    });

    testWidgets('signed-out state renders unknown email placeholder',
        (tester) async {
      final h = _Harness(email: null);
      addTearDown(h.dispose);

      await _pump(tester, h);

      expect(find.text('Unknown'), findsOneWidget);
    });
  });

  testWidgets('email change reauthenticates and waits for both confirmations', (tester) async {
    final h = _Harness();
    addTearDown(h.dispose);
    await _pump(tester, h);
    await tester.tap(find.text('Change email'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'New email address'), 'new@example.com');
    await tester.enterText(find.widgetWithText(TextField, 'Current password'), 'old-pass');
    await tester.tap(find.text('Send codes'));
    await tester.pumpAndSettle();
    expect(h.dataSource.calls, ['reauthenticate', 'requestEmailChange']);
    expect(h.dataSource.requestedEmails, ['new@example.com']);
    expect(find.text('Your new email address has been confirmed.'), findsNothing);

    h.dataSource.emailAfterVerification = 'a@b.com';
    await tester.enterText(find.widgetWithText(TextField, '8-digit confirmation code'), '12345678');
    await tester.tap(find.text('Verify code'));
    await tester.pumpAndSettle();
    expect(h.dataSource.verifiedEmails, ['a@b.com']);
    expect(find.text('Your new email address has been confirmed.'), findsNothing);

    h.dataSource.emailAfterVerification = 'new@example.com';
    await tester.enterText(find.widgetWithText(TextField, '8-digit confirmation code'), '87654321');
    await tester.tap(find.text('Verify code'));
    await tester.pumpAndSettle();
    expect(h.dataSource.verifiedEmails, ['a@b.com', 'new@example.com']);
    expect(find.text('Your new email address has been confirmed.'), findsOneWidget);
  });

  testWidgets('email change does not send codes if reauthentication fails', (tester) async {
    final h = _Harness();
    addTearDown(h.dispose);
    h.dataSource.reauthenticateError = const AuthException('Invalid login credentials');
    await _pump(tester, h);
    await tester.tap(find.text('Change email'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'New email address'), 'new@example.com');
    await tester.enterText(find.widgetWithText(TextField, 'Current password'), 'wrong-pass');
    await tester.tap(find.text('Send codes'));
    await tester.pumpAndSettle();
    expect(h.dataSource.calls, ['reauthenticate']);
    expect(h.dataSource.requestedEmails, isEmpty);
    expect(find.text('Could not request the change. Check your password and try again.'), findsOneWidget);
  });

  group('resend verification', () {
    testWidgets('resend success shows confirmation', (tester) async {
      final h = _Harness(emailConfirmed: false);
      addTearDown(h.dispose);

      await _pump(tester, h);
      await tester.tap(find.text('Resend verification email'));
      await tester.pumpAndSettle();

      expect(h.dataSource.calls, ['resendVerificationEmail']);
      expect(h.dataSource.resendEmails, ['a@b.com']);
      expect(find.text('Verification email sent. Check your inbox.'),
          findsOneWidget);
    });

    testWidgets('resend failure shows friendly error', (tester) async {
      final h = _Harness(emailConfirmed: false)
        ..dataSource.resendError =
            const AuthException('rate limit exceeded');
      addTearDown(h.dispose);

      await _pump(tester, h);
      await tester.tap(find.text('Resend verification email'));
      await tester.pumpAndSettle();

      expect(
        find.text('Too many requests. Please wait a moment and try again.'),
        findsOneWidget,
      );
    });

    testWidgets('resend shows loading state while in flight', (tester) async {
      final h = _Harness(emailConfirmed: false);
      addTearDown(h.dispose);
      h.dataSource.resendGate = Completer<void>();

      await _pump(tester, h);
      await tester.tap(find.text('Resend verification email'));
      await tester.pump();

      expect(find.text('Sending…'), findsOneWidget);
      // Button disabled while in flight.
      final button = tester.widget<OutlinedButton>(
        find.ancestor(
          of: find.text('Sending…'),
          matching: find.byType(OutlinedButton),
        ),
      );
      expect(button.onPressed, isNull);

      // Complete the operation.
      h.dataSource.resendGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Verification email sent. Check your inbox.'),
          findsOneWidget);
    });
  });

  group('password change — validation', () {
    testWidgets('rejects a password missing required character types',
        (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      await _pumpWithPasswordForm(tester, h);
      await tester.enterText(_field('Current password'), 'old-password');
      await tester.enterText(_field('New password'), 'onlylowercase');
      await tester.enterText(_field('Confirm new password'), 'onlylowercase');
      await _tapUpdatePassword(tester);
      await tester.pumpAndSettle();
      expect(find.text('Password must include uppercase, lowercase, number, and special character.'), findsOneWidget);
      expect(h.dataSource.calls, isEmpty);
    });
    testWidgets('empty form surfaces field errors and does not call the repo',
        (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);

      await _pumpWithPasswordForm(tester, h);
      await _tapUpdatePassword(tester);
      await tester.pumpAndSettle();

      expect(find.text('Enter your current password.'), findsOneWidget);
      expect(find.text('Enter a new password.'), findsOneWidget);
      expect(find.text('Confirm your new password.'), findsOneWidget);
      expect(h.dataSource.calls, isEmpty);
    });

    testWidgets('password mismatch is reported and nothing is submitted',
        (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);

      await _pumpWithPasswordForm(tester, h);
      await tester.enterText(
        _field('Current password'),
        'old-password',
      );
      await tester.enterText(_field('New password'), 'new-password-1');
      await tester.enterText(
        _field('Confirm new password'),
        'different',
      );
      await _tapUpdatePassword(tester);
      await tester.pumpAndSettle();

      expect(find.text('Passwords do not match.'), findsOneWidget);
      expect(h.dataSource.calls, isEmpty);
    });

    testWidgets('weak password is rejected locally', (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);

      await _pumpWithPasswordForm(tester, h);
      await tester.enterText(_field('Current password'), 'old');
      await tester.enterText(_field('New password'), 'short');
      await tester.enterText(_field('Confirm new password'), 'short');
      await _tapUpdatePassword(tester);
      await tester.pumpAndSettle();

      expect(
        find.text('Password must be at least 8 characters.'),
        findsOneWidget,
      );
      expect(h.dataSource.calls, isEmpty);
    });

    testWidgets('new password equal to current password is rejected locally',
        (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);

      await _pumpWithPasswordForm(tester, h);
      await tester.enterText(_field('Current password'), 'same-pass-1');
      await tester.enterText(_field('New password'), 'same-pass-1');
      await tester.enterText(_field('Confirm new password'), 'same-pass-1');
      await _tapUpdatePassword(tester);
      await tester.pumpAndSettle();

      expect(
        find.text('New password must be different from your current password.'),
        findsOneWidget,
      );
      expect(h.dataSource.calls, isEmpty);
    });
  });

  group('password change — submission', () {
    testWidgets('successful change sequences reauth-then-update and shows '
        'success', (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);

      await _pumpWithPasswordForm(tester, h);
      await tester.enterText(_field('Current password'), 'old-pass');
      await tester.enterText(_field('New password'), 'NewPassword1!');
      await tester.enterText(_field('Confirm new password'),
          'NewPassword1!');
      await _tapUpdatePassword(tester);
      await tester.pumpAndSettle();

      expect(h.dataSource.calls, ['reauthenticate', 'updatePassword']);
      expect(find.text('Password updated successfully.'), findsOneWidget);
    });

    testWidgets(
        'successful change shows operation-specific password overlay copy',
        (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);

      await _pumpWithPasswordForm(tester, h);
      await tester.enterText(_field('Current password'), 'old-pass');
      await tester.enterText(_field('New password'), 'NewPassword1!');
      await tester.enterText(_field('Confirm new password'), 'NewPassword1!');
      await _tapUpdatePassword(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Password changed successfully'), findsOneWidget);
      expect(
        find.text('Your account credentials have been updated securely.'),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
    });

    testWidgets('sensitive fields are cleared after success', (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);

      await _pumpWithPasswordForm(tester, h);
      await tester.enterText(_field('Current password'), 'old-pass');
      await tester.enterText(_field('New password'), 'NewPassword1!');
      await tester.enterText(_field('Confirm new password'),
          'NewPassword1!');
      await _tapUpdatePassword(tester);
      await tester.pumpAndSettle();

      expect(_fieldWidget(tester, 'Current password').controller!.text,
          isEmpty);
      expect(_fieldWidget(tester, 'New password').controller!.text, isEmpty);
      expect(_fieldWidget(tester, 'Confirm new password').controller!.text,
          isEmpty);
    });

    testWidgets('incorrect current password shows friendly error and keeps '
        'fields', (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      h.dataSource.reauthenticateError =
          const AuthException('Invalid login credentials');

      await _pumpWithPasswordForm(tester, h);
      await tester.enterText(_field('Current password'), 'wrong-pass');
      await tester.enterText(_field('New password'), 'NewPassword1!');
      await tester.enterText(_field('Confirm new password'),
          'NewPassword1!');
      await _tapUpdatePassword(tester);
      await tester.pumpAndSettle();

      expect(find.text('Current password is incorrect.'), findsOneWidget);
      expect(find.text('Password updated successfully.'), findsNothing);
      // Update never happened; only reauth was attempted.
      expect(h.dataSource.calls, ['reauthenticate']);
      // Fields kept so the user can retry (current password editable).
      expect(_fieldWidget(tester, 'Current password').controller!.text,
          'wrong-pass');
    });

    testWidgets('reauthentication failure (non-credential) shows generic '
        'friendly error', (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      h.dataSource.reauthenticateError = const AuthException('network down');

      await _pumpWithPasswordForm(tester, h);
      await tester.enterText(_field('Current password'), 'old-pass');
      await tester.enterText(_field('New password'), 'NewPassword1!');
      await tester.enterText(_field('Confirm new password'),
          'NewPassword1!');
      await _tapUpdatePassword(tester);
      await tester.pumpAndSettle();

      expect(
        find.text('We couldn\'t complete that. Please try again.'),
        findsOneWidget,
      );
      expect(h.dataSource.updatePasswords, isEmpty);
    });

    testWidgets('password-update failure shows error and no success message',
        (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      h.dataSource.updatePasswordError = const AuthException(
        'Password should be at least 6 characters',
      );

      await _pumpWithPasswordForm(tester, h);
      await tester.enterText(_field('Current password'), 'old-pass');
      await tester.enterText(_field('New password'), 'NewPassword1!');
      await tester.enterText(_field('Confirm new password'),
          'NewPassword1!');
      await _tapUpdatePassword(tester);
      await tester.pumpAndSettle();

      expect(h.dataSource.calls, ['reauthenticate', 'updatePassword']);
      expect(
        find.text('Failed to change your password. Please try again.'),
        findsNothing,
      );
      // AuthException path → friendly mapping, not the raw server message.
      expect(
        find.text('Password must be at least 6 characters.'),
        findsOneWidget,
      );
      expect(find.text('Password updated successfully.'), findsNothing);
    });

    testWidgets('submission shows loading state while in flight',
        (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      h.dataSource.reauthenticateGate = Completer<void>();

      await _pumpWithPasswordForm(tester, h);
      await tester.enterText(_field('Current password'), 'old-pass');
      await tester.enterText(_field('New password'), 'NewPassword1!');
      await tester.enterText(_field('Confirm new password'),
          'NewPassword1!');
      await _tapUpdatePassword(tester);
      await tester.pump();

      // Button disabled while submitting; its label becomes a spinner.
      final button = tester.widget<ElevatedButton>(
        find.byType(ElevatedButton),
      );
      expect(button.onPressed, isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      h.dataSource.reauthenticateGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Password updated successfully.'), findsOneWidget);
    });

    testWidgets('password change preserves the authenticated session identity',
        (tester) async {
      final h = _Harness();
      addTearDown(h.dispose);
      final sessionBefore = h.container.read(authSessionProvider);

      await _pumpWithPasswordForm(tester, h);
      await tester.enterText(_field('Current password'), 'old-pass');
      await tester.enterText(_field('New password'), 'NewPassword1!');
      await tester.enterText(_field('Confirm new password'), 'NewPassword1!');
      await _tapUpdatePassword(tester);
      await tester.pumpAndSettle();

      // The settings flow must never write or replace the auth session
      // boundary's state: same instance, same user, same email facts.
      final sessionAfter = h.container.read(authSessionProvider);
      expect(identical(sessionBefore, sessionAfter), isTrue);
      expect(sessionAfter!.userId, 'user-a');
      expect(sessionAfter.email, 'a@b.com');
      expect(sessionAfter.emailConfirmed, isTrue);
    });

    testWidgets('password change shows revocation warning SnackBar when revocation fails',
        (tester) async {
      final h = _Harness(revocationSucceeds: false);
      addTearDown(h.dispose);

      await _pumpWithPasswordForm(tester, h);
      await tester.enterText(_field('Current password'), 'old-pass');
      await tester.enterText(_field('New password'), 'NewPassword1!');
      await tester.enterText(_field('Confirm new password'), 'NewPassword1!');
      await _tapUpdatePassword(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2000));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Password updated successfully.'), findsOneWidget);
      expect(
        find.text(
          'Password changed successfully. Other active sessions could not be verified signed out.',
        ),
        findsOneWidget,
      );
    });
  });
}
