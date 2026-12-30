import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:magic_notifications/magic_notifications.dart';
import 'package:magic_payments/magic_payments.dart';

import '../configuration/magic_starter_config.dart';
import '../facades/magic_starter.dart';
import '../http/controllers/concerns/stops_notification_services.dart';
import '../http/controllers/magic_starter_analytics_preference_controller.dart';
import '../http/controllers/magic_starter_handoff_controller.dart';
import '../http/controllers/magic_starter_pending_sign_up_controller.dart';
import '../http/controllers/magic_starter_social_link_controller.dart';
import '../http/client_context_interceptor.dart';
import '../http/magic_starter_guest_claim.dart';
import '../http/suspended_interceptor.dart';
import '../http/switched_off_interceptor.dart';
import '../magic_starter_manager.dart';
import '../support/app_build.dart';
import '../middleware/ensure_email_verified.dart';
import '../support/remote_config.dart';
import '../support/required_update_gate.dart';
import '../support/suspension_gate.dart';
import '../support/unfinished_sign_out.dart';
import '../ui/components/dialog/modal_presenter.dart';

/// Reloads the app when `Auth.restore()`'s background user sync CHANGED the
/// user: after a write that calls `Auth.restore()` (team rename, invitation
/// accept, profile updates), whose answer carries the new `current_team`,
/// `all_teams` or profile fields. The remount a frame later discards any
/// toast shown just before it.
///
/// A sync that only confirms the user the guard already held
/// (`AuthRestored.changed` false, the usual cold boot or web hot restart with
/// a warm cache) reloads nothing. Reloading on it remounted the whole app
/// about a second after its first frame, tearing down any overlay the user
/// had just opened and swallowing any toast, for a user identical to the one
/// on screen.
///
/// A team switch (`switch` or create-then-switch,
/// `MagicStarterTeamController._applySwitchedUser`) no longer comes through
/// here: it applies the switch answer's user, which flips magic's
/// `SessionScope` identity synchronously and resets the scoped screens with no
/// remount, so a "switched team" toast survives.
///
/// Nothing reloads while a handoff holds the screen
/// ([MagicStarterHandoffController.holdsHandoff]): the visitor that opens
/// `/auth/handoff` over a stored session is about to be asked who to continue
/// as, and the remount would run the screen a second time over a code the
/// first run already spent.
///
/// Nor while [SuspensionGate] is closed: no screen of the account is open, and
/// the remount would take away what the suspended page just answered.
class _ReloadOnAuthRestored extends MagicListener<AuthRestored> {
  @override
  Future<void> handle(AuthRestored event) async {
    if (!event.changed) return;
    if (Magic.isRegistered<MagicStarterHandoffController>() &&
        MagicStarterHandoffController.instance.holdsHandoff) {
      return;
    }
    if (SuspensionGate.isClosed) return;

    // Soft reload the app to refresh all team-scoped data
    Magic.reload();
  }
}

/// Calls the host's [MagicStarterManager.onLogin] hook after a fresh sign-in.
///
/// Fires on `AuthLogin`, dispatched at the end of `BaseGuard.startSession` for
/// every sign-in path (password, two-factor challenge, social, guest, phone
/// OTP). Deliberately NOT `AuthRestored`: a cold-boot restore of a stored
/// session dispatches it from `Auth.restore()`'s own background sync (never
/// offline, never on a failed sync, never without a `userEndpoint`
/// configured), and a team switch flips the session through `SessionScope`
/// instead of dispatching it at all (see `_ReloadOnAuthRestored`); neither
/// path ever dispatches `AuthLogin`, and neither is a fresh sign-in the host
/// should react to a second time.
class _CallOnLoginHook extends MagicListener<AuthLogin> {
  @override
  Future<void> handle(AuthLogin event) async {
    final onLogin = MagicStarter.manager.onLogin;
    if (onLogin == null) return;

    // Unawaited and logged rather than rethrown: `EventDispatcher.dispatch`
    // only catches what a listener's `handle` itself throws while awaited, and
    // a throw surfacing AFTER this method returns would become an unhandled
    // async error. It also keeps a broken host hook from failing the sign-in
    // that triggered it.
    unawaited(
      onLogin().catchError((Object error, StackTrace stackTrace) {
        Log.error('[MagicStarter] onLogin hook failed: $error\n$stackTrace');
      }),
    );
  }
}

/// Records a guest sign-in, and claims a recorded guest on a real one.
///
/// The record is local and awaited, so a claim can never race an unwritten
/// record. The claim does network work and runs unawaited:
/// `EventDispatcher.dispatch` awaits every listener, so awaiting it here would
/// hold `Auth.login` for a round trip.
///
/// After a sign-out that did not finish, the record may be the one that
/// sign-out should have dropped, so it is dropped here and nothing is claimed.
class _RecordOrClaimGuest extends MagicListener<AuthLogin> {
  @override
  Future<void> handle(AuthLogin event) async {
    if (event.user.get<bool>('is_guest') == true) {
      await MagicStarterGuestClaim.instance.record(event.user);
      return;
    }

    if (await UnfinishedSignOut.isPending()) {
      await MagicStarterGuestClaim.forget();
      return;
    }

    MagicStarterGuestClaim.instance.claimInBackground();
  }
}

