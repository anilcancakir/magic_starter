import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import 'concerns/completes_sign_in.dart';
import 'concerns/navigates_routes.dart';
import 'concerns/revokes_dropped_sessions.dart';
import '../../configuration/magic_starter_config.dart';
import '../../facades/magic_starter.dart';
import '../../support/refusal_message.dart';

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

/// Controller managing the one-time code authentication flow, by phone or
/// email.
///
/// The flow has two steps:
///   1. [sendOtp]: POSTs the recipient to `/auth/otp/send`. On success,
///      advances to [OtpStep.codeInput] and remembers it for step 2.
///   2. [verifyOtp]: POSTs recipient + code to `/auth/otp/verify`. On success,
///      concludes the sign-in through [CompletesSignIn.completeSignIn].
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

  /// Returns the current OTP flow step.
  OtpStep get step => _step;

  /// Returns the phone number captured during [sendOtp], or `null` if step 1
  /// has not been completed with one.
  String? get phoneNumber => _phoneNumber;

  /// Returns the email address captured during [sendOtp], or `null` if step 1
  /// has not been completed with one.
  String? get email => _email;

  /// Render OTP verify view via registry key.
  Widget otpVerify() => MagicStarter.view.make('auth.otp_verify');

  /// Sends a code to [phone] (E.164, e.g. `+905301234567`) or [email] via
  /// `POST /auth/otp/send`. Exactly one of them is given.
  ///
  /// On success: stores the recipient and transitions to [OtpStep.codeInput].
  /// On failure: sets error state; the step and the recipient stay as they
  /// were, so a refused resend leaves the code field in place.
  /// An answer after [resetToPhoneInput] or [forgetRecipient] is dropped.
  Future<void> sendOtp({String? phone, String? email}) async {
    assert(
      (phone == null) != (email == null),
      'Exactly one of phone or email must be provided.',
    );
    if (_isSubmitting) return;
    _isSubmitting = true;
    final int epoch = _flowEpoch;
    setLoading();
    clearErrors();

    try {
      // 1. Ask for the code.
      final response = await Http.post(
        '/auth/otp/send',
        data: email != null ? {'email': email} : {'phone': phone},
      );
      if (epoch != _flowEpoch) return;

      if (!response.successful) {
        handleApiError(
          response,
          fallback: refusalMessage(
            response,
            fallback: trans('magic_starter.otp.send_error'),
          ),
        );
        return;
      }

      // 2. Remember who the code went to, for step 2, and advance. The other
      //    channel's recipient is forgotten.
      _phoneNumber = email == null ? phone : null;
      _email = email;
      _step = OtpStep.codeInput;
      setSuccess(null);
    } catch (e, stackTrace) {
      Log.error('[MagicStarterOtpController.sendOtp] $e\n$stackTrace');
      if (epoch != _flowEpoch) return;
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
  /// On failure: sets error state; step remains [OtpStep.codeInput].
  /// An answer after [resetToPhoneInput] or [forgetRecipient] is dropped, and
  /// a session it carries is revoked: whoever left the step no longer waits
  /// for it.
  Future<void> verifyOtp({
    String? phone,
    String? email,
    required String code,
    String? name,
  }) async {
    assert(
      phone == null || email == null,
      'At most one of phone or email may be provided.',
    );
    if (_isSubmitting) return;
    _isSubmitting = true;
    final int epoch = _flowEpoch;
    setLoading();
    clearErrors();

    try {
      // 1. Prefer the caller-supplied recipient; fall back to the stored one.
      final response = await Http.post(
        '/auth/otp/verify',
        data: {
          ..._recipient(phone: phone, email: email),
          'code': code,
          'name': ?name,
        },
      );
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
        handleApiError(
          response,
          fallback: refusalMessage(
            response,
            fallback: trans('magic_starter.otp.verify_error'),
          ),
        );
        return;
      }

      // 2. Conclude the sign-in through the path every token takes.
      final body = response.data as Map<String, dynamic>?;
      _isConcluding = true;
      final bool concluded = await completeSignIn(
        body,
        stillWanted: () => epoch == _flowEpoch,
      );
      if (epoch != _flowEpoch) return;
      if (!concluded) {
        setError(trans('magic_starter.otp.verify_error'));
        return;
      }

      // 3. This controller outlives the screen: the next person to sign in on
      //    this device starts at step 1, without the address used here.
      forgetRecipient();
      setSuccess(body);
    } catch (e, stackTrace) {
      Log.error('[MagicStarterOtpController.verifyOtp] $e\n$stackTrace');
      if (epoch != _flowEpoch) return;
      setError(trans('errors.unexpected'));
    } finally {
      if (epoch == _flowEpoch) {
        _isSubmitting = false;
        _isConcluding = false;
      }
    }
  }

  /// Resets the flow back to [OtpStep.phoneInput].
  ///
  /// Clears any error state so the recipient step renders cleanly. Does nothing
  /// while an accepted code is signing the person in.
  void resetToPhoneInput() {
    if (_isConcluding) return;
    _leaveFlow();
    _step = OtpStep.phoneInput;
    setSuccess(null);
  }

  /// Drops the recipient and returns to [OtpStep.phoneInput], without
  /// notifying: the screen calls it as it leaves, so the next person on this
  /// device never sees the address. A send still out is dropped on its answer.
  void forgetRecipient() {
    _leaveFlow();
    _step = OtpStep.phoneInput;
    _phoneNumber = null;
    _email = null;
  }

  @override
  void onClose() {
    _flowEpoch++;
    super.onClose();
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  /// Drops the answer of a request still out and lets the next one start.
  void _leaveFlow() {
    _flowEpoch++;
    _isSubmitting = false;
    _isConcluding = false;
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
