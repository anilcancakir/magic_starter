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
    if (!Auth.check() || !MagicStarter.requiresEmailVerification()) return null;
    if (_staysOpen(location)) return null;

    MagicRouter.instance.setIntendedUrl(uri.toString());

    return MagicStarterConfig.verifyEmailNoticeRoute();
  }

  /// Whether [location] is one a held account may open. The notice route is
  /// among them, or the redirect would loop.
  bool _staysOpen(String location) {
    if (MagicStarterConfig.isRequiredUpdateRoute(location)) return true;

    final String support = MagicStarterConfig.supportRoute();

    return location == support ||
        location.startsWith('$support/') ||
        location == MagicStarterConfig.loginRoute() ||
        location.startsWith('${MagicStarterConfig.authPrefix()}/') ||
        location == MagicStarterConfig.verifyEmailNoticeRoute() ||
        location == MagicStarterConfig.accountDeletionRoute();
  }
}
