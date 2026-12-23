import 'package:flutter/widgets.dart';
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
  /// Leaves the intended url in place until the router has left the notice
  /// page, since it can ask more than once before that: the starter reloads the
  /// app for a changed user.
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

    _forgetOnArrival(asked!);

    return intended;
  }

  /// The router whose next page drops the intended url, or `null`.
  static GoRouter? _watched;

  static void _forgetOnArrival(String asked) {
    // No page yet: reading the router now would build it.
    if (MagicRouter.instance.navigatorKey.currentContext == null) return;

    final GoRouter router = MagicRouter.instance.routerConfig;
    if (identical(_watched, router)) return;
    _watched = router;

    bool hasArrived = false;
    late final VoidCallback arrive;
    // After the frame: the router reports its new address only then, and a
    // reload reads that address again.
    arrive = () => WidgetsBinding.instance.addPostFrameCallback((_) {
      if (hasArrived) return;

      final RouteMatchList shown = router.routerDelegate.currentConfiguration;
      if (shown.isEmpty ||
          shown.uri.path == MagicStarterConfig.verifyEmailNoticeRoute()) {
        return;
      }

      hasArrived = true;
      router.routerDelegate.removeListener(arrive);
      _watched = null;

      // A guard may have held another page meanwhile.
      final String? held = MagicRouter.instance.pullIntendedUrl();
      if (held != null && held != asked) {
        MagicRouter.instance.setIntendedUrl(held);
      }
    });
    router.routerDelegate.addListener(arrive);
  }
}
