import 'package:flutter/foundation.dart';

/// A capability staff turned off for this client, as an entry of `switches` in
/// `GET settings` names it: `{"key", "message"}`.
@immutable
class MagicStarterSwitchedOff {
  /// Creates a [MagicStarterSwitchedOff].
  const MagicStarterSwitchedOff({required this.key, this.message});

  /// Decodes one entry of the wire list. Throws when a field is of another
  /// type or `key` is missing.
  factory MagicStarterSwitchedOff.fromMap(Map<String, dynamic> map) {
    return MagicStarterSwitchedOff(
      key: map['key'] as String,
      message: map['message'] as String?,
    );
  }

  /// The name the backend registered the switch under.
  final String key;

  /// The reason staff wrote for the person, or `null` when they wrote none and
  /// when a registered default answers instead of the server.
  final String? message;

  /// The wire shape [MagicStarterSwitchedOff.fromMap] reads.
  Map<String, dynamic> toMap() => <String, dynamic>{
    'key': key,
    'message': message,
  };
}
