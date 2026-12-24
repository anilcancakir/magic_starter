import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/src/support/app_build.dart';
import 'package:magic_starter/src/support/web_deploy.dart';
import 'package:package_info_plus/package_info_plus.dart';

PackageInfo _package({
  String version = '1.4.0',
  String buildNumber = '27',
  String? installerStore,
}) {
  return PackageInfo(
    appName: 'Uptizm',
    packageName: 'com.example.app',
    version: version,
    buildNumber: buildNumber,
    installerStore: installerStore,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    MagicApp.reset();
    Magic.flush();
    Magic.singleton('log', () => LogManager());
    Config.set('logging', <String, dynamic>{
      'default': 'console',
      'channels': <String, dynamic>{
        'console': <String, dynamic>{'driver': 'console', 'level': 'debug'},
      },
    });

    MagicStarterAppBuild.resetForTesting();
  });

  tearDown(() {
    MagicStarterAppBuild.resetForTesting();
    debugDefaultTargetPlatformOverride = null;
    MagicPlatform.debugTvOSOverride = null;
  });

  group('label', () {
    test('joins version and build with a middle dot on the web', () {
      MagicStarterAppBuild.debugIsWebOverride = true;

      expect(MagicStarterAppBuild.label(_package()), '1.4.0 · 27');
    });

    test('is just the version on the web when the build is empty', () {
      MagicStarterAppBuild.debugIsWebOverride = true;

      expect(MagicStarterAppBuild.label(_package(buildNumber: '')), '1.4.0');
    });

    test('wraps the build in parentheses on mobile', () {
      MagicStarterAppBuild.debugIsWebOverride = false;

      expect(MagicStarterAppBuild.label(_package()), '1.4.0 (27)');
    });

    test('is just the version on mobile when the build is empty', () {
      MagicStarterAppBuild.debugIsWebOverride = false;

      expect(MagicStarterAppBuild.label(_package(buildNumber: '')), '1.4.0');
    });
  });

  group('platformLabel', () {
    String? labelFor(TargetPlatform platform, String osVersion) {
      debugDefaultTargetPlatformOverride = platform;
      MagicStarterAppBuild.debugOperatingSystemVersionOverride = osVersion;

      return MagicStarterAppBuild.platformLabel();
    }

    test('names iOS with its major and minor version', () {
      expect(
        labelFor(TargetPlatform.iOS, 'Version 26.1 (Build 23B85)'),
        'iOS 26.1',
      );
    });

    test('keeps the patch version', () {
      expect(
        labelFor(TargetPlatform.iOS, 'Version 18.0.1 (Build 22A3370)'),
        'iOS 18.0.1',
      );
    });

    test('reads the number from a string in the device language', () {
      expect(
        labelFor(TargetPlatform.iOS, 'Sürüm 26.1 (Yapı 23B85)'),
        'iOS 26.1',
      );
    });

    test('names macOS with its version', () {
      expect(
        labelFor(TargetPlatform.macOS, 'Version 26.1 (Build 25B78)'),
        'macOS 26.1',
      );
    });

    test('names tvOS on an Apple TV, which reports as iOS', () {
      MagicPlatform.debugTvOSOverride = true;

      expect(
        labelFor(TargetPlatform.iOS, 'Version 26.1 (Build 23J579)'),
        'tvOS 26.1',
      );
    });

    test('is just the name when the string holds no version', () {
      for (final String raw in <String>[
        '',
        'nonsense',
        'Version 26 (Build 23B85)',
        'Version 1.2.3.4',
        'Version 26.1beta',
      ]) {
        expect(labelFor(TargetPlatform.iOS, raw), 'iOS', reason: raw);
      }
    });

    test('is just Android, whose build id is not the release', () {
      expect(labelFor(TargetPlatform.android, 'BP1A.250305.019'), 'Android');
    });

    test('is just the name on Windows and Linux', () {
      expect(
        labelFor(TargetPlatform.windows, '"Windows 10 Pro" 10.0 (Build 22631)'),
        'Windows',
      );
      expect(
        labelFor(TargetPlatform.linux, 'Linux 6.8.0-51-generic #52-Ubuntu SMP'),
        'Linux',
      );
    });

    test('is Web in a browser, whatever device the browser runs on', () {
      MagicStarterAppBuild.debugIsWebOverride = true;

      expect(labelFor(TargetPlatform.iOS, 'Version 26.1 (Build 23B85)'), 'Web');
    });

    test('is null on a platform it does not know', () {
      expect(labelFor(TargetPlatform.fuchsia, 'Fuchsia 1.2'), isNull);
    });
  });

  group('isStoreInstall', () {
    test('is true for an App Store install on iOS', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      expect(
        MagicStarterAppBuild.isStoreInstall(
          _package(installerStore: 'com.apple'),
        ),
        isTrue,
      );
    });

    test('is false for a TestFlight install on iOS', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      expect(
        MagicStarterAppBuild.isStoreInstall(
          _package(installerStore: 'com.apple.testflight'),
        ),
        isFalse,
      );
    });

    test('is false for a simulator install on iOS', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      expect(
        MagicStarterAppBuild.isStoreInstall(
          _package(installerStore: 'com.apple.simulator'),
        ),
        isFalse,
      );
    });

    test('is true for a Play Store install on Android', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      expect(
        MagicStarterAppBuild.isStoreInstall(
          _package(installerStore: 'com.android.vending'),
        ),
        isTrue,
      );
    });

    test('is false for a sideloaded Android install', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      expect(MagicStarterAppBuild.isStoreInstall(_package()), isFalse);
    });

    test('is false on tvOS even though it reports as iOS', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      MagicPlatform.debugTvOSOverride = true;

      expect(
        MagicStarterAppBuild.isStoreInstall(
          _package(installerStore: 'com.apple'),
        ),
        isFalse,
      );
    });

    test('is false on macOS whatever the installer says', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;

      expect(
        MagicStarterAppBuild.isStoreInstall(
          _package(installerStore: 'com.apple'),
        ),
        isFalse,
      );
    });
  });

  group('storeUrl', () {
    test('is the App Store link of the configured id on iOS', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      Config.set('magic_starter.store_review.app_store_id', '123');

      expect(
        MagicStarterAppBuild.storeUrl(_package()),
        'https://apps.apple.com/app/id123',
      );
    });

    test('is null on iOS without an App Store id', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      expect(MagicStarterAppBuild.storeUrl(_package()), isNull);
    });

    test('is the Play link of the package on Android', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      expect(
        MagicStarterAppBuild.storeUrl(_package()),
        'https://play.google.com/store/apps/details?id=com.example.app',
      );
    });

    test('is null on tvOS, in a browser and on every other platform', () {
      Config.set('magic_starter.store_review.app_store_id', '123');

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      MagicPlatform.debugTvOSOverride = true;
      expect(MagicStarterAppBuild.storeUrl(_package()), isNull);
      MagicPlatform.debugTvOSOverride = null;

      MagicStarterAppBuild.debugIsWebOverride = true;
      expect(MagicStarterAppBuild.storeUrl(_package()), isNull);
      MagicStarterAppBuild.debugIsWebOverride = null;

      for (final TargetPlatform platform in <TargetPlatform>[
        TargetPlatform.macOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.fuchsia,
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        expect(MagicStarterAppBuild.storeUrl(_package()), isNull);
      }
    });
  });

  group('platform seams', () {
    test('isWeb follows the override and falls back to kIsWeb', () {
      expect(MagicStarterAppBuild.isWeb, kIsWeb);

      MagicStarterAppBuild.debugIsWebOverride = true;
      expect(MagicStarterAppBuild.isWeb, isTrue);

      MagicStarterAppBuild.resetForTesting();
      expect(MagicStarterAppBuild.isWeb, kIsWeb);
    });

    test(
      'isReleaseMode follows the override and falls back to kReleaseMode',
      () {
        expect(MagicStarterAppBuild.isReleaseMode, kReleaseMode);

        MagicStarterAppBuild.debugReleaseModeOverride = true;
        expect(MagicStarterAppBuild.isReleaseMode, isTrue);

        MagicStarterAppBuild.resetForTesting();
        expect(MagicStarterAppBuild.isReleaseMode, kReleaseMode);
      },
    );
  });

  group('info and prime', () {
    test('info returns the values the platform reports', () async {
      PackageInfo.setMockInitialValues(
        appName: 'Uptizm',
        packageName: 'com.example.app',
        version: '2.0.1',
        buildNumber: '31',
        buildSignature: '',
        installerStore: 'com.android.vending',
      );

      final PackageInfo? info = await MagicStarterAppBuild.info();

      expect(info, isNotNull);
      expect(info!.version, '2.0.1');
      expect(info.buildNumber, '31');
      expect(info.installerStore, 'com.android.vending');
    });

    test('prime reads the platform once so the build is cached', () async {
      PackageInfo.setMockInitialValues(
        appName: 'Uptizm',
        packageName: 'com.example.app',
        version: '2.0.1',
        buildNumber: '31',
        buildSignature: '',
      );

      await MagicStarterAppBuild.prime();

      expect((await MagicStarterAppBuild.info())?.buildNumber, '31');
    });

    test('prime keeps the build the backend takes', () async {
      expect(MagicStarterAppBuild.clientBuild, isNull);
      PackageInfo.setMockInitialValues(
        appName: 'Uptizm',
        packageName: 'com.example.app',
        version: '2.0.1',
        buildNumber: '31',
        buildSignature: '',
      );

      await MagicStarterAppBuild.prime();

      expect(MagicStarterAppBuild.clientBuild, 31);
    });
  });

  group('web deploy stub', () {
    test('fetchDeployedBuildNumber answers null off the web', () async {
      expect(await fetchDeployedBuildNumber(), isNull);
    });
  });
}