/// Claims a recorded guest when a stored session is restored, which covers a
/// sign-in whose claim could not reach the API before the app closed.
///
/// Unawaited for the reason [_RecordOrClaimGuest] gives, and because a
/// cold-boot restore runs inside `Magic.init`.
class _ClaimGuestOnRestore extends MagicListener<AuthRestored> {
  @override
  Future<void> handle(AuthRestored event) async {
    MagicStarterGuestClaim.instance.claimInBackground();
  }
}

/// Drops the guest record, and the claim in flight, on every sign-out.
///
/// Awaited inside [handle], so it is gone before `Auth.logout()` returns: an
/// unawaited delete would let a sign-in that follows at once read the record,
/// and the next person on the device would claim the previous viewer's rows.
/// A local vault delete is quick, so this blocks nothing noticeable.
class _ForgetGuestOnLogout extends MagicListener<AuthLogout> {
  @override
  Future<void> handle(AuthLogout event) => MagicStarterGuestClaim.forget();
}

/// Drops a sign-up still waiting for its address on every sign-out.
class _ForgetPendingSignUpOnLogout extends MagicListener<AuthLogout> {
  @override
  Future<void> handle(AuthLogout event) =>
      MagicStarterPendingSignUpController.forgetStored();
}

/// Drops a social sign-in still waiting for its link on every sign-out.
class _ForgetSocialLinkOnLogout extends MagicListener<AuthLogout> {
  @override
  Future<void> handle(AuthLogout event) =>
      MagicStarterSocialLinkController.forgetStored();
}

/// Drops the reminder of an unfinished sign-out once somebody signs in, so the
/// next start does not end their session.
class _ForgetUnfinishedSignOut extends MagicListener<AuthLogin> {
  @override
  Future<void> handle(AuthLogin event) => UnfinishedSignOut.forget();
}

/// Applies the account's "Share usage data" choice on this device once a
/// session starts ([AuthLogin]) or is confirmed by the API ([AuthRestored]).
///
/// The restore leg is what carries a choice made on another device to this
/// one on its next launch. Unawaited for the reason [_RecordOrClaimGuest]
/// gives: the read is a round trip and the dispatcher awaits every listener.
class _ApplyAccountAnalyticsPreference<E extends MagicEvent>
    extends MagicListener<E> {
  @override
  Future<void> handle(E event) async {
    unawaited(MagicStarterServiceProvider._syncAnalyticsPreference());
  }
}

/// Drops this device's copy of the account's analytics choice on every
/// sign-out, so the next account starts from the device default.
///
/// Unawaited, because the lift takes its turn in the device apply queue and
/// the dispatcher awaits every listener. A host hook that awaits an
/// authenticated request is mid-turn when a failed token refresh makes magic
/// await `Auth.logout()`; waiting for that turn here would make the hook, the
/// request, the sign-out and every later apply wait on one another for good.
/// The order a sign-in that follows at once needs (the lift, then the next
/// account's answer) holds without waiting: the lift joins the queue before
/// this handler returns, and a later apply joins behind it.
class _ForgetAnalyticsPreferenceOnLogout extends MagicListener<AuthLogout> {
  @override
  Future<void> handle(AuthLogout event) async {
    unawaited(MagicStarterServiceProvider._forgetAnalyticsPreference());
  }
}

/// Drops the announcements of the account that is gone, on a sign-in and on a
/// sign-out.
///
/// Awaited as far as the device, so they are off it before `Auth.logout()`
/// returns. The read that follows runs unawaited inside: a sign-in never waits
/// for the backend.
class _ForgetRemoteConfigAccount<E extends MagicEvent>
    extends MagicListener<E> {
  @override
  Future<void> handle(E event) =>
      MagicStarterRemoteConfig.instance.forgetAccount();
}

/// Hands [SuspensionGate] a user the server has just sent, with a sign-in
/// ([AuthLogin]) or a sync ([AuthRestored]).
class _JudgeSuspension<E extends MagicEvent> extends MagicListener<E> {
  @override
  Future<void> handle(E event) async => SuspensionGate.judgeServerUser();
}

/// Service provider for Magic Starter.
///
/// Register in your app's kernel:
///
/// ```dart
/// (app) => MagicStarterServiceProvider(app),
/// ```
class MagicStarterServiceProvider extends ServiceProvider {
  MagicStarterServiceProvider(super.app);

