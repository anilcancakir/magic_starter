import 'dart:io';

import 'package:magic/magic.dart';

/// Reads `Retry-After` as whole seconds or an HTTP date, or null without a
/// readable one. An HTTP date is measured against the clock now and is never
/// negative. Header names ignore case, and a stub or another adapter may not
/// lower them or join a list.
Duration? readRetryAfter(Map<String, dynamic> headers) {
  for (final MapEntry(:key, :value) in headers.entries) {
    if (key.toLowerCase() != 'retry-after') continue;

    final Object? raw = value is List ? value.firstOrNull : value;
    final int? seconds = int.tryParse('$raw');
    if (seconds != null) {
      return seconds < 0 ? null : Duration(seconds: seconds);
    }

    try {
      final Duration left = HttpDate.parse('$raw')
          .difference(Carbon.now().toDateTime);

      return left.isNegative ? Duration.zero : left;
    } on HttpException {
      return null;
    }
  }

  return null;
}
