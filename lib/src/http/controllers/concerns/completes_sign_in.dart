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
  /// a non-empty string (the backend requires it to answer). A session
  /// (`data.token` and `data.user`) is logged in, announced with a toast when
  /// `data.deletion_cancelled` is true, and sent home. With [saveCredentials]
  /// true, which only the email and password sign-in passes, the platform is
  /// told before that the typed credentials worked, so a password manager or
  /// the OS keychain offers to save them. A provider or a one-time code leaves
  /// it false: the login form's group may still hold a half-typed password that
  /// never signed anyone in.
  ///
  /// With [navigate] false a session is logged in and the viewer stays where
  /// they are, so a host can open one in the background; the intended url is
  /// left for the next sign-in that does navigate, and nothing is offered for
  /// saving. A two-factor answer carries no session and opens its challenge
  /// either way.
  ///
  /// Returns `false` when [body] is neither, including a body whose fields
  /// have the wrong type (a list, a numeric token), leaving the caller to
  /// report it as a server answer it cannot use; the caller also owns its
  /// controller state.
  Future<bool> completeSignIn(
    Object? body, {
    bool navigate = true,
    bool saveCredentials = false,
  }) async {
    final Map<String, dynamic>? top = body is Map<String, dynamic>
        ? body
        : null;
    final Object? nested = top?['data'];
    final Map<String, dynamic>? data = nested is Map<String, dynamic>
        ? nested
        : null;

    // 1. A confirmed second factor: the challenge, never a session.
    if (top?['two_factor'] == true || data?['two_factor'] == true) {
      final Object? topToken = top?['two_factor_token'];
      final Object? dataToken = data?['two_factor_token'];
      final Object? twoFactorToken = topToken ?? dataToken;
      // The challenge cannot be answered without its token, so a missing or
      // malformed one is an unusable answer, not a challenge to open.
      if (twoFactorToken is! String || twoFactorToken.isEmpty) {
        return false;
      }

      navigateTo(
        MagicStarterConfig.twoFactorChallengeRoute(),
        query: {'two_factor_token': twoFactorToken},
      );

      return true;
    }

    final Object? token = data?['token'];
    final Object? userData = data?['user'];
    if (token is! String ||
        token.isEmpty ||
        userData is! Map<String, dynamic>) {
      return false;
    }

    // 2. The session, then the one thing it did the user did not ask for.
    await Auth.login({'token': token}, MagicStarter.createUser(userData));
    if (data?['deletion_cancelled'] == true) {
      Magic.toast(trans('social.deletion_cancelled'));
    }

    // 3. Credentials that just worked are worth saving. This has to run
    //    before the route swaps, because the form's autofill group is cancelled
    //    when it leaves the tree.
    if (navigate) {
      if (saveCredentials) TextInput.finishAutofillContext(shouldSave: true);

      // 4. Home, or wherever the user was headed before login.
      navigateHome();
    }

    return true;
  }
}