  @override
  void register() {
    // Register manager singleton.
    app.singleton('magic_starter', () => MagicStarterManager());

    // Ahead of the reload, which asks the gate for its verdict on this user.
    if (MagicStarterConfig.hasSuspensionFeatures()) {
      EventDispatcher.instance
        ..register(AuthLogin, [() => _JudgeSuspension<AuthLogin>()])
        ..register(AuthRestored, [() => _JudgeSuspension<AuthRestored>()]);
    }

    // Register event listener to reload the app after a confirmed restore.
    EventDispatcher.instance.register(AuthRestored, [
      () => _ReloadOnAuthRestored(),
    ]);

    // Register event listener to call the host's onLogin hook on sign-in.
    EventDispatcher.instance.register(AuthLogin, [() => _CallOnLoginHook()]);

    // The next person on the device must not finish somebody else's sign-up.
    if (MagicStarterConfig.hasRegistrationFeatures()) {
      EventDispatcher.instance.register(AuthLogout, [
        () => _ForgetPendingSignUpOnLogout(),
      ]);
    }
    if (MagicStarterConfig.hasSocialLoginFeatures()) {
      EventDispatcher.instance.register(AuthLogout, [
        () => _ForgetSocialLinkOnLogout(),
      ]);
    }

    // Read at register time: `Magic.init` loads config before any provider
    // registers, and a feature that is off must leave no listener behind.
    if (MagicStarterConfig.hasGuestAuthFeatures()) {
      EventDispatcher.instance
        ..register(AuthLogin, [() => _RecordOrClaimGuest()])
        ..register(AuthRestored, [() => _ClaimGuestOnRestore()])
        ..register(AuthLogout, [() => _ForgetGuestOnLogout()]);
    }

    // After the guest listener, which reads what this one clears.
    EventDispatcher.instance.register(AuthLogin, [
      () => _ForgetUnfinishedSignOut(),
    ]);

    // The flag alone decides registration. The host's `applyAnalyticsOptOut`
    // hook is read when an event arrives, and `boot()` refuses a missing one.
    if (MagicStarterConfig.hasAnalyticsFeatures()) {
      EventDispatcher.instance
        ..register(AuthLogin, [
          () => _ApplyAccountAnalyticsPreference<AuthLogin>(),
        ])
        ..register(AuthRestored, [
          () => _ApplyAccountAnalyticsPreference<AuthRestored>(),
        ])
        ..register(AuthLogout, [() => _ForgetAnalyticsPreferenceOnLogout()]);
    }

    if (MagicStarterConfig.hasRemoteConfigFeatures()) {
      EventDispatcher.instance
        ..register(AuthLogin, [() => _ForgetRemoteConfigAccount<AuthLogin>()])
        ..register(AuthLogout, [
          () => _ForgetRemoteConfigAccount<AuthLogout>(),
        ]);
    }

    if (MagicStarterConfig.hasRequiredUpdateFeatures()) {
      RequiredUpdateGate.install();
    }
    if (MagicStarterConfig.hasSuspensionFeatures()) SuspensionGate.install();

    // An alias nobody registered fails the whole router, and an app that
    // updates the package has never named this one. One the app registers,
    // before or after, stays.
    if (Kernel.unresolvable(<String>['verified']).isNotEmpty) {
      Kernel.register('verified', EnsureEmailVerified.new);
    }

    // Declared at register time rather than in `boot()`, which is what this
    // provider used to do. `Magic.init` calls every provider's `register()`
    // before any provider's `boot()`, and the app's own
    // `AuthServiceProvider.boot()` restores a stored session in between: a
    // resolver declared only in THIS provider's `boot()` (which runs after
    // `AuthServiceProvider`'s own, on the ordering this file documents at
    // `_declarePushIdentityOnSignIn`) missed that launch restore entirely and
    // read it under the plain user-id default, so the team-aware identity
    // only started applying on the FIRST bump after this provider's boot,
    // forcing a second full reset of every scoped holder right after the
    // first. Both resolvers read state lazily when called, so nothing is
    // read at register time and moving them here costs nothing.
    _declareSessionIdentity();
    _declareStoreBillable();
  }

  @override
  Future<void> boot() async {
    // The account's "Share usage data" choice applies through the host's hook
    // and nothing else, so a missing hook would let an opted-out account keep
    // being collected. Refused first, before this provider changes anything.
    // The hook is set in the host's own provider boot, which runs before this
    // one (see `_declarePushIdentityOnSignIn` for the ordering).
    if (MagicStarterConfig.hasAnalyticsFeatures()) {
      MagicStarterAnalyticsPreferenceController.requireApplyHook();
    }

    // Ahead of the first request this provider makes.
    _interceptRequests();

    // First, so nothing below declares or reads a session that is over.
    await UnfinishedSignOut.finish();

    final teamsEnabled =
        Config.get<bool>('magic_starter.features.teams', false) ?? false;
    if (teamsEnabled && MagicStarter.manager.teamResolver == null) {
      Log.warning(
        '[MagicStarter] Teams feature is enabled but no team resolver '
        'is configured. Call MagicStarter.useTeamResolver() in your AppServiceProvider.',
      );
    }

    // Register Gate abilities for profile section visibility.
    // Each ability returns true for non-guest users, false for guests.
    // Host apps can override by re-defining any ability after this provider boots.
    _registerGateAbilities();

    // 1. Check if primary color is defined in Wind UI theme.
    // 2. If not, register 'indigo' as the fallback primary color.
    // 3. Emit info log to notify about the fallback.
    _bootPrimaryColorFallback();

    // An overlay route follows the modal theme: a dialog from its breakpoint up
    // under `adaptive`, the sheet it has always been otherwise. A host that
    // wants another rule calls `MagicRoute.useOverlayPresentation` after this
    // provider boots.
    MagicRoute.useOverlayPresentation(ModalPresenter.overlayPresentation);

    // package_info_plus reads `version.json` once and caches the answer for
    // the process. Reading it at boot pins the build of the bundle that is
    // running; a first read later could already see the next deploy and report
    // it as the running one: the update banner would then stay hidden and the
    // version caption would name a build that is not loaded. The client headers
    // leave the build out until it is known, on every platform.
    if (MagicStarterConfig.hasClientContextHeadersFeatures() ||
        MagicStarterAppBuild.isWeb &&
            (MagicStarterConfig.hasAppUpdateFeatures() ||
                MagicStarterConfig.hasReleasesFeatures())) {
      unawaited(MagicStarterAppBuild.prime());
    }

    // Not awaited: the app starts while the feed is read, and the gate closes
    // when the answer says so.
    if (MagicStarterConfig.hasRequiredUpdateFeatures()) {
      RequiredUpdateGate.start();
    }
    if (MagicStarterConfig.hasSuspensionFeatures()) SuspensionGate.start();
    if (MagicStarterConfig.hasRemoteConfigFeatures()) {
      MagicStarterRemoteConfig.instance.start();
    }

    _forgetIntendedUrlOnSignOut();
    _declarePushIdentityOnSignIn();
    _applySavedLocaleOnSignIn();
    _releasePushDeviceBeforeLogout();
    _revokeTokenBeforeLogout();
    await _applyCachedAnalyticsOptOut();
  }

