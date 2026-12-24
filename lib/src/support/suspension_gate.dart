import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../configuration/magic_starter_config.dart';
import '../facades/magic_starter.dart';
import '../http/controllers/concerns/navigates_routes.dart';
import '../middleware/ensure_authenticated.dart';
import '../middleware/redirect_to_suspended.dart';
import '../models/magic_starter_suspension.dart';
import 'required_update_gate.dart';

/// Stops the app at the suspended view while the server refuses the signed-in
/// account, behind `magic_starter.features.suspensions`.
///
/// A refused request ([recordRefusal]) and a user that carries `suspension`
/// close it. Closing replaces the page stack with one route, and
/// [RedirectToSuspended] sends every other navigation there but the paths of
/// [MagicStarterConfig.suspensionOpenPaths], where the server still answers.
/// The page that was open, or the last link that arrived meanwhile, is where
/// the app continues once the gate opens.
///
/// A suspension belongs to one session: a sign-out or another account opens
/// the gate, and nothing here ever ends a session. [RequiredUpdateGate] wins
/// while both are closed.
///
/// ## Failure mode
///
/// Only a user the server sent opens the gate for the same session: a cached
/// one without the key does not, and a failed read moves nothing.
abstract final class SuspensionGate {
  /// The `MagicStarter.view` key of the view the gate shows.
  static const String viewKey = 'account.suspended';

  /// The least time between two reads the gate makes by itself.
  static const Duration checkInterval = Duration(minutes: 1);

  /// The longest a timer runs before the clock is read again. A browser fires
  /// one of more than 24 days at once.
  static const Duration _longestTimer = Duration(days: 1);

  /// Holds [_suspension] once something has read it.
  static ValueNotifier<MagicStarterSuspension?>? _held;

  /// What the view is told, `null` while the gate is open. Only
  /// [resetForTesting] replaces it.
  static ValueNotifier<MagicStarterSuspension?> get _suspension =>
      _held ??= ValueNotifier<MagicStarterSuspension?>(null);

  /// The id of the account the gate closed for.
  static String? _account;

  /// Where the app continues once the gate opens. Kept apart from the router's
  /// intended url, which a sign-in and the required-update gate both use.
  static String? _heldUrl;

  /// The id of the account [_heldUrl] was held for.
  static String? _heldFor;

  static AppLifecycleListener? _lifecycle;

  /// The auth notifier [_judgeHeldUser] is listening to.
  static Listenable? _authState;

  /// The router delegate [_settleStack] is listening to.
  static Listenable? _stack;

  /// Runs until the suspension should have ended.
  static Timer? _end;

  static Future<MagicStarterSuspensionCheck>? _check;
  static DateTime? _lastCheckAt;

  /// The highest request id sent, and the one that was the highest when the
  /// last read that found no suspension was sent. The server judged everything
  /// up to that one before the read, so a refusal of it that arrives later
  /// says nothing new.
  static int _lastRequest = 0;
  static int _settledThrough = 0;

  /// Whether the app is stopped at the suspended view.
  static bool get isClosed => _held?.value != null;

  /// Where the app continues, `null` when it is no page of the app or was held
  /// for another account. The guard reads it too: leaving an open path after
  /// the gate has opened asks the guard about the route beneath before
  /// [_settle] runs.
  static String? get heldPage => _heldFor == '${Auth.id()}'
      ? MagicStarterNextPath.parseRouted(_heldUrl)
      : null;

  // -------------------------------------------------------------------------
  // Wiring
  // -------------------------------------------------------------------------

  /// Registers the gate's route and the guard in front of every other one.
  static void install() {
    MagicRoute.page(
      MagicStarterConfig.suspendedRoute(),
      () => ValueListenableBuilder<MagicStarterSuspension?>(
        valueListenable: _suspension,
        builder: (context, suspension, _) => suspension == null
            ? const SizedBox.shrink()
            : MagicStarter.view.makeFor(viewKey, suspension),
      ),
    ).title('magic_starter.titles.suspended').transition(RouteTransition.none);
    Kernel.addGlobal(RedirectToSuspended.new);
  }

  /// Follows the session from here on, and judges the user a restore has
  /// already set.
  static void start() {
    final Listenable authState = Auth.stateNotifier;
    if (!identical(_authState, authState)) {
      _authState?.removeListener(_judgeHeldUser);
      _authState = authState..addListener(_judgeHeldUser);
    }
    _lifecycle?.dispose();
    _lifecycle = AppLifecycleListener(onResume: _onResume);

    _judgeHeldUser();
  }

