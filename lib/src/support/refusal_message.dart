import 'package:magic/magic.dart';

import 'control_name.dart';

/// The first field error of [response] that says something: a blank one shows
/// as nothing under its field.
String? firstFieldSentence(MagicResponse response) => response.errorsList
    .where((sentence) => sentence.trim().isNotEmpty)
    .firstOrNull;

/// The sentence to show for a refused [response], [fallback] when the server
/// wrote none for the person.
///
/// It is the first field error or the message of a 4xx, and the reason staff
/// gave for a feature they switched off (`magic-starter-laravel` answers that
/// with a 503 and `feature_switched_off`). The text of any other 5xx is never
/// shown. A 429 without a sentence asks to wait, since [fallback] tends to say
/// "try again".
///
/// Given to `handleApiError` as its `fallback`, it adds the switched-off reason
/// and the 429; on a 422 that call still leads with the message.
String refusalMessage(MagicResponse response, {required String fallback}) {
  if (response.clientError) {
    final String? sentence =
        firstFieldSentence(response) ?? response.userMessage;
    if (sentence != null) return sentence;
  }

  final Object? reason = response['message'];
  if (response.statusCode == 503 &&
      response['code'] == 'feature_switched_off' &&
      reason is String &&
      reason.trim().isNotEmpty) {
    return reason;
  }

  if (response.statusCode == 429) {
    return magicStarterControlName(
      'magic.too_many_requests',
      'Too many attempts. Please wait a moment and try again.',
    );
  }

  return fallback;
}
