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

  static const String _owner = 'MagicStarterPendingSignUpController';
  static const String _subject = 'pending sign-up';

  late final HandleWait _wait = HandleWait(
    state: this,
    requests: this,
    signIn: this,
    driver: _driver,
    vaultKey: vaultKey,
    owner: _owner,
    subject: _subject,
    path: '/auth/pending-sign-up',
    goneCode: 'pending_sign_up_invalid',
    messages: 'magic_starter.pending_sign_up',
    route: MagicStarterConfig.pendingSignUpRoute,
    waitOnKeep: (_) => 0,
    waitAfterMail: (_) => MagicStarterConfig.verificationResendSeconds(),
    isWaiting: restore,
  );
  MagicStarterSignUpLink? _link;

  /// Renders the page a sign-up waits at, via its registry key.
  Widget pendingSignUp() => MagicStarter.view.make('auth.pending_sign_up');

  /// Renders the page the mailed link opens, via its registry key.
  Widget verifySignUp() => MagicStarter.view.make('auth.verify_sign_up');

  /// The address the mail went to, or `null` with no sign-up waiting.
  String? get email => _wait.held?.email;

  /// Whether the last call of the waiting page sent a mail to [email].
  bool get isMailSent => _wait.isMailSent;

  /// What [verifyLink] found.
  MagicStarterSignUpLink? get linkOutcome => _link;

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

  /// Keeps the sign-up of a `202` answer's [data], in place of any earlier one.
  /// Answers `false`, keeping nothing, when it holds no usable handle.
  Future<bool> keep(Object? data) => _wait.keep(data);

  /// Whether a sign-up is waiting, read from the Vault after a restart. An
  /// expired one is dropped.
  Future<bool> restore() => _wait.restore();

  /// Drops the waiting sign-up, as every sign-out does.
  static Future<void> forgetStored() async {
    if (Magic.isRegistered<MagicStarterPendingSignUpController>()) {
      instance._wait.held = null;
    }
    await HandleWait.delete(vaultKey, owner: _owner, subject: _subject);
  }

  /// Swaps the handle for a session, once the mailed link was opened.
  ///
  /// A session or a two-factor answer concludes like any sign-in. A 409 stays
  /// with a sentence, a `pending_sign_up_invalid` drops the handle and leads to
  /// sign-in. With [quiet], as on a return to the foreground, only those two
  /// answers that end the wait show anything.
  Future<void> checkSession({bool quiet = false}) =>
      _wait.checkSession(quiet: quiet);

  /// Mails the sign-up again and answers whether a mail went out. When the
  /// server has nothing left to mail, the session is asked for instead, as
  /// [checkSession] does: the link may have been opened on another device.
  Future<bool> resend() => _wait.resend();

  /// Moves the sign-up to [email], which the server mails, and answers whether
  /// it did. An address that already has an account is answered alike.
  Future<bool> changeEmail(String email) {
    return _wait.submit('changeEmail', (HeldHandle held) async {
      final MagicResponse response = await putPublicSignIn(
        '/auth/pending-sign-up',
        {'handle': held.handle, 'email': email},
      );

      return _wait.mailed(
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
  }) {
    final String link = '$id $hash $expires $signature';

    return _wait.replay(
      link,
      action: 'verifyLink',
      start: () {
        _link = null;
        setLoading();
        clearErrors();
      },
      fail: (String message) => _fail(MagicStarterSignUpLink.failed, message),
      send: () async {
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
      },
    );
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
      _wait.holdLink(link, response);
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
    _wait.giveBack(body);
    if (await _wait.isAccountOpen()) {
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
    final HeldHandle held = _wait.held!;
    final MagicResponse response = await _wait.postSession(held);

    if (response.successful) {
      if (!await _wait.isStillWanted(response, held)) {
        _settle(
          await _wait.isAccountOpen()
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

    if (response.statusCode == 409 || await _wait.isGone(response, held)) {
      _settle(MagicStarterSignUpLink.proven);
      return;
    }

    _failForNow(link, response);
  }
}