  /// Releases everything the gate holds, for a test. No listener is told, and
  /// a read still under way moves nothing afterwards.
  static void resetForTesting() {
    _authState?.removeListener(_judgeHeldUser);
    _authState = null;
    _lifecycle?.dispose();
    _lifecycle = null;
    _stopWatchingStack();
    _end?.cancel();
    _end = null;
    _held?.dispose();
    _held = null;
    _account = null;
    _heldUrl = null;
    _heldFor = null;
    _check = null;
    _lastCheckAt = null;
    _lastRequest = 0;
    _settledThrough = 0;
  }

  // -------------------------------------------------------------------------
  // What moves the gate
  // -------------------------------------------------------------------------

  /// Notes a request the driver is about to send.
  static void noteRequest(int? id) {
    if (id != null && id > _lastRequest) _lastRequest = id;
  }

  /// Closes the gate on the refusal of the current session's [requestId].
  static void recordRefusal(
    MagicStarterSuspension suspension, {
    int? requestId,
  }) {
    if (!Auth.check()) return;
    if (requestId != null && requestId <= _settledThrough) return;

    _set(suspension);
  }

  /// Takes the held user as the server's word on the account. Called after a
  /// sign-in and a sync, the two moments the server has just sent it.
  static void judgeServerUser() {
    if (Auth.check()) _set(_suspensionOfUser());
  }

  /// Judges the held user on any change of the session. It may be a cached
  /// copy, so it closes the gate and opens it only for another session.
  static void _judgeHeldUser() {
    if (!Auth.check()) {
      _check = null;
      _lastCheckAt = null;
      _heldUrl = null;
      _set(null);
      return;
    }

    final MagicStarterSuspension? suspension = _suspensionOfUser();
    final DateTime now = Carbon.now().toDateTime;
    if (suspension != null && !suspension.hasEndedAt(now)) {
      _set(suspension);
    } else if (isClosed && _account != '${Auth.id()}') {
      _heldUrl = null;
      _set(null);
    }
  }

  static MagicStarterSuspension? _suspensionOfUser() {
    final Map<String, dynamic>? wire = Auth.user()?.get<Map<String, dynamic>>(
      'suspension',
    );

    return wire == null ? null : MagicStarterSuspension.fromMap(wire);
  }

  static void _set(MagicStarterSuspension? next) {
    final bool wasClosed = isClosed;
    _suspension.value = next;
    _account = next == null ? null : '${Auth.id()}';
    _awaitEnd();

    if (isClosed && !wasClosed) _close();
    if (!isClosed && wasClosed) _open();
  }

  // -------------------------------------------------------------------------
  // Reading again
  // -------------------------------------------------------------------------

  /// Reads the user again, whose answer opens the gate or keeps it closed.
  /// Never throws; a call during a read shares it.
  static Future<MagicStarterSuspensionCheck> checkAgain() {
    final Future<MagicStarterSuspensionCheck>? running = _check;
    if (running != null) return running;

    late final Future<MagicStarterSuspensionCheck> check;
    check = _readUser().whenComplete(() {
      // A sign-out during the read has already let go of it.
      if (identical(_check, check)) _check = null;
    });

    return _check = check;
  }

  static Future<MagicStarterSuspensionCheck> _readUser() async {
    _lastCheckAt = Carbon.now().toDateTime;
    final int sentBefore = _lastRequest;

    try {
      final Model? user = await Auth.refreshUser();
      if (user == null) return MagicStarterSuspensionCheck.failed;
    } catch (error, stackTrace) {
      // The type only: the message may quote the user.
      Log.error(
        '[SuspensionGate] the user could not be read (${error.runtimeType}).\n'
        '$stackTrace',
      );

      return MagicStarterSuspensionCheck.failed;
    }
    if (isClosed) return MagicStarterSuspensionCheck.stillSuspended;

    _settledThrough = sentBefore;

    return MagicStarterSuspensionCheck.lifted;
  }

  static void _onResume() {
    if (!isClosed) return;

    // A timer stands still while the device sleeps.
    _awaitEnd();

    final DateTime? last = _lastCheckAt;
    if (last != null) {
      final Duration elapsed = Carbon.now().toDateTime.difference(last);
      if (!elapsed.isNegative && elapsed < checkInterval) return;
    }
    unawaited(checkAgain());
  }

  /// Reads the user when the suspension should have ended, and once every
  /// [checkInterval] after it: the device's clock may be ahead of the server's,
  /// and the read may fail.
  static void _awaitEnd() {
    _end?.cancel();
    _end = null;
    final DateTime? until = _held?.value?.until;
    if (until == null) return;

    final Duration left = until.difference(Carbon.now().toDateTime);
    final Duration wait = left <= Duration.zero
        ? checkInterval
        : (left < _longestTimer ? left : _longestTimer);
    _end = Timer(wait, _onTimer);
  }

