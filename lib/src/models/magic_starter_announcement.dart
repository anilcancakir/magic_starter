import 'package:flutter/foundation.dart';

/// How strongly an announcement should be presented.
enum MagicStarterAnnouncementSeverity {
  /// News, and what a severity this version does not know reads as.
  info,

  /// Something that affects the person now, such as an outage.
  warning,
}

/// A time-boxed notice staff published, as `GET announcements` answers it for
/// the caller: `{"id", "severity", "title", "body", "dismissible", "ends_at"}`.
@immutable
class MagicStarterAnnouncement {
  /// Creates a [MagicStarterAnnouncement].
  const MagicStarterAnnouncement({
    required this.id,
    required this.severity,
    required this.title,
    required this.body,
    required this.dismissible,
    required this.endsAt,
  });

  /// Decodes one entry of the wire list. Throws when a field is missing or of
  /// another type.
  factory MagicStarterAnnouncement.fromMap(Map<String, dynamic> map) {
    return MagicStarterAnnouncement(
      id: map['id'] as String,
      severity:
          MagicStarterAnnouncementSeverity.values.asNameMap()[map['severity']
              as String] ??
          MagicStarterAnnouncementSeverity.info,
      title: map['title'] as String,
      body: map['body'] as String,
      dismissible: map['dismissible'] as bool,
      endsAt: DateTime.parse(map['ends_at'] as String),
    );
  }

  /// What a dismissal is remembered against.
  final String id;

  final MagicStarterAnnouncementSeverity severity;

  /// Plain text as staff typed it, in the language the server chose. Never
  /// render it as HTML.
  final String title;

  /// Plain text, like [title].
  final String body;

  /// Whether the person may close it.
  final bool dismissible;

  /// The first moment it is no longer live.
  final DateTime endsAt;

  /// Whether the notice is over at [now], from [endsAt] on.
  bool hasEndedAt(DateTime now) => !now.isBefore(endsAt);

  /// The wire shape [MagicStarterAnnouncement.fromMap] reads.
  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'severity': severity.name,
    'title': title,
    'body': body,
    'dismissible': dismissible,
    'ends_at': endsAt.toIso8601String(),
  };
}
