import 'package:magic/magic.dart';

import '../configuration/magic_starter_config.dart';
import '../support/required_update_gate.dart';

/// Sends every navigation to the required-update route while
/// [RequiredUpdateGate] is closed, and that route home while it is open.
///
/// Global middleware, registered by the gate itself: a deep link, a tapped
/// notification and a push all pass the router's redirect, so none of them
/// opens a page of an unsupported build. The location asked for is held for
/// the moment the gate opens.
class RedirectToRequiredUpdate extends MagicMiddleware {
  @override
  String? redirectTargetFor(Uri uri, String location) {
    final bool atGate = MagicStarterConfig.isRequiredUpdateRoute(location);

    if (!RequiredUpdateGate.isClosed) {
      return atGate ? MagicStarterConfig.homeRoute() : null;
    }
    if (atGate) return null;

    RequiredUpdateGate.hold(uri);

    return MagicStarterConfig.requiredUpdateRoute();
  }
}
