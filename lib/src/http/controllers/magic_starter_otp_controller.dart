import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import 'concerns/completes_sign_in.dart';
import 'concerns/navigates_routes.dart';
import 'concerns/reads_retry_after.dart';
import 'concerns/resend_countdown.dart';
import 'concerns/revokes_dropped_sessions.dart';
import '../../configuration/magic_starter_config.dart';
import '../../facades/magic_starter.dart';
import '../../support/refusal_message.dart';
import '../../support/remote_config.dart';
import '../../support/sign_up_extra.dart';

/// Represents the two steps in the one-time code authentication flow.
///
/// [phoneInput]: the user enters a phone number or an email address and
///               requests a code. The name predates the email channel.
/// [codeInput] : the user enters the 6-digit code sent to it.
enum OtpStep {
  /// Step 1: collect the recipient (phone or email) and send the code.
  phoneInput,

  /// Step 2: collect the 6-digit code and verify it.
  codeInput,
}

/// Why a [MagicStarterOtpController.sendOtp] or
/// [MagicStarterOtpController.verifyOtp] call was refused, for a host view that
/// words the failure itself.
enum MagicStarterOtpFailure {
  /// The code is wrong or has expired (status 401 of a verify; the backend
  /// gives both one answer).
  invalidCode,

  /// Too many attempts (status 429): wait
  /// [MagicStarterOtpController.lastRetryAfter] before trying again.
  throttled,

  /// A right code, but this way in is refused for the account (status 409 of a
  /// verify).
  refused,

  /// A right code, but the sign-in could not be completed on this device: the
  /// answer holds no session, or the session could not be stored. The code is
  /// spent, so only a new one can work.
  notCompleted,

  /// Any other refusal: a 404, a 5xx, no connection, an answer that is not
  /// JSON. The server may have spent the code before it, so a screen offers a
  /// new one when the same digits are refused next.
  unavailable,
}

