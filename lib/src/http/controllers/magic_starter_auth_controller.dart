import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show ValueListenable, internal;
import 'package:flutter/services.dart' show TextInput;
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import 'magic_starter_pending_sign_up_controller.dart';
import 'magic_starter_social_link_controller.dart';
import 'concerns/completes_sign_in.dart';
import 'concerns/handle_wait.dart';
import 'concerns/navigates_routes.dart';
import 'concerns/reads_retry_after.dart';
import 'concerns/resend_countdown.dart';
import 'concerns/revokes_dropped_sessions.dart';
import 'concerns/stops_notification_services.dart';
import '../../configuration/magic_starter_config.dart';
import '../../contracts/magic_starter_social_auth.dart';
import '../../facades/magic_starter.dart';
import '../../middleware/redirect_if_email_verified.dart';
import '../../support/announce_refusal.dart';
import '../../support/refusal_message.dart';
import '../../support/sign_up_extra.dart';
import '../../support/social_failure_message.dart';
import '../../support/unfinished_sign_out.dart';

/// Why a [MagicStarterAuthController.doLogin] attempt failed, for a host view
/// that words the failure itself.
enum MagicStarterLoginFailure {
  /// The server refused the email or password (status 401).
  credentials,

  /// The input was refused: status 422, an empty password or neither an email
  /// nor a phone, the last two before any request leaves the device.
  validation,

  /// Too many attempts (status 429).
  throttled,

  /// The server failed or refused for another reason (5xx, 403, 404 ...), or
  /// answered 2xx with a body the client cannot sign in with.
  server,

  /// A [TimeoutException] was thrown while signing in. Magic's Dio driver
  /// reports its own timeouts as [network] instead.
  timeout,

  /// No answer reached the client: the driver answered status 0 (an offline
  /// device, a refused connection or a Dio timeout), or a [SocketException]
  /// was thrown.
  network,

  /// Any other failure thrown while signing in.
  unexpected,
}

