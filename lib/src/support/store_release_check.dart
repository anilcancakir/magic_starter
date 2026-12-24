import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, ValueNotifier, defaultTargetPlatform;
import 'package:magic/magic.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../http/controllers/magic_starter_releases_controller.dart';
import '../models/magic_starter_release.dart';
import 'app_build.dart';

/// What one read of the release feed says about this store install.
class StoreReleaseReading {
  /// Creates a [StoreReleaseReading].
  const StoreReleaseReading({
    required this.info,
    required this.installedBuild,
    required this.feed,
  });

  /// The package info of the running build.
  final PackageInfo info;

  /// [PackageInfo.buildNumber] of [info] as a number.
  final int installedBuild;

  /// The feed the backend answered with.
  final MagicStarterReleaseFeed feed;

  static bool get _isIos => defaultTargetPlatform == TargetPlatform.iOS;

  /// The newest build in this platform's store, or `null` when unknown.
  int? get latestBuild =>
      _isIos ? feed.latestIosBuild : feed.latestAndroidBuild;

  /// The lowest build the backend supports on this platform, or `null`.
  int? get minimumBuild =>
      _isIos ? feed.minimumIosBuild : feed.minimumAndroidBuild;

  /// Whether the backend no longer supports the installed build.
  bool get isBelowMinimum {
    final int? minimum = minimumBuild;

    return minimum != null && installedBuild < minimum;
  }

  /// Whether the installed build has to be replaced and can be.
  ///
  /// A minimum set above the store's latest build is a mistake on the backend:
  /// stopping somebody who already runs that latest build would leave them with
  /// nothing to update to. An unknown latest build proves nothing, so the
  /// minimum decides.
  bool get mustUpdate {
    final int? latest = latestBuild;

    return isBelowMinimum && (latest == null || installedBuild < latest);
  }

  /// The version this platform's [build] shipped as, or `null` when no release
  /// in the feed names it.
  String? versionOf(int build) {
    for (final MagicStarterRelease release in feed.releases) {
      final int? shipped = _isIos ? release.iosBuild : release.androidBuild;
      if (shipped == build && release.version.isNotEmpty) {
        return release.version;
      }
    }

    return null;
  }
}

/// The one read of the release feed a store install makes for the update
/// banner and the required-update gate together.
///
/// Both ask through [runIfDue] and listen to [reading]; the shared cooldown is
/// what keeps two askers at one request.
///
/// ## Failure mode
///
/// A read that fails keeps the last [reading], so it neither closes nor opens
/// the gate. An install no store update could replace (a sideload, TestFlight,
/// an unreadable package) asks nothing for the rest of the session.
abstract final class StoreReleaseCheck {
  /// The least time between two reads.
  static const Duration interval = Duration(minutes: 15);

  /// The least time between a read that failed and the next one.
  static const Duration retryInterval = Duration(minutes: 1);

  static ValueNotifier<StoreReleaseReading?>? _reading;

  /// The last successful read of the session, `null` before it. It lives as
  /// long as the app and only [resetForTesting] replaces it, so a listener that
  /// can outlive a test unsubscribes from the instance it subscribed to.
  static ValueNotifier<StoreReleaseReading?> get reading =>
      _reading ??= ValueNotifier<StoreReleaseReading?>(null);

  /// Runs for [interval] after a read starts, or [retryInterval] after one
  /// failed. A timer rather than a clock reading, so it follows the same time
  /// source as every other timer.
  static Timer? _cooldown;

  static bool _notFromStore = false;

  /// Whether this run can come from a store at all: a release build on iOS or
  /// Android. Never on tvOS, which reports as iOS and has no update to offer.
  static bool get isSupported {
    if (MagicPlatform.isTvOS || MagicStarterAppBuild.isWeb) return false;
    if (!MagicStarterAppBuild.isReleaseMode) return false;

    return defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android;
  }

  /// Reads the feed, unless one was read (or is being read) in the last
  /// [interval], or failed in the last [retryInterval]. Never throws.
  static Future<void> runIfDue() async {
    if (!isSupported || _notFromStore) return;
    if (_cooldown?.isActive ?? false) return;

    final Timer cooldown = _cooldown = Timer(interval, () {});

    // A reset during this read replaces the notifier; the read then ends
    // without touching the session that follows.
    final ValueNotifier<StoreReleaseReading?> session = reading;

    // 1. Only a store install can be replaced by the store's build.
    final PackageInfo? info = await MagicStarterAppBuild.info();
    if (!identical(session, _reading)) return;
    if (info == null || !MagicStarterAppBuild.isStoreInstall(info)) {
      _notFromStore = true;
      return;
    }

    // 2. A build that is not a number compares with nothing.
    final int? installed = int.tryParse(info.buildNumber);
    if (installed == null) return;

    final MagicStarterReleaseFeed? feed =
        await MagicStarterReleasesController.readFeed();
    if (!identical(session, _reading)) return;
    if (feed == null) {
      // Unless a later read has started its own.
      if (identical(_cooldown, cooldown)) {
        cooldown.cancel();
        _cooldown = Timer(retryInterval, () {});
      }
      return;
    }

    session.value = StoreReleaseReading(
      info: info,
      installedBuild: installed,
      feed: feed,
    );
  }

  /// Forgets the session, cancels the cooldown and disposes [reading] without
  /// telling its listeners, which stop hearing later reads. A read still under
  /// way stores nothing.
  static void resetForTesting() {
    _cooldown?.cancel();
    _cooldown = null;
    _notFromStore = false;
    _reading?.dispose();
    _reading = null;
  }
}
