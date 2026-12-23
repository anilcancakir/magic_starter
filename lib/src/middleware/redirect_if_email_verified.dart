import 'package:magic/magic.dart';

import '../configuration/magic_starter_config.dart';
import '../facades/magic_starter.dart';

/// Middleware of the email notice page: sends an account that has nothing to
/// prove to the home route.
///
/// The counterpart of `EnsureEmailVerified`, reading the same answer, so the
/// two never send an account to each other. A signed-out visitor passes.
class RedirectIfEmailVerified extends MagicMiddleware {
  @override
  String? redirectTarget(String location) {
    if (!Auth.check() || MagicStarter.requiresEmailVerification()) return null;

    return MagicStarterConfig.homeRoute();
  }
}
