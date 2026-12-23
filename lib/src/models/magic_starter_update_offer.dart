import 'package:flutter/foundation.dart';

/// The newer build `MagicStarterAppUpdateBanner` is offering, handed to a view
/// registered under `app_update.banner`.
///
/// The banner has already decided that the offer shows; the view draws it and
/// wires both callbacks.
@immutable
class MagicStarterUpdateOffer {
  /// Creates a [MagicStarterUpdateOffer].
  const MagicStarterUpdateOffer({
    required this.version,
    required this.installed,
    required this.reloads,
    required this.update,
    required this.later,
  });

  /// The version on offer, such as `1.5.0`.
  ///
  /// `null` on the web, whose check knows only the build, and when no release
  /// in the feed carries the offered store build.
  final String? version;

  /// The version the app is running, such as `1.4.0`, or `null` when the
  /// platform reports none.
  final String? installed;

  /// Whether [update] reloads the page (web) instead of opening the store.
  final bool reloads;

  /// Takes the offer.
  final VoidCallback update;

  /// Declines the offered build: the offer goes away until a newer one ships.
  final VoidCallback later;
}