  /// The driver [_interceptRequests] added its interceptors to, compared by
  /// identity so that a second boot adds none twice.
  static NetworkDriver? _interceptedDriver;

  /// Adds the starter's interceptors to the `Http` facade's driver, the ones
  /// whose feature is on. A driver built apart from it carries none.
  ///
  /// At boot and not at register: resolving the driver fixes its base url and
  /// headers, which a host may still set in its own provider's boot.
  void _interceptRequests() {
    final bool sendsContext =
        MagicStarterConfig.hasClientContextHeadersFeatures();
    final bool readsSwitches = MagicStarterConfig.hasRemoteConfigFeatures();
    final bool readsSuspensions = MagicStarterConfig.hasSuspensionFeatures();
    if (!sendsContext && !readsSwitches && !readsSuspensions) return;
    if (!Magic.bound('network')) return;

    final NetworkDriver driver = Magic.make<NetworkDriver>('network');
    if (identical(_interceptedDriver, driver)) return;

    _interceptedDriver = driver;
    if (sendsContext) driver.addInterceptor(ClientContextInterceptor());
    if (readsSwitches) driver.addInterceptor(SwitchedOffInterceptor());
    if (readsSuspensions) driver.addInterceptor(SuspendedInterceptor());
  }

  /// Applies the opt-out cached on this device before the first screen.
  ///
  /// An analytics package usually keeps its opt-out in memory, so without this
  /// a cold start collects until the account's answer arrives, and offline it
  /// never does. Logged rather than rethrown: a vault that cannot be read must
  /// not fail the app's boot.
  Future<void> _applyCachedAnalyticsOptOut() async {
    if (!MagicStarterConfig.hasAnalyticsFeatures()) return;

    try {
      await MagicStarterAnalyticsPreferenceController.applyCachedOnDevice();
    } catch (error, stackTrace) {
      Log.error(
        '[MagicStarter] cached analytics opt-out could not be applied: '
        '$error\n$stackTrace',
      );
    }
  }

  /// Reads the signed-in account's analytics choice and applies it on this
  /// device, without calling `onAnalyticsPreferenceChanged`: nothing changed.
  ///
  /// A refused or failed read changes nothing, so the cached choice stays in
  /// force. Logged rather than rethrown because it runs unawaited.
  static Future<void> _syncAnalyticsPreference() async {
    if (!MagicStarterConfig.hasAnalyticsFeatures()) return;

    final Object? accountId = Auth.id();
    if (accountId == null) return;
    final int saves = MagicStarterAnalyticsPreferenceController.saveGeneration;

    try {
      final MagicResponse response = await Http.get('/user/analytics');
      if (!response.successful) return;

      final Map<String, dynamic> data = response.data as Map<String, dynamic>;

      // The answer belongs to the account that asked, and a save accepted
      // since is newer than it. Asked again once this apply's turn comes, not
      // only now: an earlier apply may still be running, and either can change
      // while this one waits behind it.
      await MagicStarterAnalyticsPreferenceController.applyOnDevice(
        data['opted_out'] as bool,
        isCurrent: () =>
            Auth.id() == accountId &&
            MagicStarterAnalyticsPreferenceController.saveGeneration == saves,
      );
    } catch (error, stackTrace) {
      Log.error(
        '[MagicStarter] account analytics preference could not be applied: '
        '$error\n$stackTrace',
      );
    }
  }

  /// Deletes this device's copy of the account's choice and, when it held an
  /// opt-out, lifts it, so the next account starts from the device default.
  ///
  /// Logged rather than rethrown: a sign-out must not fail on it.
  static Future<void> _forgetAnalyticsPreference() async {
    if (!MagicStarterConfig.hasAnalyticsFeatures()) return;

    try {
      await MagicStarterAnalyticsPreferenceController.forgetOnDevice();
    } catch (error, stackTrace) {
      Log.error(
        '[MagicStarter] account analytics preference could not be cleared: '
        '$error\n$stackTrace',
      );
    }
  }

