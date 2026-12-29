import 'package:flutter/services.dart' show TextInput;
import 'package:magic/magic.dart';

import '../../../configuration/magic_starter_config.dart';
import '../../../facades/magic_starter.dart';
import 'navigates_routes.dart';

/// The one way a sign-in concludes, shared by every path that receives a token.
///
/// Password login, social sign-in, the two-factor challenge, the OTP verify
/// and guest login all end here, because the backend answers each of them the
/// same way and cancels a scheduled account deletion on every token it issues:
/// a path that concluded on its own would sign the user in without telling
/// them their deletion was called off.
mixin CompletesSignIn on NavigatesRoutes {
  /// Concludes a sign-in from the backend's response [body].
  ///
  /// A two-factor answer (`two_factor: true`, at the top level or under
  /// `data`) opens the challenge with its `two_factor_token`, which has to be
  /// a non-empty string (the backend requires it to answer). With
  /// [MagicStarterConfig.hasTwoFactorChallengeFeatures] off and no page of the
  /// app's own at the challenge route, the answer is unusable: the viewer stays
  /// where they are with the caller's error. A session
  /// (`data.token` and `data.user`) is logged in, announced with a toast when
  /// `data.deletion_cancelled` is true, and sent home. With
  /// `magic_starter.routes.deletion_cancelled` set, such a sign-in opens that
  /// page instead of home and shows no toast, leaving the intended url for a
  /// later navigation; a sign-in that does not navigate keeps the toast, since
  /// nothing else would tell the viewer. With [saveCredentials]
  /// true, which only the email and password sign-in passes, the platform is
  /// told before the login starts that the typed credentials worked, so a
  /// password manager or the OS keychain offers to save them; a login that then
  /// throws does not withdraw the offer, because the server accepted them. A
  /// provider or a one-time code leaves it false: the login form's group may
  /// still hold a half-typed password that never signed anyone in.
  ///
  /// With [navigate] false a session is logged in and the viewer stays where
  /// they are, so a host can open one in the background; the intended url is
  /// left for the next sign-in that does navigate, and nothing is offered for
  /// saving. A two-factor answer carries no session and opens its challenge
  /// either way.
  ///
  /// [stillWanted] is asked once the login has finished, for a caller whose
  /// screen can close while it runs (the guest redirect leaves a sign-in page
  /// as soon as the session exists): when it answers `false` the session
  /// stays, because the viewer already asked for it, the deletion notice still
  /// shows (it sits on the root overlay), and the navigation is skipped,
  /// because whatever closed the screen has already moved the viewer. The
  /// guest redirect only knows the home route, so a viewer it left there is
  /// taken on to a waiting intended url; anywhere else that url stays for the
  /// next sign-in that navigates.
  ///
  /// The deletion cancelled page is decided by asking [stillWanted] right
  /// before the login instead, so the redirect the login itself causes cannot
  /// cost the viewer that page. Somebody who left before then gets the toast
  /// instead of it; somebody who leaves while the login runs is still taken to
  /// the page.
  ///
  /// Returns `false` when [body] is neither, including a body whose fields
  /// have the wrong type (a list, a numeric token), leaving the caller to
  /// report it as a server answer it cannot use; the caller also owns its
  /// controller state.
  Future<bool> completeSignIn(
    Object? body, {
    bool navigate = true,
    bool saveCredentials = false,
    bool Function()? stillWanted,
  }) async {
    final _SignInAnswer? answer = _readAnswerableSignIn(body);

    switch (answer) {
      case null:
        return false;

      // 1. A confirmed second factor: the challenge, never a session.
      case _Challenge(:final String token):
        navigateTo(
          MagicStarterConfig.twoFactorChallengeRoute(),
          query: {'two_factor_token': token},
        );

        return true;

      // 2. The session, then the one thing it did the user did not ask for.
      //    Credentials the server accepted are offered for saving first: the
      //    guest redirect can take the form off the screen while the login is
      //    still writing the session, and that cancels its autofill group.
      case _Session(
        :final String token,
        :final Map<String, dynamic> user,
        :final Map<String, dynamic> data,
      ):
        if (navigate && saveCredentials) {
          TextInput.finishAutofillContext(shouldSave: true);
        }
        // Asked before the login, unlike the destination below: the guest
        // redirect that the login causes closes the sign-in screen, and the
        // app's page has to be reached all the same.
        final String? cancelledPage =
            navigate &&
                data['deletion_cancelled'] == true &&
                (stillWanted == null || stillWanted())
            ? MagicStarterConfig.deletionCancelledRoute()
            : null;
        await Auth.login({'token': token}, MagicStarter.createUser(user));
        if (cancelledPage != null) {
          navigateTo(cancelledPage);

          return true;
        }
        if (data['deletion_cancelled'] == true) {
          Magic.toast(trans('social.deletion_cancelled'));
        }
        if (stillWanted != null && !stillWanted() && !_isKeptAtHome()) {
          return true;
        }
    }

    // 3. Home, or wherever the user was headed before login.
    if (navigate) navigateHome();

    return true;
  }

  /// Whether the viewer sits on the home route with an intended url waiting.
  bool _isKeptAtHome() => MagicRouter.instance.hasIntendedUrl && isAtHome;

  /// Whether [completeSignIn] would conclude [body]: a challenge with a
  /// usable token, or a session with a non-empty token and a user.
  ///
  /// A caller that has to act before concluding (the handoff signs the open
  /// session out first) checks with this, so it never acts on an answer the
  /// completion then refuses.
  bool canCompleteSignIn(Object? body) => _readAnswerableSignIn(body) != null;

  /// [_readSignInAnswer], without a challenge no page can answer.
  _SignInAnswer? _readAnswerableSignIn(Object? body) {
    final _SignInAnswer? answer = _readSignInAnswer(body);

    return answer is _Challenge && !_hasChallengePage() ? null : answer;
  }

  /// Whether the challenge route leads anywhere: the starter's page is on, or
  /// the app registered one of its own there. Without a navigator nothing is
  /// opened either way, and the router is not to be built for the question.
  bool _hasChallengePage() {
    if (MagicStarterConfig.hasTwoFactorChallengeFeatures()) return true;
    if (MagicRouter.instance.navigatorKey.currentContext == null) return true;

    return !MagicRouter.instance.routerConfig.configuration
        .findMatch(Uri.parse(MagicStarterConfig.twoFactorChallengeRoute()))
        .isError;
  }
}

