import 'package:magic/magic.dart';

import '../models/magic_starter_suspension.dart';
import '../support/suspension_gate.dart';

/// Tells [SuspensionGate] about a 403 `account_suspended` of the session held
/// now. The error goes on to the caller as it came.
///
/// Judged by the credential the refused request presented, as magic's
/// `AuthInterceptor` judges a 401: a request sent before a sign-out, for
/// another account or by a guest since claimed carries another token, and its
/// refusal says nothing about this session.
class SuspendedInterceptor extends MagicNetworkInterceptor {
  @override
  dynamic onRequest(MagicRequest request) {
    SuspensionGate.noteRequest(request.id);

    return request;
  }

  @override
  dynamic onError(MagicError error) {
    final Object? body = error.response?.data;
    if (error.statusCode == 403 &&
        body is Map<String, dynamic> &&
        body['code'] == 'account_suspended' &&
        _isOfThisSession(error.request)) {
      SuspensionGate.recordRefusal(
        MagicStarterSuspension.fromMap(body),
        requestId: error.id,
      );
    }

    return error;
  }

  bool _isOfThisSession(MagicRequest? request) {
    if (request == null || request.withoutSession) return false;

    final String header = Config.get<String>(
      'auth.token.header',
      'Authorization',
    )!.toLowerCase();
    final Iterable<String> presented = request.headers.entries
        .where((entry) => entry.key.toLowerCase() == header)
        .map((entry) => '${entry.value ?? ''}')
        .where((value) => value.isNotEmpty);
    if (presented.isEmpty) return false;

    // A guard that keeps no token of its own can only be asked whether one
    // was presented at all.
    final Guard guard = Auth.guard();
    if (guard is! BaseGuard) return true;

    final String prefix = Config.get<String>('auth.token.prefix', 'Bearer')!;

    return presented.first == '$prefix ${guard.cachedToken}';
  }
}
