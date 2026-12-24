import 'dart:io' show Platform;

import 'package:flutter/foundation.dart'
    show
        TargetPlatform,
        defaultTargetPlatform,
        kIsWeb,
        kReleaseMode,
        visibleForTesting;
import 'package:magic/magic.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../configuration/magic_starter_config.dart';

/// The build this app is running: its version, its build number, where it was
/// installed from and the platform it runs on.
///
/// One read of the platform's package info for the whole package: the support
/// conversation's client context, the version caption and the update banner all
/// go through [info], so none of them reads it a second way.
///
/// ## Failure mode
///
/// A platform that cannot answer is logged and read as `null`; a caller leaves
/// its field out or stays quiet. Nothing here throws into the widget tree.
class MagicStarterAppBuild {
  MagicStarterAppBuild._();

  /// The installer id of an App Store install on iOS.
  static const String _appStoreInstaller = 'com.apple';

  /// The installer id of a Play Store install on Android.
  static const String _playStoreInstaller = 'com.android.vending';

  /// The version in an Apple system string, `major.minor[.patch]` standing on
  /// its own. The words around it are not matched: Apple localises them.
  static final RegExp _appleVersion = RegExp(
    r'(?<![\w.])\d+\.\d+(\.\d+)?(?![\w.])',
  );

  /// Stands in for `kIsWeb` in a test, which always runs on a host VM.
  @visibleForTesting
  static bool? debugIsWebOverride;

  /// Stands in for `kReleaseMode` in a test, which never runs a release build.
  @visibleForTesting
  static bool? debugReleaseModeOverride;

  /// Stands in for `Platform.operatingSystemVersion` in a test, which can only
  /// read the host's.
  @visibleForTesting
  static String? debugOperatingSystemVersionOverride;

  /// Whether this run is the web build.
  static bool get isWeb => debugIsWebOverride ?? kIsWeb;

  /// The platform the app runs on, for a person to read out: `iOS 26.1`,
  /// `macOS 26.1`, `tvOS 26.1`, `Android`, `Windows`, `Linux` or `Web`.
  ///
  /// Only the Apple platforms carry a version. The system string of Android is
  /// a build id and not its release, that of Windows 11 still says 10.0, and
  /// that of Linux is its kernel's. An Apple string without a readable version
  /// answers the name alone, never the raw text. `null` on any other platform.
  static String? platformLabel() {
    if (isWeb) return 'Web';
    if (MagicPlatform.isTvOS) return _withSystemVersion('tvOS');

    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS => _withSystemVersion('iOS'),
      TargetPlatform.macOS => _withSystemVersion('macOS'),
      TargetPlatform.android => 'Android',
      TargetPlatform.windows => 'Windows',
      TargetPlatform.linux => 'Linux',
      _ => null,
    };
  }

  /// [name] followed by the version in the system string, when it holds one.
  static String _withSystemVersion(String name) {
    final String? version = _appleVersion.stringMatch(
      debugOperatingSystemVersionOverride ?? Platform.operatingSystemVersion,
    );

    return version == null ? name : '$name $version';
  }

  /// Whether this run is a release build.
  static bool get isReleaseMode => debugReleaseModeOverride ?? kReleaseMode;

  /// The package info of the running build, or `null` when the platform cannot
  /// read it.
  ///
  /// `PackageInfo.fromPlatform()` caches per process, and this adds no cache of
  /// its own so that `PackageInfo.setMockInitialValues` keeps working in tests.
  static Future<PackageInfo?> info() async {
    try {
      return await PackageInfo.fromPlatform();
    } catch (error) {
      Log.warning('[MagicStarterAppBuild] package info: $error');

      return null;
    }
  }

  /// Reads the package info once, early.
  ///
  /// On the web call this at boot so the cached build is the one the running
  /// bundle shipped with: package_info_plus reads `version.json` once, and a
  /// later first read could see a newer deploy and report the new build as the
  /// running one.
  static Future<void> prime() async {
    await info();
  }

  /// The caption for a build: `1.4.0 · 27` on the web, `1.4.0 (27)` elsewhere,
  /// and just the version when the build number is empty.
  static String label(PackageInfo info) {
    if (info.buildNumber.isEmpty) return info.version;

    return isWeb
        ? '${info.version} · ${info.buildNumber}'
        : '${info.version} (${info.buildNumber})';
  }

  /// Whether [info] describes an install from the platform's own store: the App
  /// Store on iOS (not TestFlight, not the simulator) or Google Play on
  /// Android. Every other platform and installer is `false`, tvOS included:
  /// it reports as iOS, and its App Store install is no store update to offer.
  static bool isStoreInstall(PackageInfo info) {
    if (MagicPlatform.isTvOS) return false;

    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS => info.installerStore == _appStoreInstaller,
      TargetPlatform.android => info.installerStore == _playStoreInstaller,
      _ => false,
    };
  }

  /// The store page of the app [info] describes: the App Store page of
  /// [MagicStarterConfig.storeReviewAppStoreId] on iOS, the Google Play page
  /// of [PackageInfo.packageName] on Android.
  ///
  /// `null` on iOS without an App Store id, on tvOS, in a browser and on every
  /// other platform.
  static String? storeUrl(PackageInfo info) {
    if (isWeb || MagicPlatform.isTvOS) return null;

    final String? appStoreId = MagicStarterConfig.storeReviewAppStoreId();

    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS when appStoreId != null =>
        'https://apps.apple.com/app/id$appStoreId',
      TargetPlatform.android =>
        'https://play.google.com/store/apps/details?id=${info.packageName}',
      _ => null,
    };
  }

  /// Clears the overrides between tests.
  @visibleForTesting
  static void resetForTesting() {
    debugIsWebOverride = null;
    debugReleaseModeOverride = null;
    debugOperatingSystemVersionOverride = null;
  }
}
