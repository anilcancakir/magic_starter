import 'dart:async';
import 'dart:convert';

import 'package:magic/magic.dart';

import '../../../configuration/magic_starter_config.dart';
import '../../../facades/magic_starter.dart';
import '../../../support/announce_refusal.dart';
import '../../../support/refusal_message.dart';
import 'completes_sign_in.dart';
import 'reads_retry_after.dart';
import 'resend_countdown.dart';
import 'revokes_dropped_sessions.dart';

/// A handle that waits for a mailed link, as the server answered it.
typedef HeldHandle = ({String handle, String email, DateTime expiresAt});

/// The wait of a sign-in that concludes once a mailed link was opened, shared
/// by the controllers of a pending sign-up and of a social link.
///
/// The handle is a secret like a token: it lives in the Vault and in request
/// bodies, never in a URL, a route or a log, and is dropped once it is swapped
/// for a session, refused, expired, replaced or signed out. Calls run one at a
/// time, and none while a mailed link is being replayed.
///
/// The server has to answer `POST $path/session` and `POST $path/resend` with
/// the handle, and the catalogue has to hold `$messages.not_yet`,
/// `.check_failed`, `.send_error` and `.gone`.
final class HandleWait {
  HandleWait({
    required this._state,
    required this._requests,
    required this._signIn,
    required this._driver,
    required this.vaultKey,
    required this.owner,
    required this.subject,
    required this.path,
    required this.goneCode,
    required this.messages,
    required this.route,
    required this.waitOnKeep,
    required this.waitAfterMail,
    required this.isWaiting,
    this.concludes,
    this.asksSessionBeforeDrop = false,
  });

  final MagicStateMixin<bool> _state;
  final ValidatesRequests _requests;
  final CompletesSignIn _signIn;
  final NetworkDriver Function() _driver;

  /// The Vault key of the handle.
  final String vaultKey;

  /// The controller's name, for its log lines.
  final String owner;

  /// What waits, as a log line names it.
  final String subject;

  /// The API path of the wait.
  final String path;

  /// The `code` of the 422 that says the server no longer knows the handle.
  final String goneCode;

  /// The catalogue group of the sentences above.
  final String messages;

  /// The route of the page that waits.
  final String Function() route;

  /// The seconds the mail is held back after [keep] and after a mail went out,
  /// read from the answer's `data`.
  final int Function(Object? data) waitOnKeep;
  final int Function(Object? data) waitAfterMail;

  /// The controller's `restore`, asked before every call, so an app's override
  /// of it takes part.
  final Future<bool> Function() isWaiting;

  /// Answers `true` for a refused session that ends the wait, having shown it,
  /// besides the 422 of [goneCode].
  final Future<bool> Function(MagicResponse response, HeldHandle held)?
  concludes;

  /// Whether a resend answered with [goneCode] asks for the session before the
  /// handle is dropped: a server that has nothing left to mail for a confirmed
  /// link still swaps its handle.
  final bool asksSessionBeforeDrop;

  /// The waiting handle, once [keep] or [restore] read one.
  HeldHandle? held;

  /// Whether the last call sent a mail.
  bool isMailSent = false;

  final ResendCountdown checkWait = ResendCountdown();
  final ResendCountdown resendWait = ResendCountdown();
  final ResendCountdown linkWait = ResendCountdown();

  bool _isSubmitting = false;

  /// The call of the waiting page under way, which a link waits for, and a
  /// pressed call too when it is a quiet one.
  Future<void>? _asking;
  bool _isAskingQuietly = false;

  /// The link being replayed and that replay.
  String? _replaying;
  Future<void>? _replay;
  String? _lastReplayed;

  void dispose() {
    checkWait.dispose();
    resendWait.dispose();
    linkWait.dispose();
  }

  // -------------------------------------------------------------------------
  // The stored handle
  // -------------------------------------------------------------------------

  /// Keeps the handle of [data], in place of any earlier one. Answers `false`,
  /// keeping nothing, when it holds no usable handle.
  Future<bool> keep(Object? data) async {
    final HeldHandle? next = read(data);
    if (next == null) return false;

    isMailSent = false;
    checkWait.start(0);
    resendWait.start(waitOnKeep(data));
    await _store(next);

    return true;
  }

  /// Whether a handle is waiting, read from the Vault after a restart. An
  /// expired one is dropped.
  Future<bool> restore() async {
    held ??= await _readStored();
    final HeldHandle? current = held;
    if (current == null) return false;
    if (current.expiresAt.isAfter(Carbon.now().toDateTime)) return true;

    held = null;
    await delete(vaultKey, owner: owner, subject: subject);

    return false;
  }

  /// Deletes the stored handle of [vaultKey].
  static Future<void> delete(
    String vaultKey, {
    required String owner,
    required String subject,
  }) async {
    try {
      await Vault.delete(vaultKey);
    } on MagicVaultException catch (error) {
      Log.error('[$owner] the $subject could not be deleted: $error');
    }
  }

