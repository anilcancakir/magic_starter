import 'package:magic/magic.dart';

import 'control_name.dart';

/// The field errors of [response] that say something: a blank one shows as
/// nothing under its field, and hides the next text.
Map<String, List<String>> fieldSentences(MagicResponse response) => {
  for (final MapEntry(key: field, value: sentences) in response.errors.entries)
    if (sentences.map(nonBlank).nonNulls.toList() case final said
        when said.isNotEmpty)
      field: said,
};

/// The first field error of [response] that says something.
String? firstFieldSentence(MagicResponse response) =>
    response.errorsList.map(nonBlank).nonNulls.firstOrNull;

/// [sentence], or null when it says nothing.
String? nonBlank(String? sentence) =>
    sentence == null || sentence.trim().isEmpty ? null : sentence;

/// What a page says about a refused write or read that its fields do not:
/// null when one of the [drawn] fields shows an error of its own.
///
/// Only a drawn field with a sentence counts, since a blank error and one on
/// a field the page has no place for show nothing. [subject] is a field that
/// stands for the whole write (`photo`, `team`), so its error is said here.
/// Never blank: [fallback] is the page's own sentence.
String? undrawnRefusal(
  ValidatesRequests controller,
  RxStatus status, {
  Set<String> drawn = const <String>{},
  String? subject,
  required String fallback,
}) {
  if (drawn.any((field) => nonBlank(controller.getError(field)) != null)) {
    return null;
  }

  return (subject == null ? null : nonBlank(controller.getError(subject))) ??
      nonBlank(status.message) ??
      fallback;
}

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
  if (isSwitchedOffRefusal(response) &&
      reason is String &&
      reason.trim().isNotEmpty) {
    return reason;
  }

  if (response.statusCode == 429) return tooManyRequestsMessage();

  return fallback;
}

/// Whether [response] refuses a route because staff switched its feature off.
bool isSwitchedOffRefusal(MagicResponse response) =>
    response.statusCode == 503 && response['code'] == 'feature_switched_off';

/// What a person who has to wait is told, where the server says nothing.
String tooManyRequestsMessage() => magicStarterControlName(
  'magic.too_many_requests',
  'Too many attempts. Please wait a moment and try again.',
);