/// Auth controller for Magic Starter plugin.
///
/// Supports 3 identity modes for login and registration:
///   - Email-only (default): `auth.email=true`, `auth.phone=false`
///   - Phone-only: `auth.email=false`, `auth.phone=true`
///   - Both: `auth.email=true`, `auth.phone=true` — every non-empty identity
///     field is sent.
class MagicStarterAuthController extends MagicController
    with
        MagicStateMixin<bool>,
        ValidatesRequests,
        NavigatesRoutes,
        CompletesSignIn {
  static MagicStarterAuthController get instance =>
      Magic.findOrPut(MagicStarterAuthController.new);

  /// The keys of a registration the starter writes, which a host's extra
  /// fields may not hold.
  static const Set<String> _registerKeys = <String>{
    'name',
    'email',
    'phone',
    'password',
    'password_confirmation',
    'invitation',
    'subscribe_newsletter',
  };

  bool _isSubmitting = false;
  int _socialAttempt = 0;
  String? _pendingSocialProvider;
  MagicStarterLoginFailure? _lastLoginFailure;
  Duration? _lastLoginRetryAfter;
  String? _resetLinkEmail;
  final ResendCountdown _resetResend = ResendCountdown();
  final ResendCountdown _verificationResend = ResendCountdown();

  /// The address [changeVerificationEmail] sent a link to ([to]), kept while
  /// the server still reports the one it had then ([from]).
  ({String? from, String to})? _changedAddress;

  /// The auth state [_forgetVerification] listens to, and the account it keeps
  /// the wait and the changed address for; `null` while it keeps neither.
  ({Listenable auth, Object? userId})? _verificationOwner;

  bool _isVerificationMailSent = false;

  /// Whether the submission [_isSubmitting] stands for is the notice page's.
  bool _isVerifying = false;

  /// Moves on [dropVerification] and on close, so an answer still out is
  /// dropped instead of read as a session the server ended.
  int _verificationEpoch = 0;

  /// Moves on every [forgetResetLink] and on close, so a reset request that
  /// answers after its page left is dropped.
  int _resetLinkEpoch = 0;

  /// The provider whose sign-in flow is open, or `null` when none is.
  ///
  /// Drives the busy state of the social buttons; the controller's own state
  /// stays empty meanwhile so the form is not replaced by a spinner.
  String? get pendingSocialProvider => _pendingSocialProvider;

  /// Why the last [doLogin] attempt failed, or `null` when it did not or a
  /// [doSocialSignIn], [doRegister], [doForgotPassword], [doResetPassword] or
  /// [doTwoFactorChallenge] has started since: they share one error state, so
  /// the kind never describes their error. [doVerifyEmail] shares that state too
  /// and leaves the kind alone.
  ///
  /// Cleared when an attempt starts and set before the error state notifies,
  /// so a listener that sees the error sees its kind. A social flow that ends
  /// in an error or a session also drops the kind of a [doLogin] made while the
  /// provider was open; a cancelled one keeps it, since that error is still on
  /// screen. A call dropped by the double-submit guard changes nothing.
  MagicStarterLoginFailure? get lastLoginFailure => _lastLoginFailure;

  /// How long a throttled [doLogin] has to wait, from the `Retry-After` header
  /// of its 429, or `null` without a readable one.
  ///
  /// Set and cleared alongside [lastLoginFailure]. An HTTP date is measured
  /// against the clock when the answer arrives and is never negative; the value
  /// does not count down afterwards. A web client reads the header only when
  /// the API lists it in the CORS `exposed_headers`.
  Duration? get lastLoginRetryAfter => _lastLoginRetryAfter;

  /// Render login view via registry key.
  Widget login() => MagicStarter.view.make('auth.login');

  /// Render register view via registry key.
  Widget register() => MagicStarter.view.make('auth.register');

  /// Render forgot password view via registry key.
  Widget forgotPassword() => MagicStarter.view.make('auth.forgot_password');

  /// Render reset password view via registry key.
  Widget resetPassword() => MagicStarter.view.make('auth.reset_password');

  /// Render the mailed email verification page via registry key.
  Widget verifyEmail() => MagicStarter.view.make('auth.verify_email');

  /// Render the page an account with an unproven address waits at via registry
  /// key.
  Widget verifyEmailNotice() =>
      MagicStarter.view.make('auth.verify_email_notice');

  /// Render two-factor challenge view via registry key.
  Widget twoFactorChallenge() =>
      MagicStarter.view.make('auth.two_factor_challenge');

  /// Login user with API credentials.
  ///
  /// Builds the identity payload dynamically based on [MagicStarterConfig]:
  ///   - Email-only mode → `email` field is sent.
  ///   - Phone-only mode → `phone` field is sent.
  ///   - Both mode → every non-empty `email` and `phone` field is sent.
  ///
  /// At least one of [email] or [phone] must be provided depending on the
  /// active identity mode. Providing neither in the applicable mode is a
  /// programming error and will result in an incomplete payload.
  ///
  /// A refused attempt leaves an open session, a guest's included, signed in.
  Future<void> doLogin({
    String? email,
    String? phone,
    required String password,
    bool rememberMe = false,
  }) async {
    if (_isSubmitting) return;

    _clearLoginFailure();

    // Input validation
    if (password.isEmpty) {
      _lastLoginFailure = MagicStarterLoginFailure.validation;
      setError(trans('validation.required', {'attribute': 'password'}));
      return;
    }

    final hasEmail = email?.isNotEmpty ?? false;
    final hasPhone = phone?.isNotEmpty ?? false;

    if (!hasEmail && !hasPhone) {
      _lastLoginFailure = MagicStarterLoginFailure.validation;
      setError(trans('auth.login_failed'));
      return;
    }

    _isSubmitting = true;
    setLoading();
    clearErrors();

    try {
      // 1. Build identity payload based on configured identity mode.
      final Map<String, dynamic> payload = {
        'password': password,
        'remember_me': rememberMe,
      };

      _applyIdentityToPayload(payload, email: email, phone: phone);

      final response = await postPublicSignIn('/auth/login', payload);

      if (!response.successful) {
        final kind = _loginFailureForStatus(response.statusCode);
        _lastLoginFailure = kind;
        if (kind == MagicStarterLoginFailure.throttled) {
          _lastLoginRetryAfter = readRetryAfter(response.headers);
        }
        handleApiError(
          response,
          fallback: refusalMessage(response, fallback: _loginFallback(kind)),
        );
        return;
      }

      // 2. A challenge or a session; both conclude through one path.
      if (!await completeSignIn(response.data, saveCredentials: true)) {
        _lastLoginFailure = MagicStarterLoginFailure.server;
        setError(trans('auth.invalid_response'));
        return;
      }

      setSuccess(true);
    } on TimeoutException catch (e, stackTrace) {
      Log.error(
        '[MagicStarterAuthController.doLogin] Timeout: $e\n$stackTrace',
      );
      _lastLoginFailure = MagicStarterLoginFailure.timeout;
      setError(trans('errors.network_timeout'));
    } on SocketException catch (e, stackTrace) {
      Log.error(
        '[MagicStarterAuthController.doLogin] Network error: $e\n$stackTrace',
      );
      _lastLoginFailure = MagicStarterLoginFailure.network;
      setError(trans('errors.network_error'));
    } catch (e, stackTrace) {
      Log.error('[MagicStarterAuthController.doLogin] $e\n$stackTrace');
      // A throw while reporting an already classified answer (a malformed
      // error body) keeps that class; only an unclassified failure is
      // unexpected.
      _lastLoginFailure ??= MagicStarterLoginFailure.unexpected;
      setError(trans('errors.unexpected'));
    } finally {
      _isSubmitting = false;
    }
  }

  void _clearLoginFailure() {
    _lastLoginFailure = null;
    _lastLoginRetryAfter = null;
  }

  /// Read from the status because [handleApiError] hides it, and a 422 with
  /// no message ends as an empty state rather than an error.
  static MagicStarterLoginFailure _loginFailureForStatus(int statusCode) =>
      switch (statusCode) {
        // Magic's Dio driver answers status 0 when no response arrived: an
        // offline device, a refused connection or a Dio timeout.
        0 => MagicStarterLoginFailure.network,
        401 => MagicStarterLoginFailure.credentials,
        422 => MagicStarterLoginFailure.validation,
        429 => MagicStarterLoginFailure.throttled,
        _ => MagicStarterLoginFailure.server,
      };

  /// The sentence of a refusal that carries none; only one about the
  /// credentials may name them.
  static String _loginFallback(MagicStarterLoginFailure kind) => switch (kind) {
    MagicStarterLoginFailure.credentials ||
    MagicStarterLoginFailure.validation => trans('auth.login_failed'),
    MagicStarterLoginFailure.network => trans('errors.network_error'),
    _ => trans('errors.unexpected'),
  };

  /// Signs in with [provider] through the registered social login bridge.
  ///
  /// The bridge is called before anything is awaited, since a web provider
  /// popup only opens inside the user's tap, and a pending social flow does
  /// not block a new tap: the newer one supersedes it. A cancelled flow shows
  /// nothing; a refusal shows the `social.<code>` sentence, or the bridge's
  /// message when the catalogue has none ([socialFailureMessage]).
  ///
  /// While the provider is open the state stays empty so the form remains
  /// usable, and [pendingSocialProvider] names the provider for the buttons.
  ///
  /// [extra] is the app's own sign-up fields, without the null ones. It takes a
  /// bridge that implements [MagicStarterSocialSignInExtra]; any other one
  /// fails an assert, and signs in without the fields in a release build.
  Future<void> doSocialSignIn(
    String provider, {
    Map<String, Object?> extra = const {},
  }) async {
    final MagicStarterSocialAuth? bridge = MagicStarter.socialAuth;
    final Map<String, Object> fields = signUpExtra(extra, const <String>{});
    assert(
      fields.isEmpty || bridge is MagicStarterSocialSignInExtra,
      'extra needs a social bridge that implements '
      'MagicStarterSocialSignInExtra.',
    );
    if (_isSubmitting) return;

    // 1. Open the provider first; the form stays usable while it is open.
    final attempt = ++_socialAttempt;
    _pendingSocialProvider = provider;
    _clearLoginFailure();
    setEmpty();
    clearErrors();

    final Map<String, dynamic> body;
    if (fields.isNotEmpty && bridge is! MagicStarterSocialSignInExtra) {
      Log.warning(
        '[MagicStarterAuthController.doSocialSignIn] the social bridge cannot '
        'send the sign-up fields ${fields.keys.join(', ')}; they are dropped.',
      );
    }

    try {
      body = await switch (bridge) {
        final MagicStarterSocialSignInExtra sender when fields.isNotEmpty =>
          sender.signInWithExtra(provider, fields),
        _ => bridge!.signIn(provider),
      };
    } on MagicStarterSocialException catch (e) {
      if (attempt != _socialAttempt) return;
      _endSocialAttempt();
      if (!e.cancelled) {
        // A login made while the provider was open left its own errors.
        _clearLoginFailure();
        clearErrors();
        if (await _awaitsSocialLink(e)) return;
        setError(socialFailureMessage(e));
      }
      return;
    } catch (e, stackTrace) {
      Log.error('[MagicStarterAuthController.doSocialSignIn] $e\n$stackTrace');
      if (attempt != _socialAttempt) return;
      _endSocialAttempt();
      _clearLoginFailure();
      clearErrors();
      setError(trans('errors.unexpected'));
      return;
    }

    // 2. A newer tap owns the buttons now: drop what this flow returned.
    if (attempt != _socialAttempt) return;
    _endSocialAttempt();

    // 3. Conclude like every other sign-in, unless another submission won.
    if (_isSubmitting) return;
    _isSubmitting = true;
    _clearLoginFailure();
    clearErrors();
    setLoading();

    try {
      if (!await completeSignIn(body)) {
        setError(trans('auth.invalid_response'));
        return;
      }

      setSuccess(true);
    } catch (e, stackTrace) {
      Log.error('[MagicStarterAuthController.doSocialSignIn] $e\n$stackTrace');
      setError(trans('errors.unexpected'));
    } finally {
      _isSubmitting = false;
    }
  }

  /// Whether [refusal] asks for a mailed link, and its handle now waits on the
  /// page at [MagicStarterConfig.socialLinkRoute].
  ///
  /// It takes the refusal's `data`; a bridge that passes none leaves the
  /// sentence of the code. A submission under way wins over the page.
  Future<bool> _awaitsSocialLink(MagicStarterSocialException refusal) async {
    if (refusal.code != 'social_link_confirmation_required' ||
        !MagicStarterConfig.hasSocialLoginFeatures() ||
        HandleWait.read(refusal.data) == null) {
      return false;
    }
    if (_isSubmitting) return true;
    _isSubmitting = true;

    try {
      await MagicStarterSocialLinkController.instance.keep(refusal.data);
      leaveFor(MagicStarterConfig.socialLinkRoute());
    } finally {
      _isSubmitting = false;
    }

    return true;
  }

  /// Clears the busy provider; callers have already checked their attempt is
  /// still the newest.
  void _endSocialAttempt() {
    _pendingSocialProvider = null;
    notifyListeners();
  }

  /// Register a new user.
  ///
  /// A null [name] leaves the `name` key out of the request.
  ///
  /// Builds the identity payload dynamically based on [MagicStarterConfig]:
  ///   - Email-only mode → `email` is sent.
  ///   - Phone-only mode → `phone` is sent.
  ///   - Both mode → sends both `email` and `phone` when non-empty.
  ///
  /// [invitation] is the token of the team invitation the visitor came from.
  /// When its address is the one registered, the server verifies the address,
  /// joins the team and answers `joined_team`; the invitation screen the
  /// intended url points at is then spent, so the sign-up lands home instead.
  ///
  /// A refused registration leaves an open session, a guest's included, signed
  /// in.
  ///
  /// A `202` (`pending-sign-up` of `magic-starter-laravel`) opens no session
  /// either: `MagicStarterPendingSignUpController` keeps its handle and the
  /// page at [MagicStarterConfig.pendingSignUpRoute] opens.
  ///
  /// [extra] is the app's own sign-up fields, sent beside the starter's without
  /// the null ones. A key the starter writes itself (`name`, `email`, `phone`,
  /// `password`, `password_confirmation`, `invitation`,
  /// `subscribe_newsletter`) fails an assert, and is dropped in a release
  /// build.
  Future<void> doRegister({
    String? name,
    String? email,
    String? phone,
    String? invitation,
    bool subscribeNewsletter = false,
    required String password,
    required String passwordConfirmation,
    Map<String, Object?> extra = const {},
  }) async {
    // Outside the try, which would turn a failed assert into an error state.
    assert(
      !extra.keys.any(_registerKeys.contains),
      'extra may not hold a key the starter sends: $_registerKeys',
    );
    if (_isSubmitting) return;
    _isSubmitting = true;
    _clearLoginFailure();
    setLoading();
    clearErrors();

    try {
      // 1. Build identity payload based on configured identity mode.
      final Map<String, dynamic> payload = {
        ...signUpExtra(extra, _registerKeys),
        'name': ?name,
        'password': password,
        'password_confirmation': passwordConfirmation,
      };

      _applyIdentityToPayload(payload, email: email, phone: phone);

      // 2. Include newsletter subscription flag when feature is active.
      if (MagicStarterConfig.hasNewsletterFeatures() && subscribeNewsletter) {
        payload['subscribe_newsletter'] = true;
      }

      // 3. Carry the invitation the visitor came from, when teams are on.
      if (MagicStarterConfig.hasTeamFeatures() &&
          invitation != null &&
          invitation.isNotEmpty) {
        payload['invitation'] = invitation;
      }

      final response = await postPublicSignIn('/auth/register', payload);

      if (!response.successful) {
        handleApiError(
          response,
          fallback: refusalMessage(
            response,
            fallback: trans('auth.register_failed'),
          ),
        );
        return;
      }

      // 4. An address still to be proven: no session, and a handle to finish
      //    the sign-up with. The answer says so, not a switch of the client's.
      if (response.statusCode == 202 &&
          await MagicStarterPendingSignUpController.instance.keep(
            response['data'],
          )) {
        setSuccess(true);
        leaveFor(MagicStarterConfig.pendingSignUpRoute());
        return;
      }

      final data = response['data'] as Map<String, dynamic>?;
      final token = data?['token'] as String?;
      final userData = data?['user'] as Map<String, dynamic>?;

      if (token != null && userData != null) {
        // 5. Auto-login when the server returns credentials immediately. The
        //    account exists, so its password is offered for saving first: the
        //    guest redirect can take the form off the screen while the login
        //    is still writing the session, and that cancels its autofill group.
        TextInput.finishAutofillContext(shouldSave: true);
        await Auth.login({'token': token}, MagicStarter.createUser(userData));
        setSuccess(true);

        if (invitation != null && response['joined_team'] is Map) {
          forgetIntendedPath(
            MagicStarterConfig.invitationAcceptRoute(invitation),
          );
          Magic.toast(trans('teams.invite_accepted'));
        }

        navigateHome();
        return;
      }

      // 6. No credentials returned, e.g. the email-verification flow.
      setSuccess(true);
      leaveFor(MagicStarterConfig.loginRoute());
    } catch (e, stackTrace) {
      Log.error('[MagicStarterAuthController.doRegister] $e\n$stackTrace');
      setError(trans('errors.unexpected'));
    } finally {
      _isSubmitting = false;
    }
  }

  /// The address the last reset link went to, or `null` before one went out.
  ///
  /// Kept for the sent page, which shows it masked and resends to it; a
  /// refused resend leaves it in place. Never logged.
  String? get resetLinkEmail => _resetLinkEmail;

  /// Seconds before the sent page offers "Resend", counting down to 0.
  ///
  /// Its ticks do not notify this controller's listeners: the button listens
  /// here, so a tick repaints the label and nothing around it.
  ValueListenable<int> get resendCountdown => _resetResend.seconds;

  /// Request a password reset link.
  ///
  /// On success it keeps [email] as [resetLinkEmail] and starts
  /// [resendCountdown] from [MagicStarterConfig.passwordResetResendSeconds];
  /// the sent page resends through this same call.
  Future<void> doForgotPassword({required String email}) async {
    if (_isSubmitting) return;
    _isSubmitting = true;
    final int epoch = _resetLinkEpoch;
    _clearLoginFailure();
    setLoading();
    clearErrors();

    try {
      final response = await Http.post(
        '/auth/forgot-password',
        data: {'email': email},
      );

      // The page left, or the controller closed, while the request was out:
      // an answer now would reopen a sent page nobody asked to see again.
      if (epoch != _resetLinkEpoch) return;

      if (!response.successful) {
        handleApiError(
          response,
          fallback: refusalMessage(
            response,
            fallback: trans('auth.reset_link_failed'),
          ),
        );
        return;
      }

      _resetLinkEmail = email;
      _resetResend.start(MagicStarterConfig.passwordResetResendSeconds());
      setSuccess(true);
    } catch (e, stackTrace) {
      Log.error(
        '[MagicStarterAuthController.doForgotPassword] $e\n$stackTrace',
      );
      // Logged either way; shown only on the page that asked, since the
      // controller is shared with the sign-in screens.
      if (epoch != _resetLinkEpoch) return;
      setError(trans('errors.unexpected'));
    } finally {
      _isSubmitting = false;
    }
  }

  /// Drops [resetLinkEmail] and stops [resendCountdown], without notifying:
  /// the forgot-password page calls it as it leaves, so the next visit opens
  /// on the form. A reset request still out when it runs is dropped on its
  /// answer.
  void forgetResetLink() {
    _resetLinkEpoch++;
    _resetLinkEmail = null;
    _resetResend.start(0);
  }

  @override
  void onClose() {
    _resetLinkEpoch++;
    _resetResend.dispose();
    _verificationEpoch++;
    _releaseVerification();
    _verificationResend.dispose();
    super.onClose();
  }

  /// Asks whether a mailed reset link still works, without consuming it, so a
  /// page can say so before the person types a new password.
  ///
  /// `true` for 204 and `false` for 422. `null` when the server did not say:
  /// any other status (the 404 of a backend without the route, a 429, a 5xx)
  /// or no answer at all, so the page can still show its form. Leaves the
  /// controller's state, field errors and loading state as they are.
  ///
  /// The check counts toward the same limit as the link request and the reset
  /// (three a minute per IP and email), so call it once, when the page opens.
  Future<bool?> checkResetToken({
    required String token,
    required String email,
  }) async {
    try {
      final response = await Http.post(
        '/auth/reset-password/check',
        data: {'token': token, 'email': email},
      );

      return switch (response.statusCode) {
        204 => true,
        422 => false,
        _ => null,
      };
    } catch (e, stackTrace) {
      Log.error('[MagicStarterAuthController.checkResetToken] $e\n$stackTrace');
      return null;
    }
  }

  /// Reset password with token.
  Future<void> doResetPassword({
    required String token,
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async {
    if (_isSubmitting) return;
    _isSubmitting = true;
    _clearLoginFailure();
    setLoading();
    clearErrors();

    try {
      final response = await Http.post(
        '/auth/reset-password',
        data: {
          'token': token,
          'email': email,
          'password': password,
          'password_confirmation': passwordConfirmation,
        },
      );

      if (!response.successful) {
        handleApiError(
          response,
          fallback: refusalMessage(
            response,
            fallback: trans('auth.password_reset_failed'),
          ),
        );
        return;
      }

      setSuccess(true);
    } catch (e, stackTrace) {
      Log.error('[MagicStarterAuthController.doResetPassword] $e\n$stackTrace');
      setError(trans('errors.unexpected'));
    } finally {
      _isSubmitting = false;
    }
  }

  /// Verifies an email address from the mailed link.
  ///
  /// The backend mails `/auth/verify-email?id=&hash=&expires=&signature=`; the
  /// four values are replayed as `GET /email/verify/{id}/{hash}`, whose
  /// `signed` middleware checks them against the API host.
  ///
  /// A signed-in user is read again before this completes, so the session holds
  /// the proven address. The server may answer that read with a 401, because
  /// proving an address can end the account's sessions. This still succeeds
  /// then, with nobody signed in.
  ///
  /// Takes over from a call of the notice page still out, whose answer is
  /// dropped.
  Future<void> doVerifyEmail({
    required String id,
    required String hash,
    required String expires,
    required String signature,
  }) async {
    dropVerification();
    if (_isSubmitting) return;
    _isSubmitting = true;
    setLoading();
    clearErrors();

    try {
      final response = await Http.get(
        '/email/verify/${Uri.encodeComponent(id)}/${Uri.encodeComponent(hash)}',
        query: {'expires': expires, 'signature': signature},
      );

      // Every refusal here (a bad or expired signature, a hash for an address
      // since changed, an unknown user) means the same thing to the reader,
      // and the API's own wording ("Invalid signature.") is not theirs.
      if (!response.successful) {
        setError(trans('magic_starter.email_verification.verify_failed'));
        return;
      }

      if (await Auth.hasToken()) await _readUserAgain();

      setSuccess(true);
    } catch (e, stackTrace) {
      Log.error('[MagicStarterAuthController.doVerifyEmail] $e\n$stackTrace');
      setError(trans('errors.unexpected'));
    } finally {
      _isSubmitting = false;
    }
  }

  /// Reads the signed-in user from the server and waits for the answer, which
  /// `Auth.restore()` does not when a user is cached. Answers whether the
  /// server's own answer was applied; a 401 or a 403 has signed out by then.
  ///
  /// A guard of the app's own need not implement [RefreshesUser]. Its
  /// `restore()` is the only read it has and may answer from a cache, so it
  /// never counts as the server's answer.
  Future<bool> _readUserAgain() async {
    if (Auth.guard() is RefreshesUser) return await Auth.refreshUser() != null;

    await Auth.restore();

    return false;
  }

  /// The address the last verification link went to: the one
  /// [changeVerificationEmail] sent it to while the server still reports the
  /// old one, else the signed-in user's own.
  String? get verificationEmail =>
      _changedAddress?.to ?? Auth.user()?.get<String>('email');

  /// Keeps the wait and the changed address for the signed-in account only.
  void _keepVerification() {
    if (_verificationOwner != null) return;

    final Listenable auth = Auth.stateNotifier;
    auth.addListener(_forgetVerification);
    _verificationOwner = (auth: auth, userId: Auth.id());
  }

  void _releaseVerification() {
    _verificationOwner?.auth.removeListener(_forgetVerification);
    _verificationOwner = null;
  }

  /// Drops the changed address once the server reports another one, and the
  /// wait with it once somebody else is signed in.
  void _forgetVerification() {
    if (Auth.user()?.get<String>('email') != _changedAddress?.from) {
      _changedAddress = null;
    }
    if (Auth.id() == _verificationOwner?.userId) return;

    _changedAddress = null;
    _isVerificationMailSent = false;
    _verificationResend.start(0);
    _releaseVerification();
  }

  /// Holds the next verification mail back for [seconds].
  void _holdVerificationMail(int seconds) {
    _keepVerification();
    _verificationResend.start(seconds);
  }

  /// Seconds before the notice page offers to send the mail again, counting
  /// down to 0. Its ticks do not notify this controller's listeners.
  ValueListenable<int> get verificationResendCountdown =>
      _verificationResend.seconds;

  /// Whether the last call of the notice page sent a mail to
  /// [verificationEmail]. Kept here, since an accepted change of address can
  /// reload the app under the page.
  bool get isVerificationMailSent => _isVerificationMailSent;

  /// What an account is told when the mailed link it opened here proved its
  /// address and ended its sessions. A mailed code is offered only where the
  /// app signs in with one.
  String get verifiedAndSignedOut => trans(
    MagicStarterConfig.hasEmailOtpFeatures()
        ? 'magic_starter.email_verification.signed_out_code'
        : 'magic_starter.email_verification.signed_out',
  );

  /// Sends the verification mail again and answers whether one went out.
  ///
  /// [verificationResendCountdown] starts from
  /// [MagicStarterConfig.verificationResendSeconds] once a mail went out, and
  /// on a 429 from its `Retry-After` when it names one. No other refusal
  /// starts it, so the person can try again at once. While it runs, a call asks
  /// for patience and sends nothing. An account the server already holds as
  /// proven gets no mail; it goes on as from [checkVerification].
  Future<bool> resendVerification() async {
    if (verificationResendCountdown.value > 0) {
      setError(tooManyRequestsMessage());
      return false;
    }

    return _submitVerification(
      'resendVerification',
      fallback: trans('magic_starter.email_verification.send_error'),
      (int epoch) async {
        final Object? userId = Auth.id();
        final response = await Http.post('/email/verification-notification');
        if (epoch != _verificationEpoch) return false;
        if (await _sessionEnded(response, userId, epoch)) return false;

        if (response.statusCode == 429) {
          _holdVerificationMail(
            readRetryAfter(response.headers)?.inSeconds ??
                MagicStarterConfig.verificationResendSeconds(),
          );
        }
        if (!response.successful) {
          handleApiError(
            response,
            fallback: refusalMessage(
              response,
              fallback: trans('magic_starter.email_verification.send_error'),
            ),
          );
          return false;
        }
        if (response.statusCode == 200) {
          await _continueVerified(epoch);
          return false;
        }

        _holdVerificationMail(MagicStarterConfig.verificationResendSeconds());
        _isVerificationMailSent = true;
        setSuccess(true);
        return true;
      },
    );
  }

  /// Asks the server whether the address is proven by now, puts the user it
  /// answers on `Auth`, and answers whether nothing holds the account any
  /// more.
  ///
  /// A proven account goes on to the page it was stopped at, else home. One
  /// that is not proven yet, or could not be asked about, stays with an error
  /// that says which. When the answer ends the session it goes to the login
  /// route and asks for a new sign-in: proving an address elsewhere can end it,
  /// and so can any other revocation, so the address is called confirmed only
  /// if the link was opened. `false` with nobody signed in.
  Future<bool> checkVerification() => _submitVerification(
    'checkVerification',
    fallback: trans('magic_starter.email_verification.notice_check_failed'),
    _continueVerified,
  );

  /// Moves an account that mistyped its address to [email], which the server
  /// mails a link to, and answers whether it did.
  ///
  /// A refused address reads as one sentence: the page never shows the server's
  /// reason. A 429, a server that failed and no connection each say so instead,
  /// since the address is not at fault. Check the format before you ask.
  ///
  /// The address the link already went to is a [resendVerification]: the server
  /// mails nothing for a change that changes nothing.
  Future<bool> changeVerificationEmail(String email) async {
    if (email.toLowerCase() == verificationEmail?.toLowerCase()) {
      return resendVerification();
    }

    final String failed = trans('magic_starter.email_verification.send_error');

    return _submitVerification('changeVerificationEmail', fallback: failed, (
      int epoch,
    ) async {
      final Object? userId = Auth.id();
      final String? from = Auth.user()?.get<String>('email');
      final response = await Http.put('/user/profile', data: {'email': email});
      if (epoch != _verificationEpoch) return false;
      if (await _sessionEnded(response, userId, epoch)) return false;

      if (!response.successful) {
        setError(switch (response.statusCode) {
          0 => trans('errors.network_error'),
          429 => tooManyRequestsMessage(),
          >= 500 => refusalMessage(response, fallback: failed),
          _ => trans('magic_starter.email_verification.notice_change_failed'),
        });
        return false;
      }

      _changedAddress = (from: from, to: email);
      _holdVerificationMail(MagicStarterConfig.verificationResendSeconds());
      _isVerificationMailSent = true;
      await _readUserAgain();
      if (epoch != _verificationEpoch) return false;
      setSuccess(true);
      return true;
    });
  }

  /// Drops the answer of a notice page call still out, so the next sign-in need
  /// not wait for it.
  ///
  /// Called by every sign-out the person asked for. Not by a listener of the
  /// auth state, which cannot tell those from a 401 the call itself met.
  @internal
  static void dropVerification() {
    if (!Magic.isRegistered<MagicStarterAuthController>()) return;

    final MagicStarterAuthController controller = instance;
    if (!controller._isVerifying) return;

    controller._verificationEpoch++;
    controller._isVerifying = false;
    controller._isSubmitting = false;
    controller.setEmpty();
  }

  /// Whether [response] came back to a session that is over, or to another
  /// person's. An account that proved its address elsewhere can answer 401 too,
  /// so it is read again and sent on from there.
  Future<bool> _sessionEnded(
    MagicResponse response,
    Object? userId,
    int epoch,
  ) async {
    if (Auth.check() && Auth.id() != userId) {
      setEmpty();
      return true;
    }
    if (Auth.check() && response.statusCode != 401) return false;

    await _continueVerified(epoch);
    return true;
  }

  /// Runs one call of the notice page: one at a time, for a signed-in user,
  /// with [fallback] as the error when [send] throws. [send] is given its
  /// epoch: once [_verificationEpoch] moved, the state is somebody else's.
  Future<bool> _submitVerification(
    String action,
    Future<bool> Function(int epoch) send, {
    required String fallback,
  }) async {
    if (_isSubmitting || !Auth.check()) return false;
    _isSubmitting = true;
    _isVerifying = true;
    _isVerificationMailSent = false;
    final int epoch = _verificationEpoch;
    setLoading();
    clearErrors();

    try {
      return await send(epoch);
    } catch (e, stackTrace) {
      Log.error('[MagicStarterAuthController.$action] $e\n$stackTrace');
      if (epoch == _verificationEpoch) setError(fallback);
      return false;
    } finally {
      if (epoch == _verificationEpoch) {
        _isSubmitting = false;
        _isVerifying = false;
      }
    }
  }

  /// Reads the user again and goes where the answer sends them. See
  /// [checkVerification].
  Future<bool> _continueVerified(int epoch) async {
    final bool read = await _readUserAgain();
    if (epoch != _verificationEpoch) return false;

    // 1. The session is over; the 401 does not say whether the proof ended it.
    if (!Auth.check()) {
      setEmpty();
      leaveFor(MagicStarterConfig.loginRoute());
      // Not awaited: a long translation waits in a dialog until it is closed,
      // and the sign-in below it needs this controller.
      unawaited(
        announceRefusal(
          trans('magic_starter.email_verification.notice_signed_out'),
        ),
      );
      return false;
    }

    // 2. Still held, or not asked.
    if (MagicStarter.requiresEmailVerification()) {
      setError(
        trans(
          read
              ? 'magic_starter.email_verification.notice_not_yet'
              : 'magic_starter.email_verification.notice_check_failed',
        ),
      );
      return false;
    }

    // 3. On to the page the gate stopped, unless the person or the router's
    //    own guards left the notice page already.
    setSuccess(true);
    if (MagicRouter.instance.currentPath ==
        MagicStarterConfig.verifyEmailNoticeRoute()) {
      leaveFor(RedirectIfEmailVerified.target());
    }
    return true;
  }

  /// Completes the two-factor authentication challenge.
  ///
  /// Exactly one of [code] (OTP from authenticator) or [recoveryCode]
  /// (one of the user's recovery codes) must be non-null.
  ///
  /// @param twoFactorToken The encrypted token received from [doLogin].
  /// @param code           TOTP code from authenticator app (6 digits).
  /// @param recoveryCode   Recovery code (alphanumeric with hyphens).
  ///
  /// A refused code leaves an open session, a guest's included, signed in.
  Future<void> doTwoFactorChallenge({
    required String twoFactorToken,
    String? code,
    String? recoveryCode,
  }) async {
    assert(
      (code == null) != (recoveryCode == null),
      'Exactly one of code or recoveryCode must be provided.',
    );
    if (_isSubmitting) return;
    _isSubmitting = true;

    _clearLoginFailure();
    setLoading();
    clearErrors();

    try {
      final payload = <String, dynamic>{'two_factor_token': twoFactorToken};
      if (code != null) {
        payload['code'] = code;
      } else {
        payload['recovery_code'] = recoveryCode;
      }

      final response = await postPublicSignIn(
        '/auth/two-factor-challenge',
        payload,
      );

      if (!response.successful) {
        handleApiError(
          response,
          fallback: refusalMessage(
            response,
            fallback: trans('auth.challenge_failed'),
          ),
        );
        return;
      }

      // 1. The session concludes like any other sign-in, cancelled deletion
      //    included.
      if (!await completeSignIn(response.data)) {
        setError(trans('auth.challenge_failed'));
        return;
      }

      setSuccess(true);
    } catch (e, stackTrace) {
      Log.error(
        '[MagicStarterAuthController.doTwoFactorChallenge] $e\n$stackTrace',
      );
      setError(trans('auth.challenge_failed'));
    } finally {
      _isSubmitting = false;
    }
  }

  /// Logout user.
  ///
  /// 1. Run the before-logout hooks while the token is still valid.
  /// 2. Stop notification services when the feature is active.
  /// 3. Clear authentication tokens and navigate to login.
  ///
  /// Ends on the login page also when the device's storage refused: the person
  /// is told there, and the next start tries again. An error that left the
  /// session open signed nobody out and is rethrown.
  Future<void> logout() async {
    dropVerification();

    // 1. Hooks first: a device release or a server-side revoke needs the token
    //    that step 3 drops. Never throws; see runBeforeLogoutHooks.
    await MagicStarter.manager.runBeforeLogoutHooks();

    // 2. Stop notification services when the feature is active.
    await stopNotificationServices('MagicStarterAuthController.logout');

    // 3. Clear authentication tokens and navigate to login.
    bool finished = true;
    bool willRetry = false;
    try {
      await Auth.logout();
    } catch (error, stackTrace) {
      if (Auth.check()) rethrow;

      finished = false;
      willRetry = await UnfinishedSignOut.record(
        'MagicStarterAuthController.logout',
        error,
        stackTrace,
      );
    }

    // The intended url this sign-out just recorded is dropped by
    // `MagicStarterServiceProvider`, which listens to the one notifier all
    // three logout paths pass through, including the passive 401 one no call
    // site can see.
    navigateTo(MagicStarterConfig.loginRoute());
    if (!finished) UnfinishedSignOut.tell(willRetry: willRetry);
  }

  /// Applies the correct identity fields (email and/or phone) to [payload]
  /// based on the active [MagicStarterConfig] identity mode.
  ///
  /// Mode resolution:
  ///   1. Email-only (`emailIdentity=true`, `phoneIdentity=false`) → adds `email`.
  ///   2. Phone-only (`emailIdentity=false`, `phoneIdentity=true`) → adds `phone`.
  ///   3. Both → sends every non-empty field so the backend receives both.
  void _applyIdentityToPayload(
    Map<String, dynamic> payload, {
    String? email,
    String? phone,
  }) {
    final emailMode = MagicStarterConfig.emailIdentity();
    final phoneMode = MagicStarterConfig.phoneIdentity();

    if (emailMode && !phoneMode) {
      // Email-only mode.
      payload['email'] = email ?? '';
    } else if (!emailMode && phoneMode) {
      // Phone-only mode.
      payload['phone'] = phone ?? '';
    } else {
      // Both mode — send every non-empty identity field.
      final resolvedEmail = email ?? '';
      final resolvedPhone = phone ?? '';

      if (resolvedEmail.isNotEmpty) {
        payload['email'] = resolvedEmail;
      }
      if (resolvedPhone.isNotEmpty) {
        payload['phone'] = resolvedPhone;
      }
    }
  }
}
