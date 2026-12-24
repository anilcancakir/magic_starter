import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../configuration/magic_starter_config.dart';
import '../facades/magic_starter.dart';
import '../http/controllers/concerns/navigates_routes.dart';
import '../middleware/ensure_authenticated.dart';
import '../middleware/redirect_to_required_update.dart';
import '../models/magic_starter_required_update.dart';
import 'app_build.dart';
import 'store_release_check.dart';

/// Stops the app at the required-update view while the installed store build
/// is below the backend's minimum, behind
/// `magic_starter.features.required_update`.
///
/// Closing replaces the whole page stack with one route, so back has nowhere
/// to go, and [RedirectToRequiredUpdate] sends every other navigation to that
/// route. The page that was open, or the last link that arrived meanwhile, is
/// kept as the router's intended url and is where the app continues once a
/// later read finds the build supported again.
///
/// ## Failure mode
///
/// Only a successful read moves the gate: a failed one neither closes nor
/// opens it, and an install the check cannot judge never closes it (see
/// [StoreReleaseCheck]).
abstract final class RequiredUpdateGate {
  /// The `MagicStarter.view` key of the view the gate shows.
  static const String viewKey = 'app_update.required';

  /// Holds [_required] once something has read it.
  static ValueNotifier<MagicStarterRequiredUpdate?>? _verdict;

  /// What the view is told, `null` while the gate is open. It lives as long as
  /// the app; only [resetForTesting] replaces it.
  static ValueNotifier<MagicStarterRequiredUpdate?> get _required =>
      _verdict ??= ValueNotifier<MagicStarterRequiredUpdate?>(null);

  static AppLifecycleListener? _lifecycle;

  /// The router delegate [_holdStack] is listening to.
  static Listenable? _stack;

  /// Whether the app is stopped at the required-update view.
  static bool get isClosed => _verdict?.value != null;

  /// Registers the gate's route and the guard in front of every other one.
  ///
  /// Called while providers register, so the route precedes one a provider
  /// adds while booting. The guard has no such place: global middleware runs in
  /// the order it was added, and a host may have filled its kernel before this.
  /// A host guard that redirects therefore lets this route through, as
  /// [MagicStarterConfig.isRequiredUpdateRoute] tells it.
  static void install() {
    MagicRoute.page(
          MagicStarterConfig.requiredUpdateRoute(),
          () => ValueListenableBuilder<MagicStarterRequiredUpdate?>(
            valueListenable: _required,
            builder: (context, required, _) => required == null
                ? const SizedBox.shrink()
                : MagicStarter.view.makeFor(viewKey, required),
          ),
        )
        .title('magic_starter.titles.required_update')
        .transition(RouteTransition.none);
    Kernel.addGlobal(RedirectToRequiredUpdate.new);
  }

  /// Reads the feed now and on every resume the shared cooldown allows, where
  /// this run can be a store install at all.
  static void start() {
    reset();
    if (!StoreReleaseCheck.isSupported) return;

    StoreReleaseCheck.reading.addListener(_apply);
    _lifecycle = AppLifecycleListener(onResume: StoreReleaseCheck.runIfDue);
    unawaited(StoreReleaseCheck.runIfDue());
  }

  /// Stops checking and forgets the verdict, without navigating.
  static void reset() {
    StoreReleaseCheck.reading.removeListener(_apply);
    _stopWatching();
    _required.value = null;
  }

  /// [reset] for a test: forgets the store check's session as well and
  /// disposes both notifiers, so the next read creates new ones. No listener is
  /// told, so a mounted view neither rebuilds nor asks the feed again.
  static void resetForTesting() {
    _stopWatching();
    StoreReleaseCheck.resetForTesting();
    _verdict?.dispose();
    _verdict = null;
  }

  static void _stopWatching() {
    _lifecycle?.dispose();
    _lifecycle = null;
    _stack?.removeListener(_holdStack);
    _stack = null;
  }

  /// Remembers [uri] as where the app continues once the gate opens.
  ///
  /// The sign-in page never replaces a url already held: an auth guard that ran
  /// first held the link it bounced and sent the visitor there.
  static void hold(Uri uri) {
    final MagicRouter router = MagicRouter.instance;
    final bool bounced =
        uri.path == MagicStarterConfig.loginRoute() && router.hasIntendedUrl;
    if (!bounced) {
      router.setIntendedUrl(
        Uri(path: uri.path, query: uri.hasQuery ? uri.query : null).toString(),
      );
    }
    _watchStack();
  }