  /// Tells magic's [SessionScope] that a session is the user AND the active
  /// team, so a team switch by the same user resets every scoped holder.
  ///
  /// The core default is the user id alone, which reads a team switch as no
  /// change and keeps the previous tenant's rows on screen. The team comes from
  /// the starter's resolver because a package cannot know the consumer's
  /// `User` class; without one the team leg is `null` and the user leg still
  /// does its job.
  ///
  /// Declared only, at register() so it is in place before any provider's
  /// boot runs (see [register]'s own note on why). `SessionScope.attach()`
  /// stays the app's call, made LAST in its own provider's `boot()`, so
  /// realtime, polling and locale already point at the new session before its
  /// data is refetched.
  void _declareSessionIdentity() {
    SessionScope.identity = () =>
        Auth.check() ? '${Auth.id()}:${MagicStarter.currentTeamId()}' : null;
  }

  /// Points [StoreIdentitySync] at the subject `magic_starter.billing.billable`
  /// names.
  ///
  /// Read once here, at register(), so an invalid value refuses the boot
  /// rather than binding purchases to the wrong subject; the id itself is
  /// read per sync, because the signed-in user and the active team both
  /// move. An app that pays as something else sets
  /// `StoreIdentitySync.billableId` after this provider registers.
  void _declareStoreBillable() {
    final MagicStarterBillable billable = MagicStarterConfig.billable();

    StoreIdentitySync.billableId = () =>
        MagicStarter.manager.billableId(billable);
  }

  /// Releases this device's push-state row on the backend before every user
  /// sign-out, while the token that authorises the release is still valid.
  ///
  /// Only when the notifications package is bound and the app names a
  /// push-state endpoint: without either there is no row to release, and a
  /// hook would cost every sign-out a no-op.
  void _releasePushDeviceBeforeLogout() {
    if (!Magic.bound('notifications')) return;
    if (!Notify.pushState.isConfigured) return;

    MagicStarter.manager.beforeLogout(Notify.pushState.release);
  }

  /// Revokes the session's token on the server before every sign-out that
  /// runs the before-logout hooks: the starter controller, `MagicStarter.signOut`
  /// ahead of a custom `onLogout`, and a host that calls
  /// `runBeforeLogoutHooks` itself.
  ///
  /// Without it a sign-out only forgot the token on the device, and the server
  /// kept honouring it until it expired. Registered after the push release,
  /// which needs the same token, so the revoke runs last among the starter's
  /// own hooks; a host hook registered after this provider boots runs after
  /// it, on a revoked token.
  void _revokeTokenBeforeLogout() {
    if (!Magic.bound('auth')) return;

    MagicStarter.manager.beforeLogout(_revokeToken);
  }

  /// The hook itself, a named static so a second boot registers nothing new
  /// (`MagicStarterManager.beforeLogout` drops a hook it already holds).
  ///
  /// `POST /auth/logout` deletes the token the request presents, which magic's
  /// `AuthInterceptor` attaches. A refusal is logged and the sign-out goes on;
  /// a throw is logged by `runBeforeLogoutHooks`, which never rethrows. A 401
  /// does not loop: the interceptor refreshes at most once per request, and
  /// the `Auth.logout()` it falls back to does not run these hooks.
  static Future<void> _revokeToken() async {
    if (!await Auth.hasToken()) return;

    final MagicResponse response = await Http.post('/auth/logout');
    if (response.successful) return;

    Log.warning(
      '[MagicStarter] server-side logout answered ${response.statusCode}; '
      'the token may stay valid until it expires.',
    );
  }

  /// The notifier [_declarePushIdentityOnSignIn] is currently subscribed to.
  ///
  /// Held and identity-compared for the same reasons [_authState] is; see the
  /// note there, including why a one-way latch was wrong.
  static ValueNotifier<int>? _pushAuthState;

  /// The subscription that re-declares once a push driver exists.
  static StreamSubscription<PushDriver>? _pushDriverArrival;

