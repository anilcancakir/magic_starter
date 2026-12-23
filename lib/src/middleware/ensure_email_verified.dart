import 'package:magic/magic.dart';

import '../configuration/magic_starter_config.dart';
import '../facades/magic_starter.dart';

/// Middleware that holds an account at the email notice page until its address
/// is proven.
///
/// The starter registers it as the `'verified'` alias, after `'auth'` on a
/// route of yours. Its own pages use it while
/// `magic_starter.email_verification.gate_routes` is on.
///
/// [MagicStarter.requiresEmailVerification] decides who is held: the server's
/// answer, never one of the client's own. A signed-out visitor passes, since
/// that is the `auth` guard's concern, and so does everybody while
/// `email_verification` is off.
///
/// The page asked for is kept as the router's intended url, so
/// `MagicStarterAuthController.checkVerification` continues there. Sign-in,
/// support, account deletion and the mailed link stay open, so the guard can
/// be registered globally too.
///
/// ```dart
/// MagicRoute.group(
///   middleware: ['auth', 'verified'],
///   routes: () { /* pages for proven accounts */ },
/// );
/// ```
class EnsureEmailVerified extends MagicMiddleware {
  @override
  String? redirectTargetFor(Uri uri, String location) {
    if (!Auth.check()) return null;
    if (!MagicStarter.requiresEmailVerification()) {
      _forgetArrival();
      return null;
    }
    if (_staysOpen(location)) return null;

    MagicRouter.instance.setIntendedUrl(uri.toString());

    return MagicStarterConfig.verifyEmailNoticeRoute();
  }

  /// Drops the intended url once the page it names is showing, which
  /// `RedirectIfEmailVerified` left in place.
  static void _forgetArrival() {
    final MagicRouter router = MagicRouter.instance;
    final String? asked = router.pullIntendedUrl();
    if (asked == null) return;
    if (Uri.tryParse(asked)?.path == router.currentPath) return;

    router.setIntendedUrl(asked);
  }

  /// The starter's pages under the auth prefix. Named one by one: an app may
  /// share the prefix with pages of its own, or set an empty one.
  static const List<String> _authPages = <String>[
    '/login',
    '/register',
    '/forgot-password',
    '/reset-password',
    '/two-factor-challenge',
    '/otp',
    '/device',
    '/device/approve',
    '/verify-email',
    '/handoff',
  ];

  /// Whether [location] is one a held account may open. The notice route is
  /// among them, or the redirect would loop.
  bool _staysOpen(String location) {
    if (MagicStarterConfig.isRequiredUpdateRoute(location)) return true;

    final String support = MagicStarterConfig.supportRoute();
    // Percent-encoded, as the router reports a location.
    final String auth = Uri(path: MagicStarterConfig.authPrefix()).path;

    return location == support ||
        location.startsWith('$support/') ||
        location == MagicStarterConfig.loginRoute() ||
        location == MagicStarterConfig.verifyEmailNoticeRoute() ||
        location == MagicStarterConfig.accountDeletionRoute() ||
        _authPages.any((String page) => location == '$auth$page');
  }
}
