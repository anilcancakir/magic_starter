import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:magic_starter/src/support/required_update_gate.dart';
import 'package:material_ui/material_ui.dart';

/// The package's own English copy, so the default view renders real labels.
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

class _FakeLaunchAdapter implements LaunchAdapter {
  final List<String> opened = <String>[];
  bool answer = true;

  @override
  Future<bool> launch(
    Uri url, {
    LaunchMode mode = LaunchMode.externalApplication,
    String? webOnlyWindowName,
  }) async {
    opened.add('$url');

    return answer;
  }

  @override
  Future<bool> canLaunch(Uri url) async => answer;
}

const Duration _interval = MagicStarterAppUpdateBanner.checkInterval;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> requests;
  late FakeLogManager log;
  late _FakeLaunchAdapter launcher;
  late bool canLeaveSheet;

  void installed({String build = '14', String? store = 'com.apple'}) {
    PackageInfo.setMockInitialValues(
      appName: 'Example',
      packageName: 'com.example.app',
      version: '1.4.0',
      buildNumber: build,
      buildSignature: '',
      installerStore: store,
    );
  }

  void feed({
    Object? ios,
    Object? android,
    int? latest = 15,
    List<Map<String, dynamic>> releases = const <Map<String, dynamic>>[],
  }) {
    Http.fake((request) {
      requests.add(request.url);

      return Http.response(<String, dynamic>{
        'data': releases,
        'meta': <String, dynamic>{
          'latest_build': <String, dynamic>{'ios': latest, 'android': latest},
          'minimum_build': <String, dynamic>{'ios': ios, 'android': android},
        },
      });
    });
  }

  void failingFeed() {
    Http.fake((request) {
      requests.add(request.url);

      return Http.response(<String, dynamic>{'message': 'down'}, 500);
    });
  }

  int feedReads() => requests.where((u) => u.contains('releases')).length;

  void onIos() {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    Config.set('magic_starter.store_review.app_store_id', '123');
    installed();
  }

  void onAndroid() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    installed(store: 'com.android.vending');
  }

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Kernel.flush();
    MagicStarterAppBuild.resetForTesting();
    MagicStarterAppUpdateBanner.resetForTesting();
    RequiredUpdateGate.reset();

    log = Log.fake();
    Auth.fake();
    Vault.fake();
    launcher = _FakeLaunchAdapter();
    Magic.singleton('launch', () => LaunchService(adapter: launcher));

    Config.set('magic_starter.features.required_update', true);
    MagicStarterAppBuild.debugIsWebOverride = false;
    MagicStarterAppBuild.debugReleaseModeOverride = true;
    requests = <String>[];
    canLeaveSheet = true;

    Translator.instance.setLoader(const _ShippedLoader());
    await Translator.instance.setLocale(const Locale('en'));
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    MagicPlatform.debugTvOSOverride = null;
    RequiredUpdateGate.reset();
    MagicStarterAppUpdateBanner.resetForTesting();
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

  /// Registers and boots the starter, then the host's own routes. The gate
  /// starts reading here, before any widget exists.
  Future<void> boot() async {
    final provider = MagicStarterServiceProvider(MagicApp.instance);
    provider.register();
    await provider.boot();

    MagicRoute.page(
      '/',
      () =>
          const Column(children: [Text('home'), MagicStarterAppUpdateBanner()]),
    );
    MagicRoute.page('/inbox', () => const Text('inbox'));
    MagicRoute.page('/detail', () => const Text('detail')).stacked();
    MagicRoute.page(
      '/edit',
      () => const Text('edit'),
    ).overlay(base: '/', canDismiss: () => canLeaveSheet);
  }

  Future<void> mount(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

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

  Future<void> bootAndMount(WidgetTester tester) async {
    await boot();
    await mount(tester);
  }

  /// Unmounts the app and runs the clock past the cooldown.
  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(_interval * 2);
    debugDefaultTargetPlatformOverride = null;
  }

  Future<void> resume(WidgetTester tester) async {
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

  Future<void> resumeLater(WidgetTester tester) async {
    await tester.pump(_interval);
    await resume(tester);
  }

  final Finder gate = find.byType(MagicStarterRequiredUpdateView);
  final Finder home = find.text('home');
  final Finder update = find.text('Update now');

  /// What the router holds: one page, the gate, and nothing under it.
  void expectOnlyTheGate() {
    expect(gate, findsOneWidget);
    expect(MagicRouter.instance.routerConfig.canPop(), isFalse);
    expect(home, findsNothing);
    expect(find.text('inbox'), findsNothing);
    expect(find.text('detail'), findsNothing);
  }

  group('compares the installed build with the minimum', () {
    final Map<String, void Function()> platforms = <String, void Function()>{
      'iOS': onIos,
      'Android': onAndroid,
    };

    for (final MapEntry<String, void Function()> platform
        in platforms.entries) {
      void minimum(Object? build) => feed(
        ios: platform.key == 'iOS' ? build : 99,
        android: platform.key == 'Android' ? build : 99,
      );

      testWidgets('${platform.key}: below gates', (tester) async {
        platform.value();
        minimum(15);
        await bootAndMount(tester);

        expectOnlyTheGate();
        await finish(tester);
      });

      final Map<String, Object?> open = <String, Object?>{
        'equal': 14,
        'above': 13,
        'no minimum': null,
        'a malformed minimum': '15',
      };
      for (final MapEntry<String, Object?> entry in open.entries) {
        testWidgets('${platform.key}: ${entry.key} does not gate', (
          tester,
        ) async {
          platform.value();
          minimum(entry.value);
          await bootAndMount(tester);

          expect(feedReads(), 1);
          expect(home, findsOneWidget);
          expect(gate, findsNothing);
          await finish(tester);
        });
      }
    }
  });

  group('never gates', () {
    final Map<String, void Function()> runs = <String, void Function()>{
      'an unreadable build number': () => installed(build: '1.4.0-rc'),
      'TestFlight': () => installed(store: 'com.apple.testflight'),
      'the simulator': () => installed(store: 'com.apple.simulator'),
      'a sideloaded Android build': () {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        installed(store: null);
      },
      'a debug or profile build': () =>
          MagicStarterAppBuild.debugReleaseModeOverride = false,
      'macOS': () => debugDefaultTargetPlatformOverride = TargetPlatform.macOS,
      'tvOS': () => MagicPlatform.debugTvOSOverride = true,
      'the web': () => MagicStarterAppBuild.debugIsWebOverride = true,
      'the feature off': () =>
          Config.set('magic_starter.features.required_update', false),
    };

    for (final MapEntry<String, void Function()> run in runs.entries) {
      testWidgets('${run.key}, and asks nothing', (tester) async {
        onIos();
        feed(ios: 99, android: 99);
        run.value();
        await bootAndMount(tester);
        await resumeLater(tester);

        expect(home, findsOneWidget);
        expect(gate, findsNothing);
        expect(feedReads(), 0);
        await finish(tester);
      });
    }

    testWidgets('a refused feed', (tester) async {
      onIos();
      failingFeed();
      await bootAndMount(tester);

      expect(feedReads(), 1);
      expect(home, findsOneWidget);
      await finish(tester);
    });

    testWidgets('a body that is not a feed', (tester) async {
      onIos();
      Http.fake((request) => Http.response(<String>['nonsense']));
      await bootAndMount(tester);

      expect(home, findsOneWidget);
      await finish(tester);
    });

    testWidgets('and its own address leads home', (tester) async {
      onIos();
      feed();
      await bootAndMount(tester);

      MagicRoute.to(MagicStarterConfig.requiredUpdateRoute());
      await tester.pumpAndSettle();

      expect(home, findsOneWidget);
      await finish(tester);
    });
  });

  group('while it shows', () {
    testWidgets('a read that ends before the first frame hides the app', (
      tester,
    ) async {
      onIos();
      feed(ios: 15);
      final List<String> built = <String>[];
      await boot();
      MagicRoute.page('/probe', () {
        built.add('probe');

        return const Text('probe');
      });
      MagicRouter.instance.setInitialLocation('/probe');
      await mount(tester);

      expectOnlyTheGate();
      expect(built, isEmpty);
      await finish(tester);
    });

    testWidgets('it replaces the pages that were open', (tester) async {
      onAndroid();
      feed();
      await bootAndMount(tester);
      MagicRoute.to('/detail');
      await tester.pumpAndSettle();
      expect(MagicRouter.instance.routerConfig.canPop(), isTrue);

      feed(android: 15);
      await resumeLater(tester);

      expectOnlyTheGate();
      await finish(tester);
    });

    testWidgets('back does not leave it', (tester) async {
      onAndroid();
      feed();
      await bootAndMount(tester);
      MagicRoute.to('/inbox');
      await tester.pumpAndSettle();
      feed(android: 15);
      await resumeLater(tester);
      expectOnlyTheGate();

      // The system's back button, then a programmatic back through the
      // router's own history.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expectOnlyTheGate();

      MagicRoute.back(fallback: '/');
      await tester.pumpAndSettle();
      expectOnlyTheGate();
      await finish(tester);
    });

    testWidgets('no edge swipe leaves it on iOS', (tester) async {
      onIos();
      MagicRouter.instance.defaultTransition = RouteTransition.platform;
      feed();
      await bootAndMount(tester);
      MagicRoute.to('/detail');
      await tester.pumpAndSettle();
      feed(ios: 15);
      await resumeLater(tester);

      await tester.dragFrom(const Offset(2, 400), const Offset(350, 0));
      await tester.pumpAndSettle();

      expectOnlyTheGate();
      await finish(tester);
    });

    testWidgets('no navigation and no link covers it', (tester) async {
      onIos();
      feed(ios: 15);
      await bootAndMount(tester);

      final List<void Function()> attempts = <void Function()>[
        () => MagicRoute.to('/inbox'),
        () => MagicRoute.to('/detail'),
        () => MagicRoute.push('/inbox'),
        () => MagicRoute.replace('/inbox'),
        () => MagicRoute.to('/edit'),
        () => unawaited(
          MagicRouter.instance.routerConfig.routeInformationProvider
              .didPushRouteInformation(
                RouteInformation(uri: Uri.parse('https://example.com/inbox')),
              ),
        ),
      ];
      for (final void Function() attempt in attempts) {
        attempt();
        await tester.pumpAndSettle();
        expectOnlyTheGate();
      }
      await finish(tester);
    });

    testWidgets('a sheet that refuses to close gives way once it closes', (
      tester,
    ) async {
      onIos();
      feed();
      await bootAndMount(tester);
      MagicRoute.to('/edit');
      await tester.pumpAndSettle();
      canLeaveSheet = false;
      feed(ios: 15);
      await resumeLater(tester);
      expect(find.text('edit'), findsOneWidget);

      canLeaveSheet = true;
      MagicRoute.back();
      await tester.pumpAndSettle();

      expectOnlyTheGate();
      await finish(tester);
    });

    testWidgets('a failed later read keeps it', (tester) async {
      onIos();
      feed(ios: 15);
      await bootAndMount(tester);

      failingFeed();
      await resumeLater(tester);

      expect(feedReads(), 2);
      expectOnlyTheGate();
      await finish(tester);
    });
  });

  group('for a signed-out person behind a global auth guard', () {
    // A host's kernel may register before or after the starter's provider, and
    // global middleware runs in that order.
    for (final bool hostFirst in <bool>[true, false]) {
      final String order = hostFirst ? 'first' : 'last';

      Future<void> bootGuarded() async {
        if (hostFirst) Kernel.addGlobal(EnsureAuthenticated.new);
        await boot();
        if (!hostFirst) Kernel.addGlobal(EnsureAuthenticated.new);
        MagicRoute.page(
          MagicStarterConfig.loginRoute(),
          () => const Text('login'),
        );
      }

      testWidgets('an answer before the first frame gates, guard $order', (
        tester,
      ) async {
        onIos();
        feed(ios: 15);
        await bootGuarded();
        MagicRouter.instance.setInitialLocation('/inbox');
        await mount(tester);
        expect(tester.takeException(), isNull);
        expectOnlyTheGate();

        feed();
        await resumeLater(tester);
        expect(find.text('login'), findsOneWidget);
        expect(MagicRouter.instance.pullIntendedUrl(), '/inbox');
        await finish(tester);
      });

      testWidgets('an answer on a resume gates, guard $order', (tester) async {
        onIos();
        feed();
        await bootGuarded();
        await mount(tester);
        expect(find.text('login'), findsOneWidget);

        feed(ios: 15);
        await resumeLater(tester);
        expect(tester.takeException(), isNull);
        expectOnlyTheGate();
        expect(find.text('login'), findsNothing);

        feed();
        await resumeLater(tester);
        expect(find.text('login'), findsOneWidget);
        await finish(tester);
      });
    }
  });

  group('a signed-out visitor who had a url held before the gate closed', () {
    Future<void> closeAndOpenAt(WidgetTester tester, String page) async {
      onIos();
      feed();
      await boot();
      MagicRoute.page(
        MagicStarterConfig.loginRoute(),
        () => const Text('login'),
      );
      MagicRoute.page('/auth/register', () => const Text('register'));
      await mount(tester);
      MagicRoute.to(page);
      await tester.pumpAndSettle();
      MagicRouter.instance.setIntendedUrl('/detail');

      feed(ios: 15);
      await resumeLater(tester);
      expectOnlyTheGate();
      feed();
      await resumeLater(tester);
    }

    testWidgets('continues on the public page that was open', (tester) async {
      await closeAndOpenAt(tester, '/inbox');

      expect(find.text('inbox'), findsOneWidget);
      await finish(tester);
    });

    for (final String page in <String>['/auth/login', '/auth/register']) {
      testWidgets('keeps the held url on $page', (tester) async {
        await closeAndOpenAt(tester, page);

        expect(find.text('detail'), findsOneWidget);
        await finish(tester);
      });
    }
  });

  for (final String route in <String>['/güncelle', '/too old']) {
    testWidgets('gates at "$route" and opens again', (tester) async {
      onIos();
      Config.set('magic_starter.routes.required_update', route);
      Kernel.addGlobal(EnsureAuthenticated.new);
      Auth.fake();
      feed(ios: 15);
      await boot();
      MagicRoute.page(
        MagicStarterConfig.loginRoute(),
        () => const Text('login'),
      );
      await mount(tester);
      expect(tester.takeException(), isNull);
      expectOnlyTheGate();

      feed();
      await resumeLater(tester);
      expect(gate, findsNothing);
      expect(find.text('login'), findsOneWidget);
      await finish(tester);
    });
  }

  group('when the store has nothing newer than the installed build', () {
    for (final int latest in <int>[14, 13]) {
      testWidgets('a minimum above it does not gate, latest $latest', (
        tester,
      ) async {
        onIos();
        feed(ios: 20, latest: latest);
        await bootAndMount(tester);

        expect(home, findsOneWidget);
        expect(gate, findsNothing);
        expect(
          log.entries.where((e) => e.message.contains('minimum build 20')),
          hasLength(1),
        );
        await finish(tester);
      });
    }

    testWidgets('an unknown latest build still gates', (tester) async {
      onIos();
      feed(ios: 20, latest: null);
      await bootAndMount(tester);

      expectOnlyTheGate();
      await finish(tester);
    });
  });

  testWidgets('a page that stayed open leaves no held url behind', (
    tester,
  ) async {
    onIos();
    feed();
    await bootAndMount(tester);
    MagicRoute.to('/edit');
    await tester.pumpAndSettle();
    canLeaveSheet = false;
    feed(ios: 15);
    await resumeLater(tester);
    expect(find.text('edit'), findsOneWidget);
    expect(MagicRouter.instance.hasIntendedUrl, isTrue);

    feed();
    await resumeLater(tester);

    expect(find.text('edit'), findsOneWidget);
    expect(MagicRouter.instance.hasIntendedUrl, isFalse);
    await finish(tester);
  });

  group('checks again', () {
    testWidgets('one minute after a failed read', (tester) async {
      onIos();
      failingFeed();
      await bootAndMount(tester);
      expect(feedReads(), 1);
      feed(ios: 15);

      await tester.pump(const Duration(seconds: 59));
      await resume(tester);
      expect(feedReads(), 1);

      await tester.pump(const Duration(seconds: 1));
      await resume(tester);
      expect(feedReads(), 2);
      expectOnlyTheGate();
      await finish(tester);
    });

    testWidgets('on a resume, at most once per cooldown', (tester) async {
      onIos();
      feed();
      await bootAndMount(tester);
      feed(ios: 15);

      await tester.pump(const Duration(minutes: 14));
      await resume(tester);
      expect(feedReads(), 1);
      expect(home, findsOneWidget);

      await tester.pump(const Duration(minutes: 1));
      await resume(tester);
      expect(feedReads(), 2);
      expectOnlyTheGate();
      await finish(tester);
    });

    testWidgets('and opens at home when the minimum drops', (tester) async {
      onIos();
      feed(ios: 15);
      await bootAndMount(tester);
      expectOnlyTheGate();

      feed(ios: 14);
      await resumeLater(tester);

      expect(gate, findsNothing);
      expect(home, findsOneWidget);
      await finish(tester);
    });

    testWidgets('and opens on the page it closed', (tester) async {
      onIos();
      feed();
      await bootAndMount(tester);
      MagicRoute.to('/inbox', query: <String, String>{'tab': 'new'});
      await tester.pumpAndSettle();
      feed(ios: 15);
      await resumeLater(tester);
      expectOnlyTheGate();

      feed();
      await resumeLater(tester);

      expect(find.text('inbox'), findsOneWidget);
      expect(MagicRouter.instance.currentLocation, '/inbox?tab=new');

      MagicRoute.back(fallback: '/');
      await tester.pumpAndSettle();
      expect(home, findsOneWidget, reason: 'back never returns to the gate');
      await finish(tester);
    });

    testWidgets('and opens at home when the last link has no page', (
      tester,
    ) async {
      onIos();
      feed(ios: 15);
      await bootAndMount(tester);
      MagicRoute.to('/nope');
      await tester.pumpAndSettle();
      expectOnlyTheGate();

      feed();
      await resumeLater(tester);
      expect(gate, findsNothing);
      expect(find.text('home'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('and opens on the last link that arrived meanwhile', (
      tester,
    ) async {
      onIos();
      feed(ios: 15);
      await bootAndMount(tester);
      MagicRoute.to('/detail');
      await tester.pumpAndSettle();

      feed();
      await resumeLater(tester);

      expect(find.text('detail'), findsOneWidget);
      expect(gate, findsNothing);
      expect(MagicRouter.instance.routerConfig.canPop(), isFalse);
      await finish(tester);
    });
  });

  group('beside the update banner', () {
    setUp(() => Config.set('magic_starter.features.app_update', true));

    testWidgets('one read serves both', (tester) async {
      onIos();
      feed();
      await bootAndMount(tester);

      expect(find.byType(MSUpdateBanner), findsOneWidget);
      expect(feedReads(), 1);

      await resumeLater(tester);
      expect(feedReads(), 2);
      await finish(tester);
    });

    testWidgets('the banner is silent below the minimum', (tester) async {
      onIos();
      feed(ios: 15);
      await boot();
      MagicStarter.view.register(
        RequiredUpdateGate.viewKey,
        () => const Column(
          children: [Text('stop'), MagicStarterAppUpdateBanner()],
        ),
      );
      await mount(tester);
      await tester.pumpAndSettle();

      expect(find.text('stop'), findsOneWidget);
      expect(find.byType(MSUpdateBanner), findsNothing);
      expect(feedReads(), 1);

      feed();
      await resumeLater(tester);
      expect(home, findsOneWidget);
      expect(find.byType(MSUpdateBanner), findsOneWidget);
      await finish(tester);
    });

    testWidgets('an offer already on screen goes when the gate cannot close', (
      tester,
    ) async {
      onIos();
      feed();
      await bootAndMount(tester);
      expect(find.byType(MSUpdateBanner), findsOneWidget);
      MagicRoute.to('/edit');
      await tester.pumpAndSettle();
      canLeaveSheet = false;

      feed(ios: 15);
      await resumeLater(tester);

      expect(find.text('edit'), findsOneWidget);
      expect(find.byType(MSUpdateBanner, skipOffstage: false), findsNothing);
      await finish(tester);
    });
  });

  testWidgets('a registered view replaces the default and gets the facts', (
    tester,
  ) async {
    onIos();
    feed(
      ios: 15,
      releases: <Map<String, dynamic>>[
        <String, dynamic>{'version': '1.6.0', 'ios_build': 16},
        <String, dynamic>{'version': '1.5.0', 'ios_build': 15},
      ],
    );
    late MagicStarterRequiredUpdate received;
    await boot();
    MagicStarter.view.registerFor<MagicStarterRequiredUpdate>(
      RequiredUpdateGate.viewKey,
      (required) {
        received = required;

        return const Text('custom');
      },
    );
    await mount(tester);

    expect(gate, findsNothing);
    expect(find.text('custom'), findsOneWidget);
    expect(received.installedBuild, 14);
    expect(received.installedVersion, '1.4.0');
    expect(received.minimumBuild, 15);
    expect(received.minimumVersion, '1.5.0');
    expect(received.storeUrl, 'https://apps.apple.com/app/id123');
    await finish(tester);
  });

  group('the default view', () {
    testWidgets('names both versions and opens the store', (tester) async {
      onAndroid();
      feed(
        android: 15,
        releases: <Map<String, dynamic>>[
          <String, dynamic>{'version': '1.5.0', 'android_build': 15},
        ],
      );
      await bootAndMount(tester);

      expect(find.text('Update required'), findsOneWidget);
      expect(find.text('1.4.0 (14)'), findsOneWidget);
      expect(find.text('1.5.0 (15)'), findsOneWidget);

      await tester.tap(update);
      await tester.pumpAndSettle();

      expect(launcher.opened, <String>[
        'https://play.google.com/store/apps/details?id=com.example.app',
      ]);
      expect(find.textContaining('could not be opened'), findsNothing);
      await finish(tester);
    });

    testWidgets('names the build alone when the feed knows no version', (
      tester,
    ) async {
      onIos();
      feed(ios: 15);
      await bootAndMount(tester);

      expect(find.text('15'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('says when the store cannot be opened, until it can', (
      tester,
    ) async {
      onIos();
      feed(ios: 15);
      launcher.answer = false;
      await bootAndMount(tester);

      await tester.tap(update);
      await tester.pumpAndSettle();
      expect(find.textContaining('could not be opened'), findsOneWidget);

      launcher.answer = true;
      await tester.tap(update);
      await tester.pumpAndSettle();
      expect(find.textContaining('could not be opened'), findsNothing);
      await finish(tester);
    });

    testWidgets('gates without an App Store id, says so and warns', (
      tester,
    ) async {
      onIos();
      Config.set('magic_starter.store_review.app_store_id', null);
      feed(ios: 15);
      await bootAndMount(tester);
      expectOnlyTheGate();

      await tester.tap(update);
      await tester.pumpAndSettle();

      expect(launcher.opened, isEmpty);
      expect(find.textContaining('could not be opened'), findsOneWidget);
      expect(
        log.entries.where((e) => e.message.contains('app_store_id')),
        hasLength(1),
      );
      await finish(tester);
    });

    testWidgets('fits 320 px at 200% text and names its button', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      onIos();
      feed(
        ios: 15,
        releases: <Map<String, dynamic>>[
          <String, dynamic>{'version': '1.5.0', 'ios_build': 15},
        ],
      );
      launcher.answer = false;
      await boot();
      await mount(tester, size: const Size(320, 568), textScale: 2);

      expect(
        tester.getSemantics(find.bySemanticsLabel('Update now')),
        isSemantics(
          label: 'Update now',
          isButton: true,
          isEnabled: true,
          hasEnabledState: true,
          hasTapAction: true,
          isFocusable: true,
        ),
      );
      await tester.ensureVisible(update);
      await tester.tap(update);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      for (final Element text in find.byType(RichText).evaluate()) {
        final Rect box = tester.getRect(find.byWidget(text.widget));
        expect(box.left, greaterThanOrEqualTo(0));
        expect(box.right, lessThanOrEqualTo(320));
      }
      expect(
        tester.getSemantics(find.textContaining('could not be opened')),
        isSemantics(isLiveRegion: true),
      );

      semantics.dispose();
      await finish(tester);
    });
  });
}