  static void _apply() {
    final StoreReleaseReading? reading = StoreReleaseCheck.reading.value;
    final bool wasClosed = isClosed;
    _required.value = reading != null && reading.mustUpdate
        ? _describe(reading)
        : null;

    if (reading != null && reading.isBelowMinimum && !reading.mustUpdate) {
      Log.warning(
        '[RequiredUpdateGate] The minimum build ${reading.minimumBuild} is '
        'above the latest build ${reading.latestBuild}; the installed build '
        '${reading.installedBuild} is not stopped, since the store has '
        'nothing newer.',
      );
    }

    if (isClosed && !wasClosed) _close();
    if (!isClosed && wasClosed) _open();
  }

  static MagicStarterRequiredUpdate _describe(StoreReleaseReading reading) {
    final int minimum = reading.minimumBuild!;
    final String version = reading.info.version;

    return MagicStarterRequiredUpdate(
      installedBuild: reading.installedBuild,
      minimumBuild: minimum,
      installedVersion: version.isEmpty ? null : version,
      minimumVersion: reading.versionOf(minimum),
      storeUrl: MagicStarterAppBuild.storeUrl(reading.info),
    );
  }

  static void _close() {
    if (_required.value?.storeUrl == null) {
      Log.warning(
        '[RequiredUpdateGate] magic_starter.store_review.app_store_id is not '
        'set; the required-update view cannot open the App Store.',
      );
    }

    // Before the first page is built the guard alone is enough: it redirects
    // the location the router starts at.
    final MagicRouter router = MagicRouter.instance;
    if (router.navigatorKey.currentContext == null) return;

    // A visitor on a sign-in page is on the way to the url that is already
    // held. Anywhere else the open page is newer than it.
    if (_hasPage) {
      final GoRouterState page = router.routerConfig.state;
      final bool signingIn =
          page.matchedLocation == MagicStarterConfig.loginRoute() ||
          EnsureAuthenticated.isGuestRoute(page.matchedLocation);
      if (!signingIn || !router.hasIntendedUrl) hold(page.uri);
    }
    _watchStack();
    _replaceStack();
  }

  static void _open() {
    _stack?.removeListener(_holdStack);
    _stack = null;

    // Taken before anything returns: a url left behind would send a later
    // sign-in to a page nobody asked for.
    final MagicRouter router = MagicRouter.instance;
    final String? held = router.pullIntendedUrl();
    if (router.navigatorKey.currentContext == null) return;
    if (!_isAtGate()) return;

    // `backTo` replaces the stack without recording the gate in the history,
    // so a later `back()` cannot return to it.
    MagicRoute.backTo(
      MagicStarterNextPath.parseRouted(held) ?? MagicStarterConfig.homeRoute(),
    );
  }

  /// Whether the router shows a page. It has none before its first location is
  /// resolved and after a redirect error, where reading its state throws.
  static bool get _hasPage => MagicRouter
      .instance
      .routerConfig
      .routerDelegate
      .currentConfiguration
      .isNotEmpty;

  static bool _isAtGate() =>
      _hasPage &&
      MagicStarterConfig.isRequiredUpdateRoute(
        MagicRouter.instance.routerConfig.state.matchedLocation,
      );

  /// Through go_router itself: `MagicRoute.to` would record the page being
  /// left in the history and could push instead of replacing.
  static void _replaceStack() => MagicRouter.instance.routerConfig.go(
    MagicStarterConfig.requiredUpdateRoute(),
  );

  static void _watchStack() {
    final Listenable stack = MagicRouter.instance.routerConfig.routerDelegate;
    if (identical(_stack, stack)) return;

    _stack?.removeListener(_holdStack);
    _stack = stack..addListener(_holdStack);
  }

  /// Brings the stack back to the gate alone whenever it is not.
  ///
  /// Two ways lead there. A page whose `canDismiss` refused to close kept the
  /// gate from replacing it, and has closed now; and a push the guard
  /// redirected put a second copy of the gate on the first. Deferred because
  /// the delegate notifies in the middle of the change, sometimes in a build.
  static void _holdStack() {
    scheduleMicrotask(() {
      if (!isClosed || _stack == null) return;

      // The delegate's list and not `canPop()`: the Navigator has not rebuilt
      // with the pushed page yet.
      final int pages = MagicRouter
          .instance
          .routerConfig
          .routerDelegate
          .currentConfiguration
          .matches
          .length;
      if (pages > 1 || !_isAtGate()) _replaceStack();
    });
  }
}