/// What a sign-in answer concludes to.
sealed class _SignInAnswer {
  const _SignInAnswer();
}

/// A two-factor answer whose challenge [token] can be answered.
final class _Challenge extends _SignInAnswer {
  final String token;

  const _Challenge(this.token);
}

/// A session: its [token], its [user] and the `data` block they came in.
final class _Session extends _SignInAnswer {
  final String token;
  final Map<String, dynamic> user;
  final Map<String, dynamic> data;

  const _Session(this.token, this.user, this.data);
}

/// Reads [body] the way [CompletesSignIn.completeSignIn] concludes it, or
/// `null` when it is neither a usable challenge nor a session.
_SignInAnswer? _readSignInAnswer(Object? body) {
  final Map<String, dynamic>? top = body is Map<String, dynamic> ? body : null;
  final Object? nested = top?['data'];
  final Map<String, dynamic>? data = nested is Map<String, dynamic>
      ? nested
      : null;

  // 1. A two-factor flag wins over any session data next to it. The challenge
  //    cannot be answered without its token, so a missing or malformed one is
  //    an unusable answer, not a challenge to open.
  if (top?['two_factor'] == true || data?['two_factor'] == true) {
    final Object? token = top?['two_factor_token'] ?? data?['two_factor_token'];

    return token is String && token.isNotEmpty ? _Challenge(token) : null;
  }

  // 2. A session needs both halves to log in.
  final Object? token = data?['token'];
  final Object? user = data?['user'];
  if (data == null ||
      token is! String ||
      token.isEmpty ||
      user is! Map<String, dynamic>) {
    return null;
  }

  return _Session(token, user, data);
}