  /// Declares who this device is subscribed as, whenever a session begins.
  ///
  /// This is the half that was missing. [MagicStarterAuthController.logout]
  /// released push and nothing anywhere called `initializePush`, so the
  /// package tore down an identity it never established: an adopter who wired
  /// nothing got a device subscribed under no external id while the Laravel
  /// counterpart addressed `user_<id>`, and the only trace was a
  /// zero-recipient report on the server. Nothing on the client failed, which
  /// is why it survived so long.
  ///
  /// Hung off the auth notifier rather than off each authenticating call site,
  /// for the reason [_forgetIntendedUrlOnSignOut] gives at length: there are
  /// six ways into a session here (password, two-factor challenge, social,
  /// guest, phone otp) plus the one no call site can see, `Auth.restore()` on a
  /// cold boot, which is the ORDINARY launch for somebody already signed in.
  /// The notifier is the one funnel all of them pass through.
  ///
  /// Safe to run on every bump, which matters because the notifier bumps for
  /// reasons that are not a new session (a team switch calls `Auth.restore()`).
  /// `want` returns early when the intent is unchanged
  /// (`NotificationManager.want`), and the permission prompt it raises first
  /// is claimed once per process (`_autoRequestRaised`), so a repeat costs a
  /// vault read and nothing else.
  void _declarePushIdentityOnSignIn() {
    final ValueNotifier<int> notifier = Auth.stateNotifier;
    if (identical(_pushAuthState, notifier)) return;

    _pushAuthState?.removeListener(_declarePushIdentity);
    _pushAuthState = notifier..addListener(_declarePushIdentity);

    // The ordering the package documents at
    // `NotificationManager.onPushDriverAttached`: auth providers register
    // ahead of the notifications one, so a cold boot that restores a stored
    // session declares an identity while no driver exists to carry it. `want`
    // records the intent either way, but the permission ask is skipped (the
    // driver-less early return in `_autoRequestPermissionOnLogin`) and nothing
    // re-raises it, so the device sits unasked for the whole launch. This is
    // the package's own signal for coming back once a driver is there.
    unawaited(_pushDriverArrival?.cancel());
    _pushDriverArrival = Notify.manager.onPushDriverAttached.listen(
      (PushDriver _) => _declarePushIdentity(),
    );

    // And once, now, because on the ordinary cold boot BOTH triggers above
    // have already fired by the time this provider boots and neither replays.
    //
    // Providers boot in order (`Application.boot`) and this one goes last:
    // every doc here prescribes Auth, then Notifications, then Starter, and
    // dowel's installer appends to the END of the list. So
    // `AuthServiceProvider.boot` has already awaited `Auth.restore()`, whose
    // `BaseGuard.setUser` bumped the notifier, and
    // `NotificationServiceProvider.boot` has already attached the driver, on a
    // broadcast stream that hands nothing to a later subscriber. Subscribing
    // alone therefore declared nothing at all for somebody already signed in.
    //
    // The stream's own documentation says as much
    // (`NotificationManager.onPushDriverAttached`'s own doc): read
    // `pushDriverOrNull` for the current answer and listen for the next one.
    // This is the read half.
    //
    // What hid it is that a cold boot usually bumps a SECOND time: `restore()`
    // fires an unawaited `_syncUserFromApi()` that
    // lands after boot. That rescue is incidental and absent in three ordinary
    // states: a token with no cached user, a cached user with the network
    // down, and no `userEndpoint` configured.
    _declarePushIdentity();
  }

  /// The listener itself, a named static so it can be removed by identity.
  static void _declarePushIdentity() {
    if (!MagicStarterConfig.hasNotificationFeatures()) return;

    // A sign-out is answered here too, and the first version of this returned
    // instead. That was the same mistake this listener exists to avoid, made
    // on the other half: `MagicStarterAuthController.logout` and
    // `doDeleteAccount` release push themselves, while magic's
    // `AuthInterceptor` on a failed token refresh and a host's own
    // `Auth.logout()` never reach either. The intent is PERSISTED, so such a
    // device would stay subscribed as that account across restarts and keep
    // receiving its pushes. Declaring an identity is what creates that window,
    // so closing it belongs here.
    //
    // Harmless beside the controllers' own release: a second `want(null)`
    // returns early (`NotificationManager.want`).
    //
    // `check()` alone does not decide it, though. See
    // [_releaseIfTheSessionIsOver].
    if (!Auth.check()) {
      unawaited(_releaseIfTheSessionIsOver());
      return;
    }

    // A guest is declared as nobody. Nothing is ever sent to one, and an app
    // that opens a guest in the background on every launch would otherwise
    // subscribe every install under a throwaway id that is never deleted.
    // Released rather than skipped, because the intent is persisted: a guest
    // that follows a declared person with no sign-out between must not inherit
    // that person's subscription. A guest's promotion bumps the notifier with
    // the full account, which declares it here.
    if (MagicStarter.isGuest()) {
      unawaited(_releaseForGuest());
      return;
    }

    final String? id = Auth.id()?.toString();
    if (id == null || id.isEmpty) return;

    unawaited(
      Notify.initializePush('${MagicStarterConfig.pushExternalIdPrefix()}$id')
          .catchError((Object error, StackTrace stackTrace) {
            // Logged rather than rethrown: this runs off a ValueNotifier
            // callback, where a throw becomes an unhandled async error, and a
            // push identity the device could not declare is not a reason to
            // fail the sign-in that triggered it. The manager keeps the intent
            // and reports itself un-converged, so the next reconcile retries.
            Log.error(
              '[MagicStarter] push identity declaration failed: '
              '$error\n$stackTrace',
            );
          }),
    );
  }

