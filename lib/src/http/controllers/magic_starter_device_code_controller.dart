import 'dart:async';

import 'package:flutter/foundation.dart'
    show ValueListenable, defaultTargetPlatform, kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import 'concerns/completes_sign_in.dart';
import 'concerns/navigates_routes.dart';
import '../../configuration/magic_starter_config.dart';
import '../../facades/magic_starter.dart';

/// Where the device-code sign-in stands, which is what the screen draws.
enum MagicStarterDeviceCodeStatus {
  /// No code yet: the request for one is in flight.
  issuing,

  /// A code is on screen and the poll is waiting for someone to approve it.
  waiting,

  /// The signed-in device declined the code. The poll has stopped.
  denied,

  /// The code ran out, on the server's word or on the countdown. The poll has
  /// stopped.
  expired,

  /// No code could be issued, or the approval answered with no session. The
  /// poll has stopped.
  failed,
}

/// Signs a device that cannot type in (an Apple TV) by showing a code that a
/// signed-in device approves, the way RFC 8628 describes it.
///
/// [start] asks `POST auth/device/code` for a pair: a short `user_code` and
/// verification address that go on screen, and a secret `device_code` that
/// stays here. Then `POST auth/device/token` asks whether the code was
/// approved: first `interval` seconds after the issue, then never sooner than
/// `interval` seconds after the last answer, which is what the server measures
/// before it answers `slow_down`. The answers, as the backend sends them:
///
/// - `authorization_pending` (HTTP 400): keep waiting.
/// - `slow_down` (HTTP 400): the wait grows by five seconds, for good.
/// - `access_denied` / `expired_token` (HTTP 400): stop; the screen offers
///   [start] again, and nothing is re-issued unless the viewer asks.
/// - a session (`data.token`, `data.user`): concluded through
///   [completeSignIn], the shared path every sign-in takes. A success whose
///   body does not read as a session ends in `failed`.
///
/// A failed poll (a dropped connection, a 5xx) is not an answer, so the loop
/// keeps its rhythm and the countdown bounds it. Reaching zero on the
/// countdown expires the code without another request.
///
/// One ticker drives the countdown and the poll, so [cancel] (the screen
/// closing, or [dispose]) is the only thing that has to stop. A request that
/// answers after that is dropped.
///
/// The `device_code`, the `user_code` and the token never reach a log line.
class MagicStarterDeviceCodeController extends MagicController
    with NavigatesRoutes, CompletesSignIn {
  static MagicStarterDeviceCodeController get instance =>
      Magic.findOrPut(MagicStarterDeviceCodeController.new);

  /// The endpoint that issues a code pair on the `magic-starter-laravel` API.
  static const String issuePath = '/auth/device/code';

  /// The endpoint the pending code is polled on.
  static const String tokenPath = '/auth/device/token';

  /// What a `slow_down` adds to the wait between polls, in seconds (RFC 8628,
  /// section 3.5).
  static const int _slowDownStep = 5;

  MagicStarterDeviceCodeStatus _status = MagicStarterDeviceCodeStatus.issuing;
  String? _deviceCode;
  String? _userCode;
  String? _verificationUri;
  String? _verificationUriComplete;

  /// Ticks every second on its own, apart from [refreshUI], so a tick repaints
  /// the countdown and not the screen around it.
  final ValueNotifier<int> _remaining = ValueNotifier<int>(0);

  /// Seconds between two polls; grows on `slow_down`.
  int _interval = 5;

  /// Ticks left before the next poll leaves.
  int _untilPoll = 0;

  bool _polling = false;
  Timer? _ticker;

  /// Moves on every [start] and [cancel], so a request that answers after its
  /// screen left is dropped.
  int _epoch = 0;

  /// Render the device-code view via registry key.
  Widget deviceCode() => MagicStarter.view.make('auth.device_code');

  /// Where the sign-in stands.
  MagicStarterDeviceCodeStatus get status => _status;

  /// The code to type on the approving device, `XXXX-XXXX`; `null` until issued.
  String? get userCode => _userCode;

  /// The address that takes the approving device to the code entry, without
  /// the code.
  String? get verificationUri => _verificationUri;

  /// [verificationUri] with the code in it: what the QR code carries.
  String? get verificationUriComplete => _verificationUriComplete;

  /// Seconds until the code expires.
  int get secondsRemaining => _remaining.value;

  /// [secondsRemaining] to listen to. Its ticks do not notify this controller's
  /// listeners: a countdown on screen listens here instead.
  ValueListenable<int> get remaining => _remaining;

  /// Issues a fresh code and starts polling it, dropping any code before it.
  ///
  /// The screen calls it once on open and again on "Get a new code".
  Future<void> start() async {
    cancel();
    final int epoch = _epoch;
    _status = MagicStarterDeviceCodeStatus.issuing;
    _userCode = null;
    _verificationUri = null;
    _verificationUriComplete = null;
    _deviceCode = null;
    refreshUI();

    // 1. Ask for the pair; nothing is on screen until it arrives.
    final Map<String, dynamic>? pair = await _issue();
    if (epoch != _epoch) return;

    // 2. A pair that does not read as one is a failure, not a half screen.
    if (pair case {
      'device_code': final String deviceCode,
      'user_code': final String userCode,
      'verification_uri': final String verificationUri,
      'verification_uri_complete': final String verificationUriComplete,
      'expires_in': final int expiresIn,
      'interval': final int interval,
    }) {
      _deviceCode = deviceCode;
      _userCode = userCode;
      _verificationUri = verificationUri;
      _verificationUriComplete = verificationUriComplete;
      _interval = interval;
      _untilPoll = interval;
      _status = MagicStarterDeviceCodeStatus.waiting;

      // 3. Publishing the countdown runs its listeners right here, and one may
      //    cancel or restart the flow: no ticker for a flow already left.
      _remaining.value = expiresIn;
      if (epoch != _epoch) return;

      // The ticker starts now, so its ticks are whole seconds from the issue.
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick(epoch));
    } else {
      _status = MagicStarterDeviceCodeStatus.failed;
    }
    refreshUI();
  }

  /// Stops the countdown and the poll for good, without notifying: the screen
  /// calls it as it leaves, when nobody listens. A new [start] begins again.
  void cancel() {
    _epoch++;
    _ticker?.cancel();
    _ticker = null;
    _polling = false;
  }

  /// Leaves for the email sign-in, which the code was an alternative to.
  void useEmail() {
    cancel();
    navigateTo(MagicStarterConfig.loginRoute());
  }

  @override
  void onClose() {
    cancel();
    _remaining.dispose();
    super.onClose();
  }

  // -------------------------------------------------------------------------
  // Internals
  // -------------------------------------------------------------------------

  /// The issue answer's body, or `null` when the request failed or was refused.
  ///
  /// Logs only the status or the error type: the body holds the secret half.
  Future<Map<String, dynamic>?> _issue() async {
    final MagicResponse response;
    try {
      response = await Http.post(issuePath, data: {'device_name': _deviceName});
    } catch (error) {
      Log.warning(
        '[MagicStarterDeviceCodeController] the code request failed '
        '(${error.runtimeType}).',
      );

      return null;
    }

    final Object? body = response.data;
    if (!response.successful || body is! Map<String, dynamic>) {
      Log.info(
        '[MagicStarterDeviceCodeController] the code request was refused '
        '(${response.statusCode}).',
      );

      return null;
    }

    return body;
  }

  /// A short label of the platform, for the approving device to read: the one
  /// `support_client_context` reports.
  static String get _deviceName {
    if (kIsWeb) return 'web';
    if (MagicPlatform.isTvOS) return 'tvOS';

    return defaultTargetPlatform.name;
  }

  /// One second of the countdown. Setting [_remaining] runs its listeners
  /// synchronously, and one may cancel or restart the flow, so the epoch is
  /// read again before the tick acts on a flow that may be gone.
  void _tick(int epoch) {
    if (epoch != _epoch) return;

    if (_remaining.value <= 1) {
      _remaining.value = 0;
      if (epoch == _epoch) _end(MagicStarterDeviceCodeStatus.expired);

      return;
    }

    _remaining.value--;
    if (epoch != _epoch) return;

    _untilPoll--;
    if (_untilPoll <= 0 && !_polling) unawaited(_poll(epoch));
  }

  /// Asks once whether the code was approved and acts on the answer.
  ///
  /// Never throws: a request that fails is logged by type and the loop goes on.
  Future<void> _poll(int epoch) async {
    _polling = true;
    try {
      final MagicResponse response = await Http.post(
        tokenPath,
        data: {'device_code': _deviceCode},
      );
      if (epoch != _epoch) return;

      await _answer(response, epoch);
    } catch (error) {
      if (epoch == _epoch) {
        Log.warning(
          '[MagicStarterDeviceCodeController] a poll failed '
          '(${error.runtimeType}).',
        );
      }
    } finally {
      if (epoch == _epoch) {
        _polling = false;
        // The answer lands partway through a tick, so the tick after it is not
        // a whole second: one more keeps the gap at a full interval at least.
        _untilPoll = _interval + 1;
      }
    }
  }

  Future<void> _answer(MagicResponse response, int epoch) async {
    final Object? body = response.data;

    // 1. A session: stop first, so nothing polls while it concludes.
    if (response.successful) {
      _ticker?.cancel();
      _ticker = null;

      final bool signedIn = await _completeSession(body);
      if (!signedIn && epoch == _epoch) {
        _end(MagicStarterDeviceCodeStatus.failed);
      }

      return;
    }

    // 2. The RFC's refusals, each of which says what to do next.
    switch (body is Map<String, dynamic> ? body['error'] : null) {
      case 'slow_down':
        _interval += _slowDownStep;
      case 'access_denied':
        _end(MagicStarterDeviceCodeStatus.denied);
      case 'expired_token':
        _end(MagicStarterDeviceCodeStatus.expired);
      case 'authorization_pending':
        break;
      default:
        Log.info(
          '[MagicStarterDeviceCodeController] the poll was refused '
          '(${response.statusCode}).',
        );
    }
  }

  /// Concludes an approved poll's [body]; `false` when it does not end in a
  /// session. The ticker is already stopped, so anything the shared sign-in
  /// path throws (a `data` that is not a map, a host user factory or
  /// `Auth.login` failing) has to end the flow here as failed, with "Get a new
  /// code", or the screen would wait with nothing left to drive it.
  Future<bool> _completeSession(Object? body) async {
    if (body is! Map<String, dynamic>) return false;

    try {
      return await completeSignIn(body);
    } catch (error) {
      Log.warning(
        '[MagicStarterDeviceCodeController] the session answer did not '
        'conclude (${error.runtimeType}).',
      );

      return false;
    }
  }

  /// Stops the countdown and the poll on [status] and tells the screen.
  void _end(MagicStarterDeviceCodeStatus status) {
    _ticker?.cancel();
    _ticker = null;
    _status = status;
    refreshUI();
  }
}
