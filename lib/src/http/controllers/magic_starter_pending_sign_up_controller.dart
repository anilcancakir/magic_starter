import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart' show Widget;
import 'package:magic/magic.dart';

import 'concerns/completes_sign_in.dart';
import 'concerns/navigates_routes.dart';
import 'concerns/reads_retry_after.dart';
import 'concerns/resend_countdown.dart';
import 'concerns/revokes_dropped_sessions.dart';
import '../../configuration/magic_starter_config.dart';
import '../../facades/magic_starter.dart';
import '../../support/announce_refusal.dart';
import '../../support/refusal_message.dart';

/// What the mailed sign-up link turned out to be, on the page that opened it.
///
/// `null` while it is asked about, and after the sign-up that waited on this
/// device signed in.
enum MagicStarterSignUpLink {
  /// The address is proven, now or before, and its sign-up does not wait here:
  /// the person signs in.
  proven,

  /// The link proved its address while another account is signed in, which
  /// keeps its session.
  provenElsewhere,

  /// The link is replaced, expired or wrong.
  dead,

  /// The server did not say: the link can be asked about again.
  failed,
}

/// A sign-up that waits for its address, as the server answered it.
typedef _PendingSignUp = ({String handle, String email, DateTime expiresAt});

/// Controller of a registration that opens a session only once its address is
/// proven (`pending-sign-up` of `magic-starter-laravel`).
///
/// `MagicStarterAuthController.doRegister` hands it the server's `202` through
/// [keep]. The handle in there is a secret like a token: it lives in the Vault
/// and in request bodies, never in a URL, a route or a log, and is dropped once
/// it is swapped for a session, refused, expired, replaced or signed out.
class MagicStarterPendingSignUpController extends MagicController
    with
        MagicStateMixin<bool>,
        ValidatesRequests,
        NavigatesRoutes,
        CompletesSignIn {
  static MagicStarterPendingSignUpController get instance =>
      Magic.findOrPut(MagicStarterPendingSignUpController.new);

  /// Creates the controller. [driver] defaults to the bare driver a dropped
  /// session is revoked on; a test injects a fake to observe the revoke.
  MagicStarterPendingSignUpController({NetworkDriver Function()? driver})
    : _driver = driver ?? bareNetworkDriver;

  final NetworkDriver Function() _driver;

  /// The Vault key of the waiting sign-up.
  static const String vaultKey = 'magic_starter.pending_sign_up';

  _PendingSignUp? _held;
  bool _isSubmitting = false;

  /// The call of the waiting page under way, which a link waits for, and a
  /// pressed call too when it is a quiet one.
  Future<void>? _asking;
  bool _isAskingQuietly = false;

  /// The link being replayed, by its four values, and that replay.
  String? _replaying;
  Future<void>? _replay;
  String? _lastReplayed;
  bool _isMailSent = false;
  MagicStarterSignUpLink? _link;
  final ResendCountdown _checkWait = ResendCountdown();
  final ResendCountdown _resendWait = ResendCountdown();
  final ResendCountdown _linkWait = ResendCountdown();

  /// Renders the page a sign-up waits at, via its registry key.
  Widget pendingSignUp() => MagicStarter.view.make('auth.pending_sign_up');

  /// Renders the page the mailed link opens, via its registry key.
  Widget verifySignUp() => MagicStarter.view.make('auth.verify_sign_up');

  /// The address the mail went to, or `null` with no sign-up waiting.
  String? get email => _held?.email;

  /// Whether the last call of the waiting page sent a mail to [email].
  bool get isMailSent => _isMailSent;

  /// What [verifyLink] found.
  MagicStarterSignUpLink? get linkOutcome => _link;

  /// Seconds before the waiting page asks again, held after a 429.
  ValueListenable<int> get checkCountdown => _checkWait.seconds;

  /// Seconds before the waiting page sends the mail again.
  ValueListenable<int> get resendCountdown => _resendWait.seconds;

  /// Seconds before the link page asks about its link again.
  ValueListenable<int> get linkCountdown => _linkWait.seconds;

  @override
  void onClose() {
    _checkWait.dispose();
    _resendWait.dispose();
    _linkWait.dispose();
    super.onClose();
  }

  /// Keeps the sign-up of a `202` answer's [data], in place of any earlier one.
  /// Answers `false`, keeping nothing, when it holds no usable handle.
  Future<bool> keep(Object? data) async {
    final _PendingSignUp? signUp = _read(data);
    if (signUp == null) return false;

    _isMailSent = false;
    _checkWait.start(0);
    _resendWait.start(0);
    await _store(signUp);

    return true;
  }

  /// Whether a sign-up is waiting, read from the Vault after a restart. An
  /// expired one is dropped.
  Future<bool> restore() async {
    _held ??= await _readStored();
    final _PendingSignUp? held = _held;
    if (held == null) return false;
    if (held.expiresAt.isAfter(Carbon.now().toDateTime)) return true;

    await forgetStored();

    return false;
  }

  /// Drops the waiting sign-up, as every sign-out does.
  static Future<void> forgetStored() async {
    if (Magic.isRegistered<MagicStarterPendingSignUpController>()) {
      instance._held = null;
    }
    try {
      await Vault.delete(vaultKey);
    } on MagicVaultException catch (error) {
      Log.error(
        '[MagicStarterPendingSignUpController] the pending sign-up could not be '
        'deleted: $error',
      );
    }
  }

  /// Swaps the handle for a session, once the mailed link was opened.
  ///
  /// A session or a two-factor answer concludes like any sign-in. A 409 stays
  /// with a sentence, a `pending_sign_up_invalid` drops the handle and leads to
  /// sign-in. With [quiet], as on a return to the foreground, only those two
  /// answers that end the wait show anything.
  Future<void> checkSession({bool quiet = false}) async {
    if (_checkWait.seconds.value > 0) return;

    await _submit('checkSession', quiet: quiet, (_PendingSignUp held) async {
      // A quiet call this one waited for may have been told to wait.
      if (_checkWait.seconds.value > 0) {
        setError(tooManyRequestsMessage());
        return false;
      }

      final MagicResponse response = await postPublicSignIn(
        '/auth/pending-sign-up/session',
        {'handle': held.handle},
      );

      if (response.successful) {
        if (!await _isStillWanted(response, held)) {
          setEmpty();
          return false;
        }
        if (!await completeSignIn(response.data)) {
          setError(trans('auth.invalid_response'));
          return false;
        }
        setSuccess(true);
        return true;
      }

      if (await _isGone(response, held)) return false;
      if (response.statusCode == 429) _hold(_checkWait, response, orElse: 0);
      if (quiet) return false;

      if (response.statusCode == 409) {
        setError(trans('magic_starter.pending_sign_up.not_yet'));
      } else {
        _refuse(response, 'magic_starter.pending_sign_up.check_failed');
      }
      return false;
    });
  }

  /// Mails the sign-up again and answers whether a mail went out.
  Future<bool> resend() async {
    if (_resendWait.seconds.value > 0) return false;

    return _submit('resend', (_PendingSignUp held) async {
      final MagicResponse response = await postPublicSignIn(
        '/auth/pending-sign-up/resend',
        {'handle': held.handle},
      );

      return _mailed(
        response,
        held,
        'magic_starter.pending_sign_up.send_error',
      );
    });
  }

  /// Moves the sign-up to [email], which the server mails, and answers whether
  /// it did. An address that already has an account is answered alike.
  Future<bool> changeEmail(String email) {
    return _submit('changeEmail', (_PendingSignUp held) async {
      final MagicResponse response = await putPublicSignIn(
        '/auth/pending-sign-up',
        {'handle': held.handle, 'email': email},
      );

      return _mailed(
        response,
        held,
        'magic_starter.pending_sign_up.change_failed',
      );
    });
  }

  /// Replays the mailed `/auth/verify-sign-up` link, whose four values the API
  /// route checks, then signs in when its sign-up waits on this device and no
  /// other account is signed in; see [linkOutcome] for everything else.
  ///
  /// A link already being replayed is not asked twice. Another one waits for
  /// it, and for the waiting page's call under way, so no two answer over each
  /// other.
  Future<void> verifyLink({
    required String id,
    required String hash,
    required String expires,
    required String signature,
  }) async {
    final String link = '$id $hash $expires $signature';
    if (_replaying == link) return;
    // A wait the server named holds the link it was named for.
    if (_lastReplayed != link) _linkWait.start(0);
    if (_linkWait.seconds.value > 0) {
      _fail(MagicStarterSignUpLink.failed, tooManyRequestsMessage());
      return;
    }

    final Future<void>? earlier = _replay;
    final Completer<void> done = Completer<void>();
    _replaying = _lastReplayed = link;
    _replay = done.future;
    _link = null;
    setLoading();
    clearErrors();

    try {
      await earlier;
      await _asking;
      // The answer waited for may have moved the state on.
      _link = null;
      setLoading();
      clearErrors();
      final MagicResponse response = await getPublicSignIn(
        '/auth/pending-sign-up/verify/${Uri.encodeComponent(id)}/'
        '${Uri.encodeComponent(hash)}',
        query: {'expires': expires, 'signature': signature},
      );

      if (response.successful) {
        await _settleLink(link, response.data);
        return;
      }

      if (response.statusCode == 403 ||
          response['code'] == 'pending_sign_up_link_invalid') {
        _fail(MagicStarterSignUpLink.dead, trans(_deadLink));
        return;
      }

      _failForNow(link, response);
    } catch (error) {
      // The type alone: an error's text may carry the signed link.
      Log.error(
        '[MagicStarterPendingSignUpController.verifyLink] '
        '${error.runtimeType}',
      );
      _fail(MagicStarterSignUpLink.failed, trans('errors.unexpected'));
    } finally {
      done.complete();
      if (identical(_replay, done.future)) {
        _replay = null;
        _replaying = null;
      }
    }
  }

  static const String _deadLink = 'magic_starter.pending_sign_up.dead_link';

  /// Shows a link that cannot be replayed at all as a dead one, without
  /// notifying: the page calls it before its first build.
  void rejectLink() {
    _link = MagicStarterSignUpLink.dead;
    setState(null, status: RxStatus.error(trans(_deadLink)), notify: false);
  }

  void _fail(MagicStarterSignUpLink outcome, String message) {
    _link = outcome;
    setError(message);
  }

  /// Shows [link] as one to ask about again, after an answer that settles
  /// nothing.
  void _failForNow(String link, MagicResponse response) {
    if (response.statusCode == 429) {
      // A newer link waiting behind this one is not held by its wait.
      if (_replaying == link) _hold(_linkWait, response);
      _fail(MagicStarterSignUpLink.failed, tooManyRequestsMessage());
      return;
    }

    _fail(
      MagicStarterSignUpLink.failed,
      refusalMessage(
        response,
        fallback: trans('magic_starter.pending_sign_up.link_failed'),
      ),
    );
  }

  void _settle(MagicStarterSignUpLink? outcome) {
    _link = outcome;
    setSuccess(true);
  }

  /// What a 2xx answer of [link] leads to.
  ///
  /// The link proves an address and does not say who opens it, so a session in
  /// its answer is given back unopened. The sign-up waiting on this device gets
  /// its own with its handle, which the server swaps only for the sign-up it
  /// belongs to.
  Future<void> _settleLink(String link, Object? body) async {
    if (body is! Map<String, dynamic>) {
      _fail(MagicStarterSignUpLink.failed, trans('auth.invalid_response'));
      return;
    }

    // 1. Nobody else's session is opened, and none is replaced.
    _giveBack(body);
    if (await _isAccountOpen()) {
      _settle(
        body['data'] == null
            ? MagicStarterSignUpLink.proven
            : MagicStarterSignUpLink.provenElsewhere,
      );
      return;
    }

    // 2. No sign-up waits here, as on another device.
    if (!await restore()) {
      _settle(MagicStarterSignUpLink.proven);
      return;
    }

    // 3. One does: its handle says whether this link was its own.
    final _PendingSignUp held = _held!;
    final MagicResponse response = await postPublicSignIn(
      '/auth/pending-sign-up/session',
      {'handle': held.handle},
    );

    if (response.successful) {
      if (!await _isStillWanted(response, held)) {
        _settle(
          await _isAccountOpen()
              ? MagicStarterSignUpLink.provenElsewhere
              : MagicStarterSignUpLink.proven,
        );
      } else if (await completeSignIn(response.data)) {
        _settle(null);
      } else {
        _fail(MagicStarterSignUpLink.failed, trans('auth.invalid_response'));
      }
      return;
    }

    if (response.statusCode == 409 || await _isGone(response, held)) {
      _settle(MagicStarterSignUpLink.proven);
      return;
    }

    _failForNow(link, response);
  }

  /// Whether the session [response] swapped the handle of [held] for may still
  /// be opened. The handle is spent and dropped either way.
  ///
  /// It may not once the sign-up was dropped or replaced, or another account
  /// signed in, while the answer was out: then the session is given back.
  Future<bool> _isStillWanted(
    MagicResponse response,
    _PendingSignUp held,
  ) async {
    final bool isWanted = _isHeld(held) && !await _isAccountOpen();
    await _drop(held.handle);
    if (!isWanted) _giveBack(response.data);

    return isWanted;
  }

  /// Whether [signUp] is the one still waiting here.
  bool _isHeld(_PendingSignUp signUp) => _held?.handle == signUp.handle;

  /// Whether somebody who is no guest is signed in.
  Future<bool> _isAccountOpen() async =>
      await Auth.hasToken() && !MagicStarter.isGuest();

  /// Revokes the session [body] carries, if any.
  void _giveBack(Object? body) {
    if (body is! Map<String, dynamic>) return;

    revokeDroppedSession(
      body,
      driver: _driver,
      owner: 'MagicStarterPendingSignUpController',
    );
  }

  /// Concludes a resend or a change of address, both answered with `202`.
  Future<bool> _mailed(
    MagicResponse response,
    _PendingSignUp held,
    String failure,
  ) async {
    final _PendingSignUp? signUp = _read(response['data']);
    if (response.successful && signUp != null) {
      if (!_isHeld(held)) {
        // Signed out of or replaced meanwhile: not to be brought back.
        setEmpty();
        return false;
      }
      await _store(signUp);
      _isMailSent = true;
      _resendWait.start(MagicStarterConfig.verificationResendSeconds());
      setSuccess(true);
      return true;
    }

    if (await _isGone(response, held)) return false;
    if (response.statusCode == 429) _hold(_resendWait, response);
    _refuse(response, failure);

    return false;
  }

  void _refuse(MagicResponse response, String failure) {
    handleApiError(
      response,
      fallback: refusalMessage(response, fallback: trans(failure)),
    );
  }

  /// Holds [wait] for the `Retry-After` of [response], else for [orElse]
  /// seconds, the backend's time between two verification mails by default.
  void _hold(ResendCountdown wait, MagicResponse response, {int? orElse}) {
    wait.start(
      readRetryAfter(response.headers)?.inSeconds ??
          orElse ??
          MagicStarterConfig.verificationResendSeconds(),
    );
  }

  /// Whether the server no longer knows the handle, which then is dropped and
  /// the person sent to sign in.
  Future<bool> _isGone(MagicResponse response, _PendingSignUp held) async {
    if (response.statusCode != 422 ||
        response['code'] != 'pending_sign_up_invalid') {
      return false;
    }

    await _drop(held.handle);
    if (_leaveForSignIn()) {
      unawaited(announceRefusal(trans('magic_starter.pending_sign_up.gone')));
    }

    return true;
  }

  /// Sends the person from the waiting page to sign in, and answers whether it
  /// did: another page that took over, the mailed link's say, speaks for
  /// itself.
  bool _leaveForSignIn() {
    if (MagicRouter.instance.currentPath !=
        MagicStarterConfig.pendingSignUpRoute()) {
      return false;
    }

    setEmpty();
    leaveFor(MagicStarterConfig.loginRoute());

    return true;
  }

  /// Drops the sign-up of [handle], unless a newer one took its place.
  Future<void> _drop(String handle) async {
    if (_held?.handle == handle) await forgetStored();
  }

  /// Runs one call of the waiting page: one at a time, for a sign-up that is
  /// still live, and none while a link is replayed. A [quiet] one shows no
  /// progress and no failure, and a pressed one waits for it rather than being
  /// lost.
  Future<bool> _submit(
    String action,
    Future<bool> Function(_PendingSignUp held) send, {
    bool quiet = false,
  }) async {
    final Future<void>? asking = _asking;
    if (!quiet && asking != null && _isAskingQuietly) {
      await asking;
      // It ended the wait: signed in, or the handle is gone.
      if (_held == null) return false;
    }
    if (_isSubmitting || _replay != null) return false;
    _isSubmitting = true;
    _isMailSent = false;
    final Completer<void> asked = Completer<void>();
    _asking = asked.future;
    _isAskingQuietly = quiet;

    try {
      if (!await restore()) {
        // A quiet call moves nobody for an expiry: the return to the app that
        // asked it may be the mailed link's, whose page is not up yet. The
        // next press leads to sign-in.
        if (!quiet) _leaveForSignIn();
        return false;
      }

      if (!quiet) {
        setLoading();
        clearErrors();
      }
      return await send(_held!);
    } catch (error) {
      // The type alone: an error's text may carry the request body.
      Log.error(
        '[MagicStarterPendingSignUpController.$action] ${error.runtimeType}',
      );
      if (!quiet) setError(trans('errors.unexpected'));
      return false;
    } finally {
      _isSubmitting = false;
      _asking = null;
      asked.complete();
    }
  }

  Future<void> _store(_PendingSignUp signUp) async {
    _held = signUp;
    try {
      await Vault.put(
        vaultKey,
        jsonEncode({
          'handle': signUp.handle,
          'email': signUp.email,
          'expires_at': signUp.expiresAt.toIso8601String(),
        }),
      );
    } on MagicVaultException {
      Log.warning(
        '[MagicStarterPendingSignUpController] the pending sign-up could not be '
        'stored; it will not outlive a restart.',
      );
    }
  }

  Future<_PendingSignUp?> _readStored() async {
    try {
      final String? text = await Vault.get(vaultKey);

      return text == null || text.isEmpty ? null : _read(jsonDecode(text));
    } on MagicVaultException catch (error) {
      Log.warning(
        '[MagicStarterPendingSignUpController] the pending sign-up could not be '
        'read: $error',
      );

      return null;
    } on FormatException {
      return null;
    }
  }

  static _PendingSignUp? _read(Object? data) {
    if (data
        case {
          'handle': final String handle,
          'email': final String email,
          'expires_at': final String expires,
        }
        when handle.isNotEmpty) {
      final DateTime? expiresAt = DateTime.tryParse(expires);
      if (expiresAt == null) return null;

      return (handle: handle, email: email, expiresAt: expiresAt);
    }

    return null;
  }
}