  /// Releases the push identity and stops the poller, but only once the vault
  /// agrees the session is over.
  ///
  /// `Auth.check()` is `_user != null` (magic's `BaseGuard`), which is a
  /// different question from "is there a session". `restore()` on a stored
  /// token with no cached user AWAITS `_syncUserFromApi()`, and a transport
  /// failure keeps the session and returns without calling `setUser`: magic
  /// treats a statusCode 0 as "nobody answered" rather than as a rejected
  /// token, deliberately. So somebody signed in on a dead mobile link reaches
  /// this provider's boot with `check()` false and a perfectly good token.
  ///
  /// Releasing there is not free, which is what makes the extra read worth its
  /// await. `logoutPush()` clears the cached notifications unconditionally,
  /// and its `want(null)` reads the VAULT before the equality check (on
  /// purpose, so a signed-out boot can delete an id the vault still holds), so
  /// a device carrying `user_42` persists null and reaches `driver.logout()`.
  /// The first version of this listener therefore took a valid subscription
  /// away from somebody who had only gone through a tunnel, and gave it back
  /// on the next launch with a network.
  ///
  /// The token is the stronger signal and the ordering is what makes it safe:
  /// `BaseGuard.logout()` awaits `clearTokens()` BEFORE it bumps the notifier,
  /// so every real sign-out arrives here with nothing in the vault. The one
  /// case left is a `clearTokens()` that THREW, where the guard rethrows to
  /// its caller and this leaves the device subscribed while the app shows it
  /// signed out; a failed vault write is not a state this can reconcile from
  /// the outside.
  /// Logged rather than rethrown, for the reason the declaring branch gives:
  /// this runs unawaited off a `ValueNotifier` callback, where a throw becomes
  /// an unhandled async error. `Auth.hasToken()` reaches `Vault.get(tokenKey)`
  /// and fails when secure storage does; [stopNotificationServices] never
  /// throws.
  static Future<void> _releaseIfTheSessionIsOver() async {
    try {
      if (await Auth.hasToken()) return;

      // Both halves, the poller first: releasing the push identity while
      // leaving it running would swap one silent leak for another, a
      // `GET /notifications` with a dead token forever, and a 401 on a polling
      // request is not a path anything here watches. Both are idempotent, so
      // the case where a controller already ran them costs nothing.
      await stopNotificationServices('MagicStarterServiceProvider');
    } catch (error, stackTrace) {
      Log.error(
        '[MagicStarter] push identity release failed: $error\n$stackTrace',
      );
    }
  }

  /// Declares nobody on this device while a guest holds the session.
  ///
  /// `Notify.logoutPush()` is the one call that both clears the intent and
  /// takes the device's subscription back, and it is a no-op for a device that
  /// declared nobody, so every bump of a guest session costs one vault read.
  /// Logged rather than rethrown for the reason [_declarePushIdentity] gives.
  static Future<void> _releaseForGuest() async {
    try {
      await Notify.logoutPush();
    } catch (error, stackTrace) {
      Log.error(
        '[MagicStarter] guest push identity release failed: '
        '$error\n$stackTrace',
      );
    }
  }

  /// The notifier [_applySavedLocaleOnSignIn] is currently subscribed to.
  ///
  /// Held and identity-compared for the same reasons [_pushAuthState] is; see
  /// the note there.
  static ValueNotifier<int>? _localeAuthState;

  /// Applies a signed-in user's saved locale preference, whenever a session
  /// begins or is restored.
  ///
  /// Pre-login, magic's own `auto_detect_locale` already renders the device
  /// locale, and once a user carries a persisted `locale` preference this
  /// switches to it instead.
  ///
  /// Hung off `Auth.stateNotifier` rather than off `AuthLogin` alone, for the
  /// reason [_declarePushIdentityOnSignIn] gives at length: a cold-boot
  /// restore of a stored session dispatches `AuthRestored`, not `AuthLogin`,
  /// and is the ORDINARY launch for somebody already signed in. The notifier
  /// is the one funnel both paths pass through.
  void _applySavedLocaleOnSignIn() {
    final ValueNotifier<int> notifier = Auth.stateNotifier;
    if (identical(_localeAuthState, notifier)) return;

    _localeAuthState?.removeListener(_applySavedLocale);
    _localeAuthState = notifier..addListener(_applySavedLocale);

    // And once, now, for the same reason as the push identity declaration:
    // on an ordinary cold boot the notifier has already bumped by the time
    // this provider boots, and subscribing alone would apply nothing to
    // somebody already signed in.
    _applySavedLocale();
  }

  /// The listener itself, a named static so [_applySavedLocaleOnSignIn] can
  /// remove it by identity.
  ///
  /// Gated by `magic_starter.localization.apply_user_locale` so a host that
  /// wants to own locale switching itself can turn this off entirely.
  static void _applySavedLocale() {
    if (!MagicStarterConfig.applyUserLocale()) return;
    if (!Auth.check()) return;

    final String? locale = Auth.user()?.get<String>('locale');
    if (locale == null || locale.isEmpty) return;

    // Delegated to the manager's shared pending target rather than scheduled
    // here: a profile save calls `Auth.restore()`, which bumps this same
    // notifier and reaches this method a second time right before that
    // save's own `_applySavedLanguage` call, and `applyLocale` is what keeps
    // that pairing to one switch.
    MagicStarter.manager.applyLocale(locale);
  }

  /// The notifier [_forgetIntendedUrlOnSignOut] is currently subscribed to.
  ///
  /// Held rather than resolved again at removal time for the same reason
  /// magic's `SessionScope` holds its own: `Auth.stateNotifier` resolves
  /// through the container, so re-binding the guard hands back a DIFFERENT
  /// notifier and unsubscribing through the facade would leave this listener
  /// on the old one.
  ///
  /// Compared by identity rather than treated as a one-way latch, which is what
  /// it was first written as and what a review caught. A latch never cleared,
  /// so a second boot after a re-bind returned early and left the subscription
  /// on a notifier nobody bumps any more: no clear at all, and a test suite
  /// where the assertion holds only because an earlier test happened to attach
  /// first. It failed under `--test-randomize-ordering-seed=1` and passed in
  /// declaration order, which is the worst way for it to be wrong.
  static ValueNotifier<int>? _authState;

