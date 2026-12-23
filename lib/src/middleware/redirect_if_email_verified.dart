import 'package:magic/magic.dart';

import '../configuration/magic_starter_config.dart';
import '../facades/magic_starter.dart';
import '../http/controllers/concerns/navigates_routes.dart';

/// Middleware of the email notice page: sends an account that has nothing to
/// prove to the page it asked for (the router's intended url), else to the
/// home route.
///
/// The counterpart of `EnsureEmailVerified`, reading the same answer, so the
/// two never send an account to each other. A signed-out visitor passes.
class RedirectIfEmailVerified extends MagicMiddleware {
  @override
  String? redirectTarget(String location) {
    if (!Auth.check() || MagicStarter.requiresEmailVerification()) return null;

    return target();
  }

  /// Where a proven account goes from the notice page.
  ///
  /// Leaves the intended url in place, since the router can ask more than once
  /// before it has moved: the starter reloads the app for a changed user.
  /// `EnsureEmailVerified` drops it after the arrival.
  static String target() {
    final MagicRouter router = MagicRouter.instance;
    final String? asked = router.pullIntendedUrl();
    if (asked != null) router.setIntendedUrl(asked);

    final String? intended = MagicStarterNextPath.parse(asked);
    // A signed-out visit to the notice page itself is an intended url too.
    if (intended == null ||
        Uri.parse(intended).path ==
            MagicStarterConfig.verifyEmailNoticeRoute()) {
      return MagicStarterConfig.homeRoute();
    }

    return intended;
  }
}
