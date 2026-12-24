import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:magic_starter/src/support/store_release_check.dart';
import 'package:material_ui/material_ui.dart';

/// The package's own English copy, so the default views render real labels.
class _ShippedLoader implements TranslationLoader {
  const _ShippedLoader();

  @override
  Future<Map<String, dynamic>> load(Locale _) async {
    final raw = File('${Directory.current.path}/assets/stubs/install/en.stub')
        .readAsStringSync();

    return _flatten(jsonDecode(raw) as Map<String, dynamic>);
  }

  static Map<String, dynamic> _flatten(
    Map<String, dynamic> json, [
    String prefix = '',
  ]) {
    return <String, dynamic>{
      for (final MapEntry<String, dynamic> entry in json.entries)
        if (entry.value case final Map<String, dynamic> nested)
          ..._flatten(nested, '$prefix${entry.key}.')
        else
          '$prefix${entry.key}': entry.value,
    };
  }
}

const Duration _interval = MagicStarterAppUpdateBanner.checkInterval;

void main() {
  // Enabled before the tests are declared, as a flutter_test_config.dart would:
  // the tracker reports what it collected in a tearDownAll, so anything the
  // testing resets leave undisposed fails this file.
  LeakTesting.enable();
  TestWidgetsFlutterBinding.ensureInitialized();

  late int feedReads;

  void feed({int? minimum}) {
    Http.fake((request) {
      feedReads++;

      return Http.response(<String, dynamic>{
        'data': <Map<String, dynamic>>[],
        'meta': <String, dynamic>{
          'latest_build': <String, dynamic>{'ios': 15},
          'minimum_build': <String, dynamic>{'ios': minimum},
        },
      });
    });
  }

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    // magic does not dispose its router's branch notifier before magic#447, so
    // the router is created here, before the tracker watches the test.
    MagicRouter.instance;
    Kernel.flush();
    Log.fake();
    Auth.fake();
    Vault.fake();

    Config.set('magic_starter.features.required_update', true);
    Config.set('magic_starter.store_review.app_store_id', '123');
    MagicStarterAppBuild.debugIsWebOverride = false;
    MagicStarterAppBuild.debugReleaseModeOverride = true;
    PackageInfo.setMockInitialValues(
      appName: 'Example',
      packageName: 'com.example.app',
      version: '1.4.0',
      buildNumber: '14',
      buildSignature: '',
      installerStore: 'com.apple',
    );
    feedReads = 0;

    Translator.instance.setLoader(const _ShippedLoader());
    await Translator.instance.setLocale(const Locale('en'));
  });

  tearDown(() {
    MagicStarterAppBuild.resetForTesting();
    Http.unfake();
    Vault.unfake();
    Auth.unfake();
    Log.unfake();
    MagicRouter.reset();
    Kernel.flush();
    MagicApp.reset();
    Magic.flush();
  });

  void size(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
  }

  /// Boots the starter and the app around it, as a host does.
  Future<void> bootAndMount(WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    size(tester);

    final provider = MagicStarterServiceProvider(MagicApp.instance);
    provider.register();
    await provider.boot();
    MagicRoute.page('/', () => const Text('home'));

    await tester.pumpWidget(
      WindTheme(
        data: WindThemeData(aliases: MagicStarterTokens.defaultAliases),
        child: MaterialApp.router(
          routerConfig: MagicRouter.instance.routerConfig,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> mountBanner(WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    size(tester);
    Config.set('magic_starter.features.app_update', true);

    await tester.pumpWidget(
      MaterialApp(
        home: WindTheme(
          data: WindThemeData(aliases: MagicStarterTokens.defaultAliases),
          child: const Scaffold(body: MagicStarterAppUpdateBanner()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> resumeLater(WidgetTester tester) async {
    await tester.pump(_interval);
    for (final AppLifecycleState state in <AppLifecycleState>[
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
  }

  /// Ends a test as the docs ask a host to: unmount, then [reset] in the body,
  /// because Flutter before 3.50 looks for pending timers ahead of
  /// `addTearDown`.
  Future<void> unmount(
    WidgetTester tester, {
    void Function() reset = MagicStarterRequiredUpdate.resetForTesting,
  }) async {
    await tester.pumpWidget(const SizedBox());
    reset();
    debugDefaultTargetPlatformOverride = null;
  }

  /// A feed whose answer waits for the returned completer.
  Completer<void> heldFeed() {
    final answer = Completer<void>();
    Http.fake((request) async {
      feedReads++;
      await answer.future;

      return Http.response(<String, dynamic>{
        'data': <Map<String, dynamic>>[],
        'meta': <String, dynamic>{
          'latest_build': <String, dynamic>{'ios': 15},
          'minimum_build': <String, dynamic>{'ios': 15},
        },
      });
    });

    return answer;
  }

  final Finder gate = find.byType(MagicStarterRequiredUpdateView);
  final Finder home = find.text('home');
  final Finder banner = find.byType(MSUpdateBanner);

  group('the required-update gate', () {
    testWidgets('stopped at the update page, leaves nothing behind', (
      tester,
    ) async {
      feed(minimum: 15);
      await bootAndMount(tester);

      expect(gate, findsOneWidget);
      await unmount(tester);
    });

    testWidgets('closes and opens again after a reset', (tester) async {
      feed(minimum: 15);
      await bootAndMount(tester);
      expect(gate, findsOneWidget);

      feed();
      await resumeLater(tester);

      expect(gate, findsNothing);
      expect(home, findsOneWidget);
      await unmount(tester);
    });

    testWidgets('reset with its page mounted, unmounts cleanly', (
      tester,
    ) async {
      feed(minimum: 15);
      await bootAndMount(tester);

      MagicStarterRequiredUpdate.resetForTesting();
      final int reads = feedReads;
      await resumeLater(tester);
      expect(feedReads, reads, reason: 'a reset gate listens to no resume');

      await unmount(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a read that answers after the reset stores nothing', (
      tester,
    ) async {
      final Completer<void> answer = heldFeed();
      await bootAndMount(tester);
      expect(feedReads, 1);
      await unmount(tester);

      answer.complete();
      await tester.pump();

      expect(StoreReleaseCheck.reading.value, isNull);
      StoreReleaseCheck.resetForTesting();
    });
  });

  group('the update banner', () {
    const void Function() reset = MagicStarterAppUpdateBanner.resetForTesting;

    setUp(() => Config.set('magic_starter.features.required_update', false));

    testWidgets('offers again after a reset, leaves nothing behind', (
      tester,
    ) async {
      feed();
      await mountBanner(tester);
      expect(banner, findsOneWidget);
      await unmount(tester, reset: reset);

      await mountBanner(tester);
      expect(banner, findsOneWidget);
      expect(feedReads, 2);
      await unmount(tester, reset: reset);
    });

    testWidgets('a check that ends after the reset stores nothing', (
      tester,
    ) async {
      final Completer<void> answer = heldFeed();
      await mountBanner(tester);
      expect(feedReads, 1);
      await unmount(tester, reset: reset);

      // The tracker reports a notifier the late check would create.
      answer.complete();
      await tester.pump();

      feed();
      await mountBanner(tester);
      expect(banner, findsOneWidget);
      await unmount(tester, reset: reset);
    });

    testWidgets('reset while mounted, unmounts cleanly', (tester) async {
      feed();
      await mountBanner(tester);

      MagicStarterAppUpdateBanner.resetForTesting();
      await tester.pumpAndSettle();

      await unmount(tester, reset: reset);
      expect(tester.takeException(), isNull);
    });
  });
}
