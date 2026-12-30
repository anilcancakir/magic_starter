import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart' show Widget;
import 'package:magic/magic.dart';

import 'concerns/completes_sign_in.dart';
import 'concerns/handle_wait.dart';
import 'concerns/navigates_routes.dart';
import 'concerns/revokes_dropped_sessions.dart';
import '../../configuration/magic_starter_config.dart';
import '../../facades/magic_starter.dart';
import '../../support/refusal_message.dart';

/// What the mailed social link turned out to be, on the page that opened it.
///
/// `null` before it was confirmed, while it is asked about, and after the
/// sign-in that waited on this device opened.
enum MagicStarterSocialLink {
  /// Confirmed; the session opens on the device that started.
  confirmed,

  /// The link is replaced, expired or wrong.
  dead,

  /// The provider account is linked elsewhere.
  taken,

  /// The account is suspended.
  suspended,

  /// The server confirmed the link, but its answer could not sign this device
  /// in: the person signs in again.
  ended,

  /// The server did not say: the link can be asked about again.
  failed,
}

/// Controller of a social sign-in that is confirmed by mail
/// (`social-link-confirmation` of `magic-starter-laravel`).
///
/// `MagicStarterAuthController.doSocialSignIn` hands it the `data` of a
/// `social_link_confirmation_required` refusal through [keep]. The handle in
/// there is a secret like a token: it lives in the Vault and in request bodies,
/// never in a URL, a route or a log, and is dropped once it is swapped for a
/// session, refused, expired, replaced or signed out.
class MagicStarterSocialLinkController extends MagicController
    with
        MagicStateMixin<bool>,
        ValidatesRequests,
        NavigatesRoutes,
        CompletesSignIn {
  static MagicStarterSocialLinkController get instance =>
      Magic.findOrPut(MagicStarterSocialLinkController.new);

  /// Creates the controller. [driver] defaults to the bare driver a dropped
  /// session is revoked on; a test injects a fake to observe the revoke.
  MagicStarterSocialLinkController({NetworkDriver Function()? driver})
    : _driver = driver ?? bareNetworkDriver;

  final NetworkDriver Function() _driver;

  /// The Vault key of the waiting sign-in.
  static const String vaultKey = 'magic_starter.social_link';

  static const String _owner = 'MagicStarterSocialLinkController';
  static const String _subject = 'waiting social sign-in';
  static const String _messages = 'magic_starter.social_link';

  late final HandleWait _wait = HandleWait(
    state: this,
    requests: this,
    signIn: this,
    driver: _driver,
    vaultKey: vaultKey,
    owner: _owner,
    subject: _subject,
    path: '/auth/social-link',
    goneCode: 'social_link_handle_invalid',
    messages: _messages,
    route: MagicStarterConfig.socialLinkRoute,
    waitOnKeep: _retryAfter,
    waitAfterMail: _retryAfter,
    isWaiting: restore,
    concludes: _concludesSuspension,
    asksSessionBeforeDrop: true,
  );

  // The link page's state is its own: a late answer of the waiting page, which
  // shares this controller, must not overwrite it.
  MagicStarterSocialLink? _link;
  String? _linkMessage;
  bool _isConfirming = false;

  /// The link the link page shows, and the one the server accepted.
  String? _shown;
  String? _confirmed;

  /// Renders the page a social sign-in waits at, via its registry key.
  Widget socialLink() => MagicStarter.view.make('auth.social_link');

  /// Renders the page the mailed link opens, via its registry key.
  Widget confirmSocialLink() =>
      MagicStarter.view.make('auth.confirm_social_link');

  /// The address the link went to, or `null` with no sign-in waiting.
  String? get email => _wait.held?.email;

  /// Whether the last call of the waiting page sent a mail to [email].
  bool get isMailSent => _wait.isMailSent;

  /// What [confirmLink] found.
  MagicStarterSocialLink? get linkOutcome => _link;

  /// The sentence of a [linkOutcome] that refused the link or settled nothing.
  String? get linkMessage => _linkMessage;

  /// Whether the link page's link is being confirmed. It stays `true` once the
  /// sign-in opened, while the page is left.
  bool get isConfirming => _isConfirming;

  /// Seconds before the waiting page asks again, held after a 429.
  ValueListenable<int> get checkCountdown => _wait.checkWait.seconds;

  /// Seconds before the waiting page sends the mail again.
  ValueListenable<int> get resendCountdown => _wait.resendWait.seconds;

  /// Seconds before the link page asks about its link again.
  ValueListenable<int> get linkCountdown => _wait.linkWait.seconds;

  @override
  void onClose() {
    _wait.dispose();
    super.onClose();
  }

  /// Keeps the sign-in of the refusal's [data], in place of any earlier one.
  /// Answers `false`, keeping nothing, when it holds no usable handle.
  Future<bool> keep(Object? data) => _wait.keep(data);

  /// Whether a sign-in is waiting, read from the Vault after a restart. An
  /// expired one is dropped.
  Future<bool> restore() => _wait.restore();

  /// Drops the waiting sign-in, as every sign-out does.
  static Future<void> forgetStored() async {
    if (Magic.isRegistered<MagicStarterSocialLinkController>()) {
      instance._wait.held = null;
    }
    await HandleWait.delete(vaultKey, owner: _owner, subject: _subject);
  }

  /// Swaps the handle for a session, once the mailed link was confirmed.
  ///
  /// A session or a two-factor answer concludes like any sign-in. A 409 stays
  /// with a sentence, a `social_link_handle_invalid` drops the handle and
  /// leads to sign-in, and a suspension drops it and shows the server's reason.
  /// With [quiet], as on a return to the foreground, only the answers that end
  /// the wait show anything.
  Future<void> checkSession({bool quiet = false}) =>
      _wait.checkSession(quiet: quiet);

  /// Mails the link again and answers whether a mail went out. When the server
  /// has nothing left to mail, the session is asked for instead, as
  /// [checkSession] does: the link may have been confirmed on another device.
  Future<bool> resend() => _wait.resend();

  /// Takes the link of these four values as the one on the page, not asked
  /// about yet. Without notifying: the page calls it before its build.
  void showLink({
    required String id,
    required String hash,
    required String expires,
    required String signature,
  }) {
    _shown = _key(id, hash, expires, signature);
    _link = null;
    _linkMessage = null;
    _isConfirming = false;
  }

  /// Shows a link that cannot be asked about at all as a dead one, without
  /// notifying.
  void rejectLink() {
    _shown = null;
    _link = MagicStarterSocialLink.dead;
    _linkMessage = trans('$_messages.dead_link');
    _isConfirming = false;
  }

  /// Confirms the mailed `/auth/confirm-social-link` link on the person's
  /// press, then signs in when its sign-in waits on this device and no other
  /// account is signed in; see [linkOutcome] for everything else.
  ///
  /// A link the server accepted is not posted again: a second press after a
  /// failed sign-in asks for the session alone. A spent link, as after an
  /// answer that was lost, is shown as dead only once the sign-in waiting here
  /// got no session either.
  Future<void> confirmLink({
    required String id,
    required String hash,
    required String expires,
    required String signature,
  }) {
    final String link = _key(id, hash, expires, signature);
    _shown = link;

    return _wait.replay(
      link,
      action: 'confirmLink',
      start: () {
        // A newer link may have taken the page while this one waited.
        if (link != _shown) return;

        _link = null;
        _linkMessage = null;
        _isConfirming = true;
        notifyListeners();
      },
      fail: (String message) =>
          _fail(link, MagicStarterSocialLink.failed, message),
      send: () async {
        if (_confirmed != link) {
          final MagicResponse response = await postPublicSignIn(
            '/auth/social-link/confirm/${Uri.encodeComponent(id)}/'
            '${Uri.encodeComponent(hash)}?'
            '${Uri(queryParameters: {'expires': expires, 'signature': signature}).query}',
            const <String, dynamic>{},
          );
          if (!response.successful) {
            if (response['code'] == 'social_link_invalid') {
              await _openSession(
                link,
                otherwise: () => _refuseLink(link, response),
              );
            } else {
              _refuseLink(link, response);
            }
            return;
          }
          _confirmed = link;
        }

        await _openSession(
          link,
          otherwise: () => _settle(link, MagicStarterSocialLink.confirmed),
        );
      },
    );
  }

  static String _key(
    String id,
    String hash,
    String expires,
    String signature,
  ) => '$id $hash $expires $signature';

  static bool _isSuspension(MagicResponse response) =>
      response.statusCode == 403 && response['code'] == 'account_suspended';

  /// A suspension ends the wait of the waiting page, with the server's reason.
  Future<bool> _concludesSuspension(
    MagicResponse response,
    HeldHandle held,
  ) async {
    if (!_isSuspension(response)) return false;

    await _wait.drop(held.handle);
    _wait.refuse(response, '$_messages.check_failed');
    return true;
  }

  /// The `retry_after` of the answer's `data`, the backend's time between two
  /// verification mails without one.
  static int _retryAfter(Object? data) =>
      data is Map<String, dynamic> && data['retry_after'] is int
      ? data['retry_after'] as int
      : MagicStarterConfig.verificationResendSeconds();

  void _refuseLink(String link, MagicResponse response) {
    if (_isSuspension(response)) {
      _fail(
        link,
        MagicStarterSocialLink.suspended,
        refusalMessage(response, fallback: trans('errors.unexpected')),
      );
    } else if (response.statusCode == 409 &&
        response['code'] == 'social_account_taken') {
      _fail(
        link,
        MagicStarterSocialLink.taken,
        trans('social.social_account_taken'),
      );
    } else if (response.statusCode == 403 ||
        response['code'] == 'social_link_invalid') {
      _fail(link, MagicStarterSocialLink.dead, trans('$_messages.dead_link'));
    } else {
      _failForNow(link, response);
    }
  }

  /// Signs in the sign-in waiting here, after [link] was posted. The server
  /// swaps the handle only for a confirmed sign-in, and [otherwise] shows what
  /// the link page says when there is none to open here.
  Future<void> _openSession(
    String link, {
    required void Function() otherwise,
  }) async {
    if (await _wait.isAccountOpen() || !await restore()) {
      otherwise();
      return;
    }

    final HeldHandle held = _wait.held!;
    final MagicResponse response = await _wait.postSession(held);

    if (response.successful) {
      if (!await _wait.isStillWanted(response, held)) {
        _settle(link, MagicStarterSocialLink.confirmed);
      } else if (await completeSignIn(response.data)) {
        _settle(link, null);
      } else {
        // The handle is spent, so there is nothing to ask again.
        _fail(link, MagicStarterSocialLink.ended, trans('$_messages.gone'));
      }
      return;
    }

    if (response.statusCode == 409 || await _wait.isGone(response, held)) {
      otherwise();
    } else if (_isSuspension(response)) {
      await _wait.drop(held.handle);
      _refuseLink(link, response);
    } else {
      _failForNow(link, response);
    }
  }

  /// Shows [link] as one to ask about again, after an answer that settles
  /// nothing.
  void _failForNow(String link, MagicResponse response) {
    if (response.statusCode == 429) {
      _wait.holdLink(link, response);
      _fail(link, MagicStarterSocialLink.failed, tooManyRequestsMessage());
      return;
    }

    _fail(
      link,
      MagicStarterSocialLink.failed,
      refusalMessage(response, fallback: trans('$_messages.link_failed')),
    );
  }

  /// An answer of a link the page no longer shows says nothing about its
  /// successor.
  void _fail(String link, MagicStarterSocialLink outcome, String message) {
    if (link != _shown) return;

    _link = outcome;
    _linkMessage = message;
    _isConfirming = false;
    notifyListeners();
  }

  void _settle(String link, MagicStarterSocialLink? outcome) {
    if (link != _shown) return;

    _link = outcome;
    _isConfirming = outcome == null;
    notifyListeners();
  }
}
