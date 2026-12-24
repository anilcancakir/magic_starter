import 'package:flutter/foundation.dart';
import 'package:magic/magic.dart';

import '../support/suspension_gate.dart';

/// What [MagicStarterSuspension.checkAgain] found.
enum MagicStarterSuspensionCheck {
  /// The server lifted the suspension, and the app has left the page.
  lifted,

  /// The server answered that the account is still suspended.
  stillSuspended,

  /// The server did not answer, so nothing is known and nothing changed.
  failed,
}

/// Why the account is suspended, as the server says it, handed to the view
/// registered under `account.suspended`.
@immutable
class MagicStarterSuspension {
  /// Creates a [MagicStarterSuspension].
  const MagicStarterSuspension({
    required this.reason,
    required this.message,
    this.until,
    this.appealUrl,
  });

  /// Reads a 403 `account_suspended` body or the `suspension` of a user. Never
  /// throws: a field that is missing or of another shape reads as empty or
  /// `null`.
  factory MagicStarterSuspension.fromMap(Map<String, dynamic> map) {
    return MagicStarterSuspension(
      reason: _text(map['reason']) ?? '',
      message: _text(map['message']) ?? '',
      until: _instant(map['until']),
      appealUrl: _text(map['appeal_url']),
    );
  }

  /// The server's value for the reason, such as `spam`; empty when it sent
  /// none. For an app that writes its own sentence.
  final String reason;

  /// The server's sentence for the person, in the locale the request named;
  /// empty when it sent none.
  final String message;

  /// The end, in UTC, or `null` for a suspension without one.
  final DateTime? until;

  /// Where the person can object, or `null` when the server names no address.
  final String? appealUrl;

  /// Releases what the suspension gate holds for the life of the app, for a
  /// test of a host: the resume listener, the timer, the suspension and its
  /// notifier. A mounted view is not told.
  ///
  /// Call it at the end of the test body, after unmounting: a `tearDown`, and
  /// before Flutter 3.50 an `addTearDown`, runs after the test has failed on
  /// the pending timer.
  @visibleForTesting
  static void resetForTesting() => SuspensionGate.resetForTesting();

  /// Whether [until] has passed at [now]. The device's clock says so, not the
  /// server: the account may still be refused.
  bool hasEndedAt(DateTime now) => until != null && !until!.isAfter(now);

  /// Opens [appealUrl] and answers whether it opened.
  Future<bool> openAppeal() async {
    final String? url = appealUrl;

    return url != null && await Launch.url(url);
  }

  /// Reads the signed-in user again. On
  /// [MagicStarterSuspensionCheck.lifted] the app has already continued where
  /// it was. Never throws, and a second call during a read shares it.
  Future<MagicStarterSuspensionCheck> checkAgain() =>
      SuspensionGate.checkAgain();

  static String? _text(Object? value) =>
      value is String && value.trim().isNotEmpty ? value : null;

  /// The API writes UTC, so a time that names no zone is read as UTC.
  static DateTime? _instant(Object? value) {
    final DateTime? parsed = value is String ? DateTime.tryParse(value) : null;
    if (parsed == null || parsed.isUtc) return parsed;

    return DateTime.utc(
      parsed.year,
      parsed.month,
      parsed.day,
      parsed.hour,
      parsed.minute,
      parsed.second,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is MagicStarterSuspension &&
      other.reason == reason &&
      other.message == message &&
      other.until == until &&
      other.appealUrl == appealUrl;

  @override
  int get hashCode => Object.hash(reason, message, until, appealUrl);
}
