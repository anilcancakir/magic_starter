import 'package:magic/magic.dart';

import '../configuration/magic_starter_config.dart';
import '../support/required_update_gate.dart';
import '../support/suspension_gate.dart';

/// Sends every navigation but an open path to the suspended route while
/// [SuspensionGate] is closed, and that route to the held page, or home, while
/// it is open.
///
/// Global middleware, registered by the gate itself, so a deep link, a tapped
/// notification and a push are judged as well. It stands aside while
/// [RequiredUpdateGate] is closed, whose own guard decides then.
class RedirectToSuspended extends MagicMiddleware {
  @override
  String? redirectTargetFor(Uri uri, String location) {
    if (RequiredUpdateGate.isClosed) return null;

    final bool atGate = MagicStarterConfig.isSuspendedRoute(location);
    if (!SuspensionGate.isClosed) {
      return atGate
          ? SuspensionGate.heldPage ?? MagicStarterConfig.homeRoute()
          : null;
    }
    if (atGate || MagicStarterConfig.isOpenWhileSuspended(location)) {
      return null;
    }

    SuspensionGate.hold(uri);

    return MagicStarterConfig.suspendedRoute();
  }
}
