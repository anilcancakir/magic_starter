import 'package:magic/magic.dart';

import '../support/remote_config.dart';

/// Tells [MagicStarterRemoteConfig] about a route the backend refused because
/// its switch is off. The error goes on to the caller as it came.
class SwitchedOffInterceptor extends MagicNetworkInterceptor {
  @override
  dynamic onError(MagicError error) {
    final MagicResponse? response = error.response;
    if (response != null) MagicStarterRemoteConfig.recordRefusal(response);

    return error;
  }
}
