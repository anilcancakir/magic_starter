import 'package:flutter/foundation.dart';
import 'package:magic/magic.dart';

import '../support/required_update_gate.dart';

/// Why the app is stopped at the required-update view, handed to the view
/// registered under `app_update.required`.
@immutable
class MagicStarterRequiredUpdate {
  /// Creates a [MagicStarterRequiredUpdate].
  const MagicStarterRequiredUpdate({
    required this.installedBuild,
    required this.minimumBuild,
    this.installedVersion,
    this.minimumVersion,
    this.storeUrl,
  });

  /// The build number that is installed, always below [minimumBuild].
  final int installedBuild;

  /// The lowest build number the backend still supports.
  final int minimumBuild;

  /// The version that is installed, such as `1.4.0`, or `null` when the
  /// platform reports none.
  final String? installedVersion;

  /// The version [minimumBuild] shipped as, or `null` when no release in the
  /// feed carries that build.
  final String? minimumVersion;

  /// The app's store page, or `null` on iOS without
  /// `magic_starter.store_review.app_store_id`.
  final String? storeUrl;

  /// Releases what the required-update check holds for the life of the app, for
  /// a test of a host: the resume listener, the feed read's cooldown, the last
  /// verdict and the notifiers, which the next boot creates again. A mounted
  /// view is not told.
  ///
  /// Call it at the end of the test body, after unmounting: a `tearDown`, and
  /// before Flutter 3.50 an `addTearDown`, runs after the test has failed on
  /// the pending cooldown.
  @visibleForTesting
  static void resetForTesting() => RequiredUpdateGate.resetForTesting();

  /// Opens [storeUrl] and answers whether it opened, so a view can tell the
  /// person to go to the store themselves when it did not.
  Future<bool> openStore() async {
    final String? url = storeUrl;

    return url != null && await Launch.url(url);
  }
}