  /// Whether [waited] is the one still waiting here.
  bool isHeld(HeldHandle waited) => held?.handle == waited.handle;

  /// Drops [handle], unless a newer one took its place.
  Future<void> drop(String handle) async {
    if (held?.handle != handle) return;

    held = null;
    await delete(vaultKey, owner: owner, subject: subject);
  }

  /// The handle in [data], or `null` when it holds no usable one.
  static HeldHandle? read(Object? data) {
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

  Future<void> _store(HeldHandle next) async {
    held = next;
    try {
      await Vault.put(
        vaultKey,
        jsonEncode({
          'handle': next.handle,
          'email': next.email,
          'expires_at': next.expiresAt.toIso8601String(),
        }),
      );
    } on MagicVaultException {
      Log.warning(
        '[$owner] the $subject could not be stored; it will not outlive a '
        'restart.',
      );
    }
  }

  Future<HeldHandle?> _readStored() async {
    try {
      final String? text = await Vault.get(vaultKey);

      return text == null || text.isEmpty ? null : read(jsonDecode(text));
    } on MagicVaultException catch (error) {
      Log.warning('[$owner] the $subject could not be read: $error');

      return null;
    } on FormatException {
      return null;
    }
  }

  // -------------------------------------------------------------------------
  // The calls of the waiting page
  // -------------------------------------------------------------------------

  /// Swaps the handle for a session, once the mailed link was opened.
  ///
  /// A session or a two-factor answer concludes like any sign-in. A 409 stays
  /// with a sentence, and the 422 of [goneCode] drops the handle and leads to
  /// sign-in, as does an answer [concludes] takes. With [quiet], as on a return
  /// to the foreground, only the answers that end the wait show anything.
  Future<void> checkSession({bool quiet = false}) async {
    if (checkWait.seconds.value > 0) return;

    await submit(
      'checkSession',
      quiet: quiet,
      (HeldHandle current) => _takeSession(current, quiet: quiet),
    );
  }

  /// The body of [checkSession], inside a call of [submit].
  Future<bool> _takeSession(HeldHandle current, {bool quiet = false}) async {
    // A quiet call this one waited for may have been told to wait.
    if (checkWait.seconds.value > 0) {
      _state.setError(tooManyRequestsMessage());
      return false;
    }

    final MagicResponse response = await postSession(current);

    if (response.successful) {
      if (!await isStillWanted(response, current)) {
        _state.setEmpty();
        return false;
      }
      if (!await _signIn.completeSignIn(response.data)) {
        _state.setError(trans('auth.invalid_response'));
        return false;
      }
      _state.setSuccess(true);
      return true;
    }

    if (await isGone(response, current)) return false;
    if (await concludes?.call(response, current) ?? false) return false;
    if (response.statusCode == 429) hold(checkWait, response, orElse: 0);
    if (quiet) return false;

    if (response.statusCode == 409) {
      _state.setError(trans('$messages.not_yet'));
    } else {
      refuse(response, '$messages.check_failed');
    }
    return false;
  }

  /// Asks for the session of [current].
  Future<MagicResponse> postSession(HeldHandle current) =>
      postPublicSignIn('$path/session', {'handle': current.handle});

  /// Mails the link again and answers whether a mail went out.
  Future<bool> resend() async {
    if (resendWait.seconds.value > 0) return false;

    return submit('resend', (HeldHandle current) async {
      final MagicResponse response = await postPublicSignIn('$path/resend', {
        'handle': current.handle,
      });

      if (asksSessionBeforeDrop && _saysGone(response)) {
        await _takeSession(current);
        return false;
      }

      return mailed(response, current, '$messages.send_error');
    });
  }

  /// Concludes a call that mails the link, answered with `202`.
  Future<bool> mailed(
    MagicResponse response,
    HeldHandle current,
    String failure,
  ) async {
    final Object? data = response['data'];
    final HeldHandle? next = read(data);
    if (response.successful && next != null) {
      if (!isHeld(current)) {
        // Signed out of or replaced meanwhile: not to be brought back.
        _state.setEmpty();
        return false;
      }
      await _store(next);
      isMailSent = true;
      resendWait.start(waitAfterMail(data));
      _state.setSuccess(true);
      return true;
    }

    if (await isGone(response, current)) return false;
    if (response.statusCode == 429) {
      hold(resendWait, response, orElse: waitAfterMail(data));
    }
    refuse(response, failure);

    return false;
  }

  /// Shows the refusal of [response], [failure] when the server wrote none.
  void refuse(MagicResponse response, String failure) {
    _requests.handleApiError(
      response,
      fallback: refusalMessage(response, fallback: trans(failure)),
    );
  }

  /// Holds [wait] for the `Retry-After` of [response], else for [orElse]
  /// seconds, the backend's time between two verification mails by default.
  void hold(ResendCountdown wait, MagicResponse response, {int? orElse}) {
    wait.start(
      readRetryAfter(response.headers)?.inSeconds ??
          orElse ??
          MagicStarterConfig.verificationResendSeconds(),
    );
  }

  /// Whether the server no longer knows the handle, which then is dropped and
  /// the person sent to sign in.
  Future<bool> isGone(MagicResponse response, HeldHandle current) async {
    if (!_saysGone(response)) return false;

    await drop(current.handle);
    if (_leaveForSignIn()) {
      unawaited(announceRefusal(trans('$messages.gone')));
    }

    return true;
  }

  bool _saysGone(MagicResponse response) =>
      response.statusCode == 422 && response['code'] == goneCode;

  /// Sends the person from the waiting page to sign in, and answers whether it
  /// did: another page that took over, the mailed link's say, speaks for
  /// itself.
  bool _leaveForSignIn() {
    if (MagicRouter.instance.currentPath != route()) return false;

    _state.setEmpty();
    _signIn.leaveFor(MagicStarterConfig.loginRoute());

    return true;
  }

  /// Runs one call of the waiting page: one at a time, for a handle that is
  /// still live, and none while a link is replayed. A [quiet] one shows no
  /// progress and no failure, and a pressed one waits for it rather than being
  /// lost.
  Future<bool> submit(
    String action,
    Future<bool> Function(HeldHandle held) send, {
    bool quiet = false,
  }) async {
    final Future<void>? asking = _asking;
    if (!quiet && asking != null && _isAskingQuietly) {
      await asking;
      // It ended the wait: signed in, or the handle is gone.
      if (held == null) return false;
    }
    if (_isSubmitting || _replay != null) return false;
    _isSubmitting = true;
    isMailSent = false;
    final Completer<void> asked = Completer<void>();
    _asking = asked.future;
    _isAskingQuietly = quiet;

    try {
      if (!await isWaiting()) {
        // A quiet call moves nobody for an expiry: the return to the app that
        // asked it may be the mailed link's, whose page is not up yet. The
        // next press leads to sign-in.
        if (!quiet) _leaveForSignIn();
        return false;
      }

      if (!quiet) {
        _state.setLoading();
        _requests.clearErrors();
      }
      return await send(held!);
    } catch (error) {
      // The type alone: an error's text may carry the request body.
      Log.error('[$owner.$action] ${error.runtimeType}');
      if (!quiet) _state.setError(trans('errors.unexpected'));
      return false;
    } finally {
      _isSubmitting = false;
      _asking = null;
      asked.complete();
    }
  }

  // -------------------------------------------------------------------------
  // The mailed link
  // -------------------------------------------------------------------------

  /// Runs [send] for the mailed link [link].
  ///
  /// A link already under way is not asked twice. Another one waits for it, and
  /// for the waiting page's call, so no two answer over each other. [start]
  /// shows the link page as busy with [link], and [fail] shows a failure that
  /// settles nothing.
  Future<void> replay(
    String link, {
    required String action,
    required void Function() start,
    required void Function(String message) fail,
    required Future<void> Function() send,
  }) async {
    if (_replaying == link) return;
    // A wait the server named holds the link it was named for.
    if (_lastReplayed != link) linkWait.start(0);
    if (linkWait.seconds.value > 0) {
      fail(tooManyRequestsMessage());
      return;
    }

    final Future<void>? earlier = _replay;
    final Completer<void> done = Completer<void>();
    _replaying = _lastReplayed = link;
    _replay = done.future;

    start();

    try {
      await earlier;
      await _asking;
      // The answer waited for may have moved the state on.
      start();
      await send();
    } catch (error) {
      // The type alone: an error's text may carry the signed link.
      Log.error('[$owner.$action] ${error.runtimeType}');
      fail(trans('errors.unexpected'));
    } finally {
      done.complete();
      if (identical(_replay, done.future)) {
        _replay = null;
        _replaying = null;
      }
    }
  }

  /// Holds the link page for the wait [response] names, unless a newer link
  /// waits behind [link].
  void holdLink(String link, MagicResponse response) {
    if (_replaying == link) hold(linkWait, response);
  }

  // -------------------------------------------------------------------------
  // Sessions
  // -------------------------------------------------------------------------

  /// Whether the session [response] swapped the handle of [current] for may
  /// still be opened. The handle is spent and dropped either way.
  ///
  /// It may not once the wait was dropped or replaced, or another account
  /// signed in, while the answer was out: then the session is given back.
  Future<bool> isStillWanted(MagicResponse response, HeldHandle current) async {
    final bool isWanted = isHeld(current) && !await isAccountOpen();
    await drop(current.handle);
    if (!isWanted) giveBack(response.data);

    return isWanted;
  }

  /// Whether somebody who is no guest is signed in.
  Future<bool> isAccountOpen() async =>
      await Auth.hasToken() && !MagicStarter.isGuest();

  /// Revokes the session [body] carries, if any.
  void giveBack(Object? body) {
    if (body is! Map<String, dynamic>) return;

    revokeDroppedSession(body, driver: _driver, owner: owner);
  }
}
