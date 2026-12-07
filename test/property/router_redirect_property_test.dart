// Property tests for authRedirectDecision / onboardingRedirectDecision
// (lib/app/router.dart): no redirect loops and role isolation.
//
// "Email verification" is expressed by the real inputs the router passes:
// onVerifyRoute (location == /verify-email) and isLoggedIn.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/app/router.dart';

import '../helpers/property.dart';

const _authRoutes = {
  '/login', '/admin-login', '/admin/login', '/provider-login', '/signup',
  '/become-provider', '/student/login', '/provider/login', '/student/signup',
  '/provider/signup', '/ceremony',
};

const _locations = [
  '/splash', '/intro', '/onboarding', '/login', '/signup', '/ceremony',
  '/become-provider', '/provider-login', '/admin-login', '/verify-email',
  '/forgot-password', '/reset-password', '/home', '/discover', '/tracker',
  '/applications', '/profile', '/saved', '/scholarship/abc',
  '/application/xyz', '/provider-home', '/provider-review',
  '/provider-application/1', '/provider-scholarships', '/admin-home',
  '/profile-setup/personal', '/profile-setup/academic',
  '/profile-setup/financial', '/nonexistent',
];

class _In {
  _In(this.location, this.isLoggedIn, this.recovery, this.profileLoading,
      this.profileComplete, this.role, this.step, this.onboardingLoading,
      this.onboardingSeen, this.introSeen);
  final String location;
  final bool isLoggedIn,
      recovery,
      profileLoading,
      profileComplete,
      onboardingLoading,
      onboardingSeen,
      introSeen;
  final String role;
  final int step;

  String? auth([String? at]) {
    final loc = at ?? location;
    return authRedirectDecision(
      location: loc,
      isLoggedIn: isLoggedIn,
      recoveryActive: recovery,
      onAuthRoute: _authRoutes.contains(loc),
      onVerifyRoute: loc == AuthRoute.verifyEmail,
      onSetupRoute: loc.startsWith('/profile-setup'),
      profileLoading: profileLoading,
      profileComplete: profileComplete,
      role: role,
      profileSetupStep: step,
    );
  }

  /// The full pipeline the router runs for a location.
  String? full([String? at]) {
    final loc = at ?? location;
    return onboardingRedirectDecision(
      authDecision: auth(loc),
      location: loc,
      onboardingLoading: onboardingLoading,
      onboardingSeen: onboardingSeen,
      introSeen: introSeen,
      recoveryActive: recovery,
    );
  }

  @override
  String toString() =>
      'loc=$location loggedIn=$isLoggedIn recovery=$recovery loading=$profileLoading '
      'complete=$profileComplete role=$role step=$step obLoading=$onboardingLoading '
      'obSeen=$onboardingSeen introSeen=$introSeen';
}

_In _gen(Random r) => _In(
  pick(r, _locations),
  r.nextBool(),
  intIn(r, 0, 9) == 0, // recovery is rare
  intIn(r, 0, 3) == 0,
  r.nextBool(),
  pick(r, ['student', 'provider', 'admin']),
  intIn(r, 1, 3),
  r.nextBool(),
  r.nextBool(),
  r.nextBool(),
);

/// Follows redirects like GoRouter does; returns the hop count, or -1 if it
/// does not settle within [limit] hops.
int _hops(_In i, {int limit = 5}) {
  var loc = i.location;
  for (var hop = 0; hop <= limit; hop++) {
    final next = i.full(loc);
    if (next == null || next == loc) return hop;
    loc = next;
  }
  return -1;
}

/// Where the auth layer finally settles after following redirects.
String _settle(_In i) {
  var loc = i.location;
  for (var hop = 0; hop < 5; hop++) {
    final next = i.auth(loc);
    if (next == null || next == loc) return loc;
    loc = next;
  }
  return loc;
}

/// /forgot-password is a deliberately public screen, reachable while signed in.
bool _public(_In i) => i.location == AuthRoute.forgotPassword;

