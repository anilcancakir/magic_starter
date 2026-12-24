import 'package:flutter/foundation.dart' show protected;
import 'package:magic/magic.dart';

import '../../../configuration/magic_starter_config.dart';

/// Shared navigation helper for Magic Starter controllers.
///
/// Provides a safe [navigateTo] method that checks for navigator context
/// before navigating. Extracted from duplicated `_navigateTo` methods
/// across [MagicStarterAuthController], [MagicStarterGuestAuthController],
/// and [MagicStarterOtpController].
mixin NavigatesRoutes {
  /// Navigate to [path] when a navigator context is available.
  ///
  /// Optionally accepts [query] parameters for the target route.
  /// No-ops silently when no navigator context exists (e.g. during tests
  /// or before the widget tree is mounted).
  void navigateTo(String path, {Map<String, String>? query}) {
    if (MagicRouter.instance.navigatorKey.currentContext == null) return;

    MagicRoute.to(path, query: query);
  }

  /// Navigate to [path] and leave the page being left out of the history.
  ///
  /// For a page that is spent once it has answered, such as a form that was
  /// taken or a link that expired: Back must not reopen it. No-ops without a
  /// navigator context, as [navigateTo] does.
  void leaveFor(String path) {
    if (MagicRouter.instance.navigatorKey.currentContext == null) return;

    MagicRoute.backTo(path);
  }

  /// Navigate to wherever a signed-in user should land after authenticating.
  ///
  /// This is the ONLY post-auth navigation seam: every controller action
  /// that follows a successful login, registration, two-factor challenge,
  /// OTP verification or guest login must call this instead of navigating
  /// to [MagicStarterConfig.homeRoute] directly, or the deep-link-through-
  /// login flow below silently keeps sending everyone home.
  ///
  /// Pulls the URL `EnsureAuthenticated` recorded before bouncing the user
  /// to login (see [MagicRouter.pullIntendedUrl], a one-time read) and
  /// targets it when it is a well-formed in-app path (non-null, leading
  /// slash). Any other value, including no stored intent at all, falls
  /// back to [MagicStarterConfig.homeRoute]. The leading-slash check is
  /// defence in depth: `setIntendedUrl` is only ever called with a router
  /// location internally, so this guards against a value that should not
  /// be reachable rather than one that is.
  ///
  /// The page being left is spent, so it stays out of the history, and Back
  /// goes to the page before it. A viewer who came straight to a link that
  /// needed the sign-in has no page before it, as if they had been signed in.
  void navigateHome() {
    if (MagicRouter.instance.navigatorKey.currentContext == null) return;

    final String? intended = MagicRouter.instance.pullIntendedUrl();
    // `//host/path` is protocol-relative: it starts with a slash and is a
    // different ORIGIN, so the leading-slash test alone lets it through.
    // Nothing reachable can store one today, since only a router location is
    // ever recorded, which is exactly why the check is cheap to keep.
    final bool hasValidIntent =
        intended != null &&
        intended.startsWith('/') &&
        !intended.startsWith('//');
    if (hasValidIntent) {
      leaveFor(intended);
      return;
    }

    // Home under a page pushed on it is gone back to, with the query it has
    // now. Otherwise it takes the spent page's place: [leaveFor] would go back
    // to an earlier visit of home and drop every page opened since.
    final Uri base = MagicRouter
        .instance
        .routerConfig
        .routerDelegate
        .currentConfiguration
        .uri;
    if (_isHome(base)) {
      leaveFor(base.toString());
    } else {
      MagicRoute.replace(MagicStarterConfig.homeRoute());
    }
  }

  /// Whether the page on top is [MagicStarterConfig.homeRoute].
  ///
  /// A home route that redirects is not seen: the page it leads to is. The
  /// router's state is read rather than `currentPath`, which over a layout
  /// names the page beneath a pushed one.
  @protected
  bool get isAtHome {
    final GoRouter router = MagicRouter.instance.routerConfig;
    // Without a page (a redirect that failed) reading the state throws.
    if (router.routerDelegate.currentConfiguration.isEmpty) return false;

    return _isHome(router.state.uri);
  }

  /// Whether [location] is the home route, whatever its query and a slash at
  /// its end.
  bool _isHome(Uri location) {
    String path(Uri uri) => uri.path.length > 1 && uri.path.endsWith('/')
        ? uri.path.substring(0, uri.path.length - 1)
        : uri.path;

    return path(location) == path(Uri.parse(MagicStarterConfig.homeRoute()));
  }

  /// Drops the stored intended url when its path is [path], and keeps any
  /// other one for [navigateHome].
  ///
  /// For a flow that already did what the intended url was going to do, such
  /// as a join through an invitation, where returning to the invitation would
  /// only show a spent link.
  void forgetIntendedPath(String path) {
    final MagicRouter router = MagicRouter.instance;
    final String? intended = router.pullIntendedUrl();
    if (intended == null) return;
    if (Uri.tryParse(intended)?.path == path) return;

    router.setIntendedUrl(intended);
  }
}

/// The `next` a link carries into a sign-in: where [NavigatesRoutes.navigateHome]
/// lands once the visitor is signed in.
///
/// A `next` arrives in a url anyone can craft, so it is held to one in-app path
/// before it becomes the intended url: exactly one leading slash (`//host` is
/// another origin), at most [maxLength] characters, no backslash (a browser
/// reads `/\host` as `//host`), no whitespace, separator (`\p{Z}`) or other
/// character (`\p{C}`: controls, format characters such as U+202E, private
/// use, unassigned), and no `..` path segment, percent-encoded or not. The
/// same rule as the backend's `SameAppPath`.
abstract final class MagicStarterNextPath {
  /// The longest `next` accepted.
  static const int maxLength = 512;

  static final RegExp _forbidden = RegExp(r'[\\\s\p{Z}\p{C}]', unicode: true);

  /// [value] when it is a safe in-app path, otherwise `null`.
  static String? parse(String? value) {
    if (value == null || value.length > maxLength) return null;
    if (!value.startsWith('/') || value.startsWith('//')) return null;
    if (_forbidden.hasMatch(value)) return null;

    final String path = value.split(RegExp('[?#]')).first;
    final bool climbs = path
        .split('/')
        .any(
          (String segment) =>
              segment.toLowerCase().replaceAll('%2e', '.') == '..',
        );

    return climbs ? null : value;
  }

  /// [parse], and only for an address a route of the app answers. Without a
  /// not-found page the router refuses any other and stays where it is.
  static String? parseRouted(String? value) {
    final String? next = parse(value);
    if (next == null) return null;

    final RouteMatchList match = MagicRouter.instance.routerConfig.configuration
        .findMatch(Uri.parse(next));

    return match.isError ? null : next;
  }

  /// Stores [value] as the router's intended url when [parse] accepts it, so
  /// the next sign-in or sign-up of any kind ends there. Anything else is
  /// ignored silently and leaves a stored intent alone.
  static void remember(String? value) {
    final String? next = parse(value);
    if (next == null) return;

    MagicRouter.instance.setIntendedUrl(next);
  }
}