/// Controller managing the one-time code authentication flow, by phone or
/// email.
///
/// The flow has two steps:
///   1. [sendOtp]: POSTs the recipient to `/auth/otp/send`. On success,
///      advances to [OtpStep.codeInput] and remembers it for step 2.
///   2. [verifyOtp]: POSTs recipient + code to `/auth/otp/verify`. On success,
///      concludes the sign-in through [CompletesSignIn.completeSignIn].
///
/// A refused call leaves its kind in [lastFailure], and a sent code holds a
/// resend back behind [resendCountdown].
///
/// Gated by [MagicStarterConfig.hasPhoneOtpFeatures] or
/// [MagicStarterConfig.hasEmailOtpFeatures].
class MagicStarterOtpController extends MagicController
    with MagicStateMixin, ValidatesRequests, NavigatesRoutes, CompletesSignIn {
  /// Singleton accessor via IoC container.
  static MagicStarterOtpController get instance =>
      Magic.findOrPut(MagicStarterOtpController.new);

  /// Creates the controller. [driver] defaults to the bare driver a dropped
  /// session is revoked on; a test injects a fake to observe the revoke.
  MagicStarterOtpController({NetworkDriver Function()? driver})
    : _driver = driver ?? bareNetworkDriver;

  final NetworkDriver Function() _driver;

  /// The keys of a verify the starter writes, which a host's extra fields may
  /// not hold.
  static const Set<String> _verifyKeys = <String>{
    'phone',
    'email',
    'code',
    'name',
  };

  /// Submit-guard prevents concurrent requests.
  bool _isSubmitting = false;

  /// Whether a right code's session is being stored: too late for Back, which
  /// would show step 1 to a person who is signed in a moment later.
  bool _isConcluding = false;

  /// Current step in the OTP flow.
  OtpStep _step = OtpStep.phoneInput;

  /// The phone number supplied in step 1, retained for the step 2 payload.
  String? _phoneNumber;

  /// The email address supplied in step 1, retained for the step 2 payload.
  String? _email;

  /// Moves whenever the flow is left ([_leaveFlow]), so a request that answers
  /// after that does not put its step or its error in front of somebody else.
  int _flowEpoch = 0;

  MagicStarterOtpFailure? _lastFailure;
  Duration? _lastRetryAfter;
  String? _lastRefusalCode;

  Duration? _codeLifetime;

  final ResendCountdown _resend = ResendCountdown();

  /// Who [resendCountdown] waits for, an address in lower case as the server
  /// counts it.
  ({String? phone, String? email})? _resendRecipient;

  /// Returns the current OTP flow step.
  OtpStep get step => _step;

  /// Returns the phone number captured during [sendOtp], or `null` if step 1
  /// has not been completed with one.
  String? get phoneNumber => _phoneNumber;

  /// Returns the email address captured during [sendOtp], or `null` if step 1
  /// has not been completed with one.
  String? get email => _email;

  /// Why the last [sendOtp] or [verifyOtp] was refused, or `null` when it was
  /// not, or when the server refused the input (a 422, told by the field
  /// errors).
  ///
  /// Set before the error state notifies, so a listener that sees the error
  /// sees its kind. Cleared when the next call starts and by
  /// [resetToPhoneInput] and [forgetRecipient]; a call dropped by the
  /// double-submit guard changes nothing.
  MagicStarterOtpFailure? get lastFailure => _lastFailure;

  /// How long a [MagicStarterOtpFailure.throttled] call has to wait, from the
  /// `Retry-After` header of its 429, or `null` without a readable one. A
  /// [sendOtp] held back by [resendCountdown] answers the seconds that are left.
  ///
  /// Set and cleared alongside [lastFailure], and does not count down. A web
  /// client reads the header only when the API lists it in the CORS
  /// `exposed_headers`.
  Duration? get lastRetryAfter => _lastRetryAfter;

  /// The `code` of a [MagicStarterOtpFailure.refused] answer, or `null` without
  /// one. Set and cleared alongside [lastFailure].
  String? get lastRefusalCode => _lastRefusalCode;

  /// How long the code last sent works, counted from the send, or `null` while
  /// none is out or when the backend does not say (`expires_in`, from
  /// `magic-starter-laravel` 1.8.0). Does not count down.
  Duration? get codeLifetime => _codeLifetime;

  /// Seconds before a code can be sent to the same recipient again, counting
  /// down to 0. Its ticks do not notify this controller's listeners.
  ValueListenable<int> get resendCountdown => _resend.seconds;

  /// Render OTP verify view via registry key.
  Widget otpVerify() => MagicStarter.view.make('auth.otp_verify');

  /// Sends a code to [phone] (E.164, e.g. `+905301234567`) or [email] via
  /// `POST /auth/otp/send`. Exactly one of them is given.
  ///
  /// On success: stores the recipient, transitions to [OtpStep.codeInput] and
  /// starts [resendCountdown] from [MagicStarterConfig.otpResendSeconds].
  /// On failure: sets error state and [lastFailure]; the step and the recipient
  /// stay as they were, so a refused resend leaves the code field in place. A
  /// 429 starts [resendCountdown] from its `Retry-After` when it names one; no
  /// other refusal starts it.
  ///
  /// The server limits sends per recipient, so while [resendCountdown] runs
  /// only a resend to the same one is held back: it sends nothing and asks for
  /// patience. A send to another phone number or address goes out.
  /// An answer after [resetToPhoneInput] or [forgetRecipient] is dropped.
  Future<void> sendOtp({String? phone, String? email}) async {
    assert(
      (phone == null) != (email == null),
      'Exactly one of phone or email must be provided.',
    );
    if (_isSubmitting) return;
    _clearFailure();

    // 1. A resend inside the server's limit never leaves the device.
    final ({String? phone, String? email}) recipient = (
      phone: phone,
      email: email?.toLowerCase(),
    );
    final int wait = _resend.seconds.value;
    if (wait > 0 && recipient == _resendRecipient) {
      _lastFailure = MagicStarterOtpFailure.throttled;
      _lastRetryAfter = Duration(seconds: wait);
      clearErrors();
      setError(tooManyRequestsMessage());
      return;
    }

    _isSubmitting = true;
    final int epoch = _flowEpoch;
    setLoading();
    clearErrors();

    try {
      // 2. Ask for the code.
      final response = await Http.post(
        '/auth/otp/send',
        data: email != null ? {'email': email} : {'phone': phone},
      );
      if (epoch != _flowEpoch) return;

      if (!response.successful) {
        _recordFailure(response);
        if (_lastRetryAfter case final Duration retryAfter) {
          _holdResend(recipient, retryAfter.inSeconds);
        }
        handleApiError(
          response,
          fallback: refusalMessage(
            response,
            fallback: trans('magic_starter.otp.send_error'),
          ),
        );
        return;
      }

      // 3. Remember who the code went to, for step 2, and advance. The other
      //    channel's recipient is forgotten.
      _phoneNumber = email == null ? phone : null;
      _email = email;
      final Object? expiresIn = response['expires_in'];
      _codeLifetime = expiresIn is int ? Duration(seconds: expiresIn) : null;
      _step = OtpStep.codeInput;
      _holdResend(recipient, MagicStarterConfig.otpResendSeconds());
      setSuccess(null);
    } catch (e, stackTrace) {
      Log.error('[MagicStarterOtpController.sendOtp] $e\n$stackTrace');
      if (epoch != _flowEpoch) return;
      _lastFailure ??= MagicStarterOtpFailure.unavailable;
      setError(trans('errors.unexpected'));
    } finally {
      if (epoch == _flowEpoch) _isSubmitting = false;
    }
  }

  /// Verifies [code] via `POST /auth/otp/verify`.
  ///
  /// The recipient is [phone] or [email], at most one of them; when neither is
  /// given (or it is empty) the one stored by [sendOtp] is sent. [name] is
  /// used by the backend only when the code creates an account.
  ///
  /// On success: concludes the sign-in like every other one (session, home,
  /// and the cancelled-deletion toast, or the two-factor challenge for an
  /// account that has it on).
  /// On failure: sets error state and [lastFailure]; step remains
  /// [OtpStep.codeInput]. A 429 does not start [resendCountdown], since a new
  /// code is what lifts the limit of one code (the backend's limit per address
  /// of the network only passes with time). The 401 of a wrong code leaves an
  /// open session, a guest's included, signed in.
  /// An answer after [resetToPhoneInput] or [forgetRecipient] is dropped, and
  /// a session it carries is revoked: whoever left the step no longer waits
  /// for it.
  ///
  /// [extra] is the app's own sign-up fields, without the null ones. It goes
  /// along unless the backend says a code cannot create an account
  /// ([MagicStarterRemoteConfig.otpRegistration]). A key the starter writes
  /// itself (`phone`, `email`, `code`, `name`) fails an assert, and is dropped
  /// in a release build.
  Future<void> verifyOtp({
    String? phone,
    String? email,
    required String code,
    String? name,
    Map<String, Object?> extra = const {},
  }) async {
    assert(
      !extra.keys.any(_verifyKeys.contains),
      'extra may not hold a key the starter sends: $_verifyKeys',
    );
    assert(
      phone == null || email == null,
      'At most one of phone or email may be provided.',
    );
    if (_isSubmitting) return;
    _isSubmitting = true;
    final int epoch = _flowEpoch;
    _clearFailure();
    setLoading();
    clearErrors();

    try {
      // 1. Prefer the caller-supplied recipient; fall back to the stored one.
      final response = await postPublicSignIn('/auth/otp/verify', {
        if (MagicStarterRemoteConfig.instance.otpRegistration != false)
          ...signUpExtra(extra, _verifyKeys),
        ..._recipient(phone: phone, email: email),
        'code': code,
        'name': ?name,
      });
      if (epoch != _flowEpoch) {
        final Object? late = response.data;
        if (response.successful && late is Map<String, dynamic>) {
          revokeDroppedSession(
            late,
            driver: _driver,
            owner: 'MagicStarterOtpController',
          );
        }
        return;
      }

      if (!response.successful) {
        _recordFailure(response, isVerify: true);
        handleApiError(
          response,
          fallback: refusalMessage(
            response,
            fallback: trans('magic_starter.otp.verify_error'),
          ),
        );
        return;
      }

      // 2. Conclude the sign-in through the path every token takes. The code is
      //    spent from here on, also when the answer cannot be read.
      _isConcluding = true;
      final body = response.data as Map<String, dynamic>?;
      final bool concluded = await completeSignIn(
        body,
        stillWanted: () => epoch == _flowEpoch,
      );
      if (epoch != _flowEpoch) return;
      if (!concluded) {
        // Before the error notifies: a listener may lead back to step 1.
        _isConcluding = false;
        _lastFailure = MagicStarterOtpFailure.notCompleted;
        setError(trans('magic_starter.otp.not_completed'));
        return;
      }

      // 3. This controller outlives the screen: the next person to sign in on
      //    this device starts at step 1, without the address used here.
      forgetRecipient();
      setSuccess(body);
    } catch (e, stackTrace) {
      Log.error('[MagicStarterOtpController.verifyOtp] $e\n$stackTrace');
      if (epoch != _flowEpoch) return;
      _lastFailure ??= _isConcluding
          ? MagicStarterOtpFailure.notCompleted
          : MagicStarterOtpFailure.unavailable;
      _isConcluding = false;
      setError(
        trans(
          _lastFailure == MagicStarterOtpFailure.notCompleted
              ? 'magic_starter.otp.not_completed'
              : 'errors.unexpected',
        ),
      );
    } finally {
      if (epoch == _flowEpoch) {
        _isSubmitting = false;
        _isConcluding = false;
      }
    }
  }

  /// Resets the flow back to [OtpStep.phoneInput].
  ///
  /// Clears any error state so the recipient step renders cleanly, and stops
  /// [resendCountdown]. Does nothing while an accepted code is signing the
  /// person in.
  void resetToPhoneInput() {
    if (_isConcluding) return;
    _leaveFlow();
    _step = OtpStep.phoneInput;
    setSuccess(null);
  }

  /// Drops the recipient and returns to [OtpStep.phoneInput], without
  /// notifying: the screen calls it as it leaves, so the next person on this
  /// device never sees the address. It stops [resendCountdown] too. A send
  /// still out is dropped on its answer.
  void forgetRecipient() {
    _leaveFlow();
    _step = OtpStep.phoneInput;
    _phoneNumber = null;
    _email = null;
  }

  @override
  void onClose() {
    _flowEpoch++;
    _resend.dispose();
    super.onClose();
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  /// Drops the answer of a request still out and lets the next one start, with
  /// nothing left of the last refusal or wait.
  void _leaveFlow() {
    _flowEpoch++;
    _isSubmitting = false;
    _isConcluding = false;
    _codeLifetime = null;
    _clearFailure();
    _resend.stop();
  }

  void _clearFailure() {
    _lastFailure = null;
    _lastRetryAfter = null;
    _lastRefusalCode = null;
  }

  /// Read from the status because [handleApiError] hides it. A 401 and a 409
  /// say something about the code only on a verify.
  void _recordFailure(MagicResponse response, {bool isVerify = false}) {
    _lastFailure = switch (response.statusCode) {
      401 when isVerify => MagicStarterOtpFailure.invalidCode,
      409 when isVerify => MagicStarterOtpFailure.refused,
      422 => null,
      429 => MagicStarterOtpFailure.throttled,
      _ => MagicStarterOtpFailure.unavailable,
    };

    if (_lastFailure == MagicStarterOtpFailure.throttled) {
      _lastRetryAfter = readRetryAfter(response.headers);
    }
    if (_lastFailure == MagicStarterOtpFailure.refused) {
      final Object? code = response['code'];
      _lastRefusalCode = code is String ? code : null;
    }
  }

  /// Holds a resend to [recipient] back for [seconds].
  void _holdResend(({String? phone, String? email}) recipient, int seconds) {
    _resendRecipient = recipient;
    _resend.start(seconds);
  }

  /// The one recipient field of a verify payload.
  Map<String, String> _recipient({String? phone, String? email}) {
    if (email != null && email.isNotEmpty) return {'email': email};
    if (phone != null && phone.isNotEmpty) return {'phone': phone};

    final String? storedEmail = _email;

    return storedEmail != null
        ? {'email': storedEmail}
        : {'phone': _phoneNumber ?? ''};
  }
}
