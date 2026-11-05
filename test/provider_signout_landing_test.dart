import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/app/landing_config.dart';

void main() {
  test('cohosted portals return to their own landing page', () {
    for (final port in [8081, 8082]) {
      expect(
        providerSignOutLandingTarget(
          Uri.parse('http://localhost:$port/provider-home?tab=applications'),
          landingUrl: '/',
        ),
        'http://localhost:$port/',
      );
    }
  });
  test('standalone development keeps its separate landing server', () {
    expect(
      providerSignOutLandingTarget(
        Uri.parse('http://localhost:5000/provider-home'),
      ),
      'http://localhost:8080',
    );
  });
  test('production and configured public landing URLs are supported', () {
    expect(
      providerSignOutLandingTarget(
        Uri.parse('https://scholaris.ph/provider-home'),
      ),
      '/',
    );
    expect(
      providerSignOutLandingTarget(
        Uri.parse('https://portal.scholaris.ph/provider-home'),
        landingUrl: 'https://scholaris.ph/',
      ),
      'https://scholaris.ph/',
    );
  });
}
