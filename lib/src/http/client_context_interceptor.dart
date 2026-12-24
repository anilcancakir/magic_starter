import 'package:magic/magic.dart';

import '../support/app_build.dart';

/// Names the running app on every request, for a backend that judges a remote
/// switch by platform and build.
///
/// A value the backend would not take, or the device does not know yet, is
/// left out rather than sent: the backend reads a malformed header as a
/// missing one.
class ClientContextInterceptor extends MagicNetworkInterceptor {
  static const String _platformHeader = 'X-Client-Platform';
  static const String _buildHeader = 'X-Client-Build';

  @override
  dynamic onRequest(MagicRequest request) {
    final String? platform = MagicStarterAppBuild.clientPlatform;
    final int? build = MagicStarterAppBuild.clientBuild;

    if (platform != null) request.headers[_platformHeader] = platform;
    if (build != null) request.headers[_buildHeader] = '$build';

    return request;
  }
}