  /// Discards the intended url when the session that recorded it ends.
  ///
  /// [EnsureAuthenticated] records a protected route before bouncing to login,
  /// so `navigateHome()` can send the visitor back to it afterwards. Signing
  /// out flips the auth state, which re-runs go_router's redirects while the
  /// app is STILL on that route, so the sign-out records it too. Nobody asked
  /// for that: it would send the next person who signs in on this device to the
  /// previous one's page, and on the account-deletion path to a deleted
  /// account's settings.
  ///
  /// Hung off the auth notifier rather than off each `Auth.logout()` call site,
  /// which is where this first landed and covers only the logouts a user asks
  /// for. The one that matters most is the one the app performs on its own:
  /// magic's `AuthInterceptor` calls `Auth.logout()` when a token refresh fails
  /// (`auth_interceptor.dart:77`) and `AuthServiceProvider` installs it
  /// unconditionally, so a session that simply EXPIRES on a protected route
  /// took that path. The notifier is the one funnel all three pass through.
  ///
  /// Here rather than in the session-scope sync, which listens to the same
  /// notifier and was the second thing tried: that sync is OPT-IN and nothing
  /// in this package calls `attach()`, so an app that never adopted session
  /// scoping would have had no clear at all. This provider boots in every
  /// starter app.
  ///
  /// Deferred by a microtask because the whole record path (`stateNotifier` ->
  /// `GoRouteInformationProvider.notifyListeners` -> parse -> redirect) is
  /// synchronous: clearing inline would run before the redirect that writes the
  /// value. Known limit: a host route with an ASYNC `redirect` records after
  /// the microtask and is not covered. Read-and-discard because
  /// `pullIntendedUrl` is the one-time read and `MagicRouter` exposes no
  /// separate clear.
  void _forgetIntendedUrlOnSignOut() {
    final ValueNotifier<int> notifier = Auth.stateNotifier;
    if (identical(_authState, notifier)) return;

    // Moves rather than adds. Booting twice against the same notifier is the
    // no-op above; booting against a NEW one has to take the subscription with
    // it, or the listener sits on a notifier nothing bumps.
    _authState?.removeListener(_forgetIntendedUrl);
    _authState = notifier..addListener(_forgetIntendedUrl);
  }

  /// The listener itself, a named static so [_forgetIntendedUrlOnSignOut] can
  /// remove it: `removeListener` matches by identity and a fresh closure never
  /// equals the one that was added.
  static void _forgetIntendedUrl() {
    if (Auth.check()) return;

    scheduleMicrotask(() {
      // Re-checked inside the microtask: by the time it runs the state may
      // have moved again, and clearing after a login would eat the deep link
      // the intent exists to serve.
      if (Auth.check()) return;

      MagicRouter.instance.pullIntendedUrl();
    });
  }

  /// Registers Gate abilities that control profile section visibility.
  ///
  /// All abilities follow the pattern: grant access when the user is NOT a
  /// guest (i.e. `is_guest != true`). Host apps can override individual
  /// abilities by calling [Gate.define] with the same key after this
  /// provider boots.
  ///
  /// ### Defined Abilities
  ///
  /// | Ability | Controls |
  /// |---|---|
  /// | `starter.update-profile-photo` | Profile photo upload/remove section |
  /// | `starter.update-email` | Email field in profile information |
  /// | `starter.update-phone` | Phone and country code in extended profile |
  /// | `starter.update-password` | Password change section |
  /// | `starter.verify-email` | Email verification banner |
  /// | `starter.manage-two-factor` | Two-factor authentication section |
  /// | `starter.manage-newsletter` | Newsletter preferences section |
  /// | `starter.logout-sessions` | Logout/revoke buttons in browser sessions |
  /// | `starter.delete-account` | Account deletion section |
  void _registerGateAbilities() {
    bool isNotGuest(Model user, [dynamic _]) {
      return user.get<bool>('is_guest') != true;
    }

    Gate.define('starter.update-profile-photo', isNotGuest);
    Gate.define('starter.update-email', isNotGuest);
    Gate.define('starter.update-phone', isNotGuest);
    Gate.define('starter.update-password', isNotGuest);
    Gate.define('starter.verify-email', isNotGuest);
    Gate.define('starter.manage-two-factor', isNotGuest);
    Gate.define('starter.manage-newsletter', isNotGuest);
    Gate.define('starter.logout-sessions', isNotGuest);
    Gate.define('starter.delete-account', isNotGuest);
  }

  /// Boots the primary color fallback mechanism.
  ///
  /// If the host app has NOT defined a `primary` color in the Wind UI theme,
  /// this will automatically register `indigo` as the fallback primary color.
  ///
  /// Because `boot()` runs during `Magic.init()` — before `runApp()` builds
  /// the widget tree — the navigator context is not yet available. We defer
  /// the check to the first post-frame callback, when [WindTheme] is mounted
  /// and the context is guaranteed to exist.
  void _bootPrimaryColorFallback() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = MagicRouter.instance.navigatorKey.currentContext;
      if (context == null) {
        return;
      }

      final windTheme = WindTheme.of(context);
      if (!windTheme.data.isValidColor('primary')) {
        Log.info(
          '[MagicStarter] No primary color defined — using indigo as fallback.',
        );
        windTheme.updateTheme(
          colors: {'primary': windTheme.data.colors['indigo']!},
        );
      }
    });
  }
}
