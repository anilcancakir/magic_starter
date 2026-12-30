import 'package:magic/magic.dart';

import '../configuration/magic_starter_config.dart';
import '../facades/magic_starter.dart';
import '../support/suspension_gate.dart';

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
/// be registered globally too. So do the open paths of a suspended account.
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

    // The guest redirect sends a finished sign-in home, which must not replace
    // the link the visitor came for.
    final MagicRouter router = MagicRouter.instance;
    final bool isSentHome =
        location == _encoded(MagicStarterConfig.homeRoute()) &&
        router.hasIntendedUrl;
    if (!isSentHome) router.setIntendedUrl(uri.toString());

    return MagicStarterConfig.verifyEmailNoticeRoute();
  }

  /// Whether this guard holds the home route too, so a held account has no
  /// page of the app to go back to.
  static bool holdsHome() {
    final Uri home = Uri(path: MagicStarterConfig.homeRoute());
    final String pattern = MagicRouter.instance.routerConfig.configuration
        .findMatch(home)
        .fullPath;

    return <MagicMiddleware>[
      ...Kernel.globalMiddleware,
      for (final RouteDefinition route in MagicRouter.instance.allRoutes)
        if (route.fullPath == pattern || _encoded(route.fullPath) == home.path)
          ...Kernel.resolveAll(route.middlewares),
    ].any((MagicMiddleware guard) => guard is EnsureEmailVerified);
  }

  /// [path] as the router reports a location: percent-encoded.
  static String _encoded(String path) => Uri(path: path).path;

  /// The pages the starter registers under the auth prefix. Named one by one,
  /// and only while their feature is on: an app may have pages of its own under
  /// the prefix.
  static List<String> _authPages() => <String>[
    '/login',
    '/forgot-password',
    '/reset-password',
    '/verify-email',
    if (MagicStarterConfig.hasRegistrationFeatures()) ...<String>[
      '/register',
      '/pending-sign-up',
      '/verify-sign-up',
    ],
    if (MagicStarterConfig.hasSocialLoginFeatures()) ...<String>[
      '/social-link',
      '/confirm-social-link',
    ],
    if (MagicStarterConfig.hasTwoFactorChallengeFeatures())
      '/two-factor-challenge',
    if (MagicStarterConfig.hasPhoneOtpFeatures() ||
        MagicStarterConfig.hasEmailOtpFeatures())
      '/otp',
    if (MagicStarterConfig.hasDeviceCodeFeatures()) ...<String>[
      '/device',
      '/device/approve',
    ],
    if (MagicStarterConfig.hasHandoffFeatures()) '/handoff',
  ];

  /// Whether [location] is one a held account may open. The notice route is
  /// among them, or the redirect would loop.
  bool _staysOpen(String location) {
    if (MagicStarterConfig.isRequiredUpdateRoute(location)) return true;
    if (MagicStarterConfig.isSuspendedRoute(location)) return true;
    // The notice page is closed to a suspended account, so holding it there
    // would only lead back to the gate.
    if (SuspensionGate.isClosed &&
        MagicStarterConfig.isOpenWhileSuspended(location)) {
      return true;
    }

    final String support = MagicStarterConfig.supportRoute();
    final String auth = MagicStarterConfig.authPrefix();
    final String? deletion = MagicStarterConfig.accountDeletionRoute();

    return location == support ||
        location.startsWith('$support/') ||
        location == MagicStarterConfig.verifyEmailNoticeRoute() ||
        location == _encoded(MagicStarterConfig.loginRoute()) ||
        (deletion != null && location == _encoded(deletion)) ||
        _authPages().any((String page) => location == _encoded('$auth$page'));
  }
}