void main() {
  forAll<_In>('never throws', _gen, (i) {
    i.auth();
    i.full();
  }, runs: 500);

  forAll<_In>('redirects settle (no loop) within 2 hops', _gen, (i) {
    final h = _hops(i);
    expect(h, inInclusiveRange(0, 2), reason: 'hops=$h');
  }, runs: 500);

  forAll<_In>('auth layer alone settles in <= 2 hops', _gen, (i) {
    var loc = i.location;
    var hops = 0;
    for (; hops <= 5; hops++) {
      final next = i.auth(loc);
      if (next == null || next == loc) break;
      loc = next;
    }
    expect(hops, lessThanOrEqualTo(2));
  }, runs: 500);

  forAll<_In>('signed-out users never reach protected routes', _gen, (i) {
    if (i.isLoggedIn || i.recovery) return;
    final d = i.auth();
    final protected = !(_authRoutes.contains(i.location) ||
        i.location == AuthRoute.verifyEmail ||
        i.location == AuthRoute.forgotPassword);
    if (protected) {
      expect(d, anyOf('/login', AuthRoute.resetPassword == d ? d : '/login'));
    }
  }, runs: 400);

  forAll<_In>('admin-home is reachable only by role=admin (fails closed)', _gen, (
    i,
  ) {
    if (!i.isLoggedIn || i.recovery) return;
    final d = i.auth(AdminRoute.home);
    if (i.role != 'admin') {
      expect(d, isNotNull, reason: 'non-admin must not stay on /admin-home');
      expect(d, isNot(AdminRoute.home));
    } else if (!i.profileLoading) {
      expect(d, isNull);
    }
  }, runs: 400);

  forAll<_In>('providers never see student routes or the setup wizard', _gen, (i) {
    if (!i.isLoggedIn || i.recovery || i.profileLoading) return;
    if (i.role != 'provider') return;
    if (_public(i)) return;
    final finalPath = _settle(i);
    expect(finalPath, isNot(startsWith('/profile-setup')));
    expect(finalPath, isNot('/home'));
    expect(finalPath.startsWith('/provider') , isTrue,
        reason: 'provider settled on $finalPath');
  }, runs: 500);

  forAll<_In>('admins always settle on /admin-home', _gen, (i) {
    if (!i.isLoggedIn || i.recovery || i.profileLoading) return;
    if (i.role != 'admin') return;
    if (_public(i)) return;
    expect(_settle(i), AdminRoute.home);
  }, runs: 400);

  forAll<_In>('students never settle on provider or admin surfaces', _gen, (i) {
    if (!i.isLoggedIn || i.recovery || i.profileLoading || _public(i)) return;
    if (i.role != 'student') return;
    final loc = _settle(i);
    expect(loc, isNot(startsWith('/provider-')));
    expect(loc, isNot(AdminRoute.home));
  }, runs: 500);

  forAll<_In>('incomplete students are funneled to the setup wizard', _gen, (i) {
    if (!i.isLoggedIn || i.recovery || i.profileLoading) return;
    if (i.role != 'student' || i.profileComplete || _public(i)) return;
    final loc = _settle(i);
    expect(loc, startsWith('/profile-setup'));
  }, runs: 400);

  forAll<_In>('onboarding gate never overrides a signed-in destination', _gen, (
    i,
  ) {
    final a = i.auth();
    final f = i.full();
    final signedIn = a == '/home' ||
        a == ProviderRoute.home ||
        a == AdminRoute.home ||
        (a != null && a.startsWith('/profile-setup'));
    if (signedIn || i.recovery) expect(f, a);
  }, runs: 500);

  test('deep links stay reachable for authorized, completed students', () {
    for (final loc in ['/scholarship/abc', '/application/xyz', '/saved']) {
      expect(
        authRedirectDecision(
          location: loc,
          isLoggedIn: true,
          recoveryActive: false,
          onAuthRoute: false,
          onSetupRoute: false,
          profileLoading: false,
          profileComplete: true,
        ),
        isNull,
        reason: loc,
      );
    }
  });
}
