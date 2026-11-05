import 'package:web/web.dart' as web;
import 'package:scholaris/app/landing_config.dart';

/// Redirects the browser window to the Scholaris marketing landing page.
///
/// Uses PUBLIC_LANDING_URL when configured; '/' preserves the current origin.
void redirectToLandingPage() {
  web.window.location.href = providerSignOutLandingTarget(Uri.parse(web.window.location.href));
}
