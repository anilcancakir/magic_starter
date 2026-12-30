import 'package:flutter/foundation.dart' show internal;
import 'package:magic/magic.dart';

import '../configuration/magic_starter_config.dart';
import '../facades/magic_starter.dart';

/// Middleware that redirects unauthenticated users to the login page.
///
/// Register as the `'auth'` alias so every gated route group (profile,
/// teams, notifications) redirects an unauthenticated visitor. It overrides
/// [redirectTargetFor] (a pre-build synchronous redirect) instead of [handle]
/// (a post-build remount): the router evaluates the redirect inside its
/// `redirect` callback before any page builds, so an unauthenticated boot
/// lands on the login route and the gated page never mounts.
///
/// Before bouncing to login it records the full navigated uri, query
/// included, via [MagicRouter.setIntendedUrl], so
/// `NavigatesRoutes.navigateHome` can send the user back to the exact link
/// (a device approval's `?code=`, a `?token=`) once they authenticate. Nothing
/// is recorded for the login route itself (nothing to return to) or for any
/// other guest-only route registered in `auth_routes.dart` (register,
/// pending-sign-up, forgot-password, reset-password, two-factor-challenge, otp,
/// the social link page while `social_login` is on and the device-code screen
/// while `device_code` is on): a visitor bounced off one of those cannot use it
/// as a post-login destination either. Those are matched
/// on the location, which carries no query.
///
/// A guest account passes every gated page but the device approval page, which
/// the server refuses it: there it is bounced to login like a visitor, and
/// comes back to the approval once it has a real account.
///
/// The required-update and the suspended page are left to their own gates while
/// their feature is on, so the guard can be registered globally beside them.
///
/// ```dart
/// MagicRoute.group(
///   middleware: ['auth'],
///   routes: () { /* protected routes */ },
/// );
/// ```
class EnsureAuthenticated extends MagicMiddleware {
  /// Path suffixes (under the configured auth prefix) that are themselves
  /// guest-only screens: see `auth_routes.dart` for the route registrations
  /// this mirrors.
  static const List<String> _guestRouteSuffixes = <String>[
    '/register',
    '/pending-sign-up',
    '/forgot-password',
    '/reset-password',
    '/two-factor-challenge',
    '/otp',
  ];

  @override
  String? redirectTargetFor(Uri uri, String location) {
    if (MagicStarterConfig.isRequiredUpdateRoute(location)) return null;
    if (MagicStarterConfig.isSuspendedRoute(location)) return null;
    if (Auth.check() && !_isGuestAtApproval(location)) return null;

    // Guard the login route itself so the redirect can never loop: go_router
    // raises after more than five successive redirects.
    final String login = MagicStarterConfig.loginRoute();
    if (location == login) return null;

    if (!isGuestRoute(location)) {
      MagicRouter.instance.setIntendedUrl(uri.toString());
    }

    return login;
  }

  /// Whether a guest account is opening the device approval page. Off with
  /// `device_code`, when the path is the host's own.
  bool _isGuestAtApproval(String location) {
    return MagicStarterConfig.hasDeviceCodeFeatures() &&
        location == MagicStarterConfig.deviceApproveRoute() &&
        MagicStarter.isGuest();
  }

  /// Whether [location] is one of the guest-only auth routes registered in
  /// `auth_routes.dart` (the login route itself is handled by the caller).
  ///
  /// Unreachable through THIS package's own route table, and kept anyway.
  /// `auth_routes.dart:19` registers the whole auth group under
  /// `middleware: ['guest']`, so this middleware never sees `/auth/register`
  /// or its siblings there. What it is for is a host that applies `auth`
  /// globally, over a shell route wrapping everything, which the middleware
  /// being public API makes a supported configuration rather than a
  /// hypothetical: without this, such an app would bounce a visitor off
  /// `/auth/register`, record it, and send them back to a guest-only route
  /// after they sign in.
  ///
  /// Named here because a reviewer asked three times whether the branch was
  /// dead. It is dead for us and live for an adopter, and the two tests over
  /// it call [redirectTargetFor] directly, so nothing shows the router
  /// reaching it.
  ///
  /// The device-code TV screen counts only while `device_code` is on: with it
  /// off the starter registers nothing there, and a host may use the path for
  /// a protected page of its own.
  @internal
  static bool isGuestRoute(String location) {
    if (MagicStarterConfig.hasDeviceCodeFeatures() &&
        location == MagicStarterConfig.deviceCodeRoute()) {
      return true;
    }
    if (MagicStarterConfig.hasSocialLoginFeatures() &&
        location == MagicStarterConfig.socialLinkRoute()) {
      return true;
    }

    final String authPrefix = MagicStarterConfig.authPrefix();
    return _guestRouteSuffixes.any(
      (suffix) => location == '$authPrefix$suffix',
    );
  }
}