  static Future<void> _onTimer() async {
    final DateTime now = Carbon.now().toDateTime;
    if (_held?.value?.hasEndedAt(now) ?? false) await checkAgain();

    _awaitEnd();
  }

  // -------------------------------------------------------------------------
  // The page stack
  // -------------------------------------------------------------------------

  /// Remembers [uri] as where the app continues once the gate opens. The pages
  /// of a signed-out visitor and of either gate are no such place.
  static void hold(Uri uri) {
    _watchStack();

    final String path = uri.path;
    if (path == MagicStarterConfig.loginRoute() ||
        EnsureAuthenticated.isGuestRoute(path) ||
        MagicStarterConfig.isSuspendedRoute(path) ||
        MagicStarterConfig.isRequiredUpdateRoute(path)) {
      return;
    }

    _heldUrl = Uri(
      path: path,
      query: uri.hasQuery ? uri.query : null,
    ).toString();
    _heldFor = '${Auth.id()}';
  }

  static void _close() {
    // Before the first page is built the guard alone is enough: it redirects
    // the location the router starts at. The required-update gate leads here
    // through the guard once it opens.
    if (MagicRouter.instance.navigatorKey.currentContext == null) return;
    if (RequiredUpdateGate.isClosed) return;

    if (_pages.isNotEmpty) hold(MagicRouter.instance.routerConfig.state.uri);
    _watchStack();
    _replaceStack();
  }

  static void _open() {
    if (MagicRouter.instance.navigatorKey.currentContext == null) {
      _heldUrl = null;
      return;
    }

    // The required-update gate continues at the router's intended url.
    if (RequiredUpdateGate.isClosed) {
      final String? held = heldPage;
      if (held != null) MagicRouter.instance.setIntendedUrl(held);
      _heldUrl = null;
      _stopWatchingStack();
      return;
    }

    _watchStack();
    _settle();
  }

  /// Through go_router itself: `MagicRoute.to` would record the page being
  /// left in the history and could push instead of replacing.
  static void _replaceStack() =>
      MagicRouter.instance.routerConfig.go(MagicStarterConfig.suspendedRoute());

  static void _watchStack() {
    final Listenable stack = MagicRouter.instance.routerConfig.routerDelegate;
    if (identical(_stack, stack)) return;

    _stack?.removeListener(_settleStack);
    _stack = stack..addListener(_settleStack);
  }

  static void _stopWatchingStack() {
    _stack?.removeListener(_settleStack);
    _stack = null;
  }

  /// Deferred because the delegate notifies in the middle of the change,
  /// sometimes in a build.
  static void _settleStack() => scheduleMicrotask(() {
    if (_stack != null && !RequiredUpdateGate.isClosed) _settle();
  });

  /// Brings the stack in line with the gate.
  ///
  /// Closed, it holds the gate and open paths alone, and the gate once: a page
  /// whose `canDismiss` refused has closed, or a push the guard redirected put
  /// a second copy on the first. Open, the gate may still lie under an open
  /// path, and is left when that one closes, or at once on a change of the auth
  /// state, which has the router ask its guards again.
  static void _settle() {
    final List<String> pages = _pages;
    final int gates = pages.where(MagicStarterConfig.isSuspendedRoute).length;

    if (isClosed) {
      final bool isAllowed =
          gates <= 1 &&
          pages.every(
            (String page) =>
                MagicStarterConfig.isSuspendedRoute(page) ||
                MagicStarterConfig.isOpenWhileSuspended(page),
          );
      if (!isAllowed) _replaceStack();
      return;
    }

    if (gates == 0) {
      _heldUrl = null;
      _stopWatchingStack();
      return;
    }

    // Signed out, nothing of the session stays under the login page.
    if (Auth.check() && !MagicStarterConfig.isSuspendedRoute(pages.last)) {
      return;
    }

    final String? held = heldPage;
    _heldUrl = null;
    _stopWatchingStack();

    // `backTo` replaces the stack without recording the gate in the history,
    // so a later `back()` cannot return to it.
    MagicRoute.backTo(
      Auth.check()
          ? held ?? MagicStarterConfig.homeRoute()
          : MagicStarterConfig.loginRoute(),
    );
  }

  /// The location of every page the router holds, bottom first.
  static List<String> get _pages {
    final List<String> pages = <String>[];
    void collect(List<RouteMatchBase> matches) {
      for (final RouteMatchBase match in matches) {
        if (match is ShellRouteMatch) {
          collect(match.matches);
        } else {
          pages.add(match.matchedLocation);
        }
      }
    }

    collect(
      MagicRouter
          .instance
          .routerConfig
          .routerDelegate
          .currentConfiguration
          .matches,
    );

    return pages;
  }
}
