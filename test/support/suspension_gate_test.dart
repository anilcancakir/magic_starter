import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:magic_starter/src/support/required_update_gate.dart';
import 'package:magic_starter/src/support/suspension_gate.dart';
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

class _MountCounter extends StatefulWidget {
  const _MountCounter({required this.onMount, required this.child});

  final VoidCallback onMount;
  final Widget child;

  @override
  State<_MountCounter> createState() => _MountCounterState();
}

class _MountCounterState extends State<_MountCounter> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const Map<String, dynamic> spam = <String, dynamic>{
    'reason': 'spam',
    'message': 'Suspended for spam.',
    'until': null,
    'appeal_url': null,
  };
  final DateTime noon = DateTime.utc(2030, 1, 1, 12);

  late FakeAuthManager auth;
  late DateTime clock;
  late int reads;
  late Map<String, dynamic>? serverSuspension;
  late bool serverAnswers;

  MagicStarterAuthUser account({int id = 1, Map<String, dynamic>? suspension}) {
    return MagicStarterAuthUser.fromMap(<String, dynamic>{
      'id': id,
      'suspension': ?suspension,
    });
  }

  Map<String, dynamic> until(DateTime end) => <String, dynamic>{
    ...spam,
    'until': end.toIso8601String(),
  };

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Kernel.flush();
    SuspensionGate.resetForTesting();
    RequiredUpdateGate.resetForTesting();
    Log.fake();
    Vault.fake();
    Http.fake();

    clock = noon;
    Carbon.setTestNow(Carbon.fromDateTime(clock));
    reads = 0;
    serverSuspension = null;
    serverAnswers = true;
    auth = Auth.fake(user: account());
    auth.refreshUserUsing(() {
      reads++;

      return serverAnswers ? account(suspension: serverSuspension) : null;
    });

    Config.set('magic_starter.features.suspensions', true);
    Translator.instance.setLoader(const _ShippedLoader());
    await Translator.instance.setLocale(const Locale('en'));
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    SuspensionGate.resetForTesting();
    RequiredUpdateGate.resetForTesting();
    MagicStarterAppBuild.resetForTesting();
    Carbon.setTestNow();
    for (final String key in <String>[
      'magic_starter.features.suspensions',
      'magic_starter.features.required_update',
      'magic_starter.features.billing',
      'magic_starter.routes.suspended',
      'magic_starter.suspension.open_paths',
    ]) {
      Config.set(key, null);
    }
    Http.unfake();
    Vault.unfake();
    Auth.unfake();
    Log.unfake();
    MagicRouter.reset();
    Kernel.flush();
    MagicApp.reset();
    Magic.flush();
  });

  Future<void> boot() async {
    Kernel.registerAll(<String, MagicMiddleware Function()>{
      'auth': EnsureAuthenticated.new,
      'guest': RedirectIfAuthenticated.new,
    });
    final provider = MagicStarterServiceProvider(MagicApp.instance);
    provider.register();
    await provider.boot();

    MagicRoute.group(
      middleware: <String>['auth'],
      routes: () {
        MagicRoute.page('/', () => const Text('home'));
        MagicRoute.page('/inbox', () => const Text('inbox'));
        MagicRoute.page('/detail', () => const Text('detail')).stacked();
        MagicRoute.page(
          MagicStarterConfig.billingRoute(),
          () => const Text('billing'),
        );
      },
    );
    MagicRoute.page(
      MagicStarterConfig.loginRoute(),
      () => const Text('login'),
    ).middleware(<String>['guest']);
  }

  Future<void> mount(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);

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

  /// Unmounts the app and releases the gate's timer.
  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    MagicStarterSuspension.resetForTesting();
    MagicStarterRequiredUpdate.resetForTesting();
    debugDefaultTargetPlatformOverride = null;
  }

  Future<void> suspend(
    WidgetTester tester, [
    Map<String, dynamic> suspension = spam,
  ]) async {
    serverSuspension = suspension;
    Auth.guard().setUser(account(suspension: suspension));
    await tester.pumpAndSettle();
  }

  /// Moves the clock and the timers together.
  Future<void> pass(WidgetTester tester, Duration duration) async {
    clock = clock.add(duration);
    Carbon.setTestNow(Carbon.fromDateTime(clock));
    await tester.pump(duration);
    await tester.pumpAndSettle();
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

  final Finder gate = find.byType(MagicStarterSuspendedView);
  final Finder home = find.text('home');

  void expectOnlyTheGate() {
    expect(gate, findsOneWidget);
    expect(MagicRouter.instance.routerConfig.canPop(), isFalse);
    for (final String page in <String>['home', 'inbox', 'detail', 'login']) {
      expect(find.text(page), findsNothing);
    }
  }

  group('closes', () {
    testWidgets('before the first page for a restored user that carries it', (
      tester,
    ) async {
      Auth.guard().setUser(account(suspension: spam));
      await bootAndMount(tester);

      expectOnlyTheGate();
      expect(find.text('Suspended for spam.'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('over an open page when a later user carries it', (
      tester,
    ) async {
      await bootAndMount(tester);
      MagicRoute.to('/detail');
      await tester.pumpAndSettle();

      await suspend(tester);

      expectOnlyTheGate();
      await finish(tester);
    });

    testWidgets('on a sign-in, and continues to the held link once lifted', (
      tester,
    ) async {
      Auth.fake();
      await boot();
      MagicRouter.instance.setInitialLocation('/inbox?tab=new');
      await mount(tester);
      expect(find.text('login'), findsOneWidget);

      await Auth.login(<String, dynamic>{
        'token': 't',
      }, account(suspension: spam));
      await tester.pumpAndSettle();
      expectOnlyTheGate();

      // What every sign-in of the starter ends with.
      MagicStarterAuthController.instance.navigateHome();
      await tester.pumpAndSettle();
      expectOnlyTheGate();

      await SuspensionGate.checkAgain();
      Auth.guard().setUser(account());
      await Event.dispatch(AuthRestored(account()));
      await tester.pumpAndSettle();
      expect(MagicRouter.instance.currentLocation, '/inbox?tab=new');
      await finish(tester);
    });

    testWidgets('and is not judged by a copy whose end has passed', (
      tester,
    ) async {
      Auth.guard().setUser(
        account(suspension: until(noon.subtract(const Duration(days: 1)))),
      );
      await bootAndMount(tester);

      expect(home, findsOneWidget);
      await finish(tester);
    });

    testWidgets('not for a payload of another shape', (tester) async {
      Auth.guard().setUser(
        MagicStarterAuthUser.fromMap(<String, dynamic>{
          'id': 1,
          'suspension': 'yes',
        }),
      );
      await bootAndMount(tester);

      expect(home, findsOneWidget);
      await finish(tester);
    });
  });

  group('while closed', () {
    testWidgets('no navigation and no link covers it', (tester) async {
      await bootAndMount(tester);
      await suspend(tester);

      for (final void Function() attempt in <void Function()>[
        () => MagicRoute.to('/inbox'),
        () => MagicRoute.to('/detail'),
        () => MagicRoute.push('/inbox'),
        () => MagicRoute.replace('/inbox'),
        () => MagicRoute.to(MagicStarterConfig.loginRoute()),
        () => MagicRoute.back(fallback: '/'),
        () => unawaited(
          MagicRouter.instance.routerConfig.routeInformationProvider
              .didPushRouteInformation(
                RouteInformation(uri: Uri.parse('https://example.com/inbox')),
              ),
        ),
      ]) {
        attempt();
        await tester.pumpAndSettle();
        expectOnlyTheGate();
      }
      await finish(tester);
    });

    testWidgets('a user without the key closes nothing down until the server '
        'sent it', (tester) async {
      await bootAndMount(tester);
      await suspend(tester);

      // The cached copy of a restore, or the answer of a write.
      Auth.guard().setUser(account());
      await tester.pumpAndSettle();

      expectOnlyTheGate();
      await finish(tester);
    });

    testWidgets('an open path opens over it, and back returns to it', (
      tester,
    ) async {
      await bootAndMount(tester);
      await suspend(tester);

      MagicRoute.push(MagicStarterConfig.billingRoute());
      await tester.pumpAndSettle();
      expect(find.text('billing'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expectOnlyTheGate();

      MagicRoute.to(MagicStarterConfig.billingRoute());
      await tester.pumpAndSettle();
      expect(find.text('billing'), findsOneWidget);
      MagicRoute.back(fallback: '/');
      await tester.pumpAndSettle();
      expectOnlyTheGate();
      await finish(tester);
    });

    testWidgets('a closed page pushed over an open one leads to it', (
      tester,
    ) async {
      await bootAndMount(tester);
      await suspend(tester);
      MagicRoute.push(MagicStarterConfig.billingRoute());
      await tester.pumpAndSettle();

      MagicRoute.push('/inbox');
      await tester.pumpAndSettle();

      expectOnlyTheGate();
      await finish(tester);
    });

    testWidgets('the app decides which paths stay open', (tester) async {
      Config.set('magic_starter.suspension.open_paths', <String>['/inbox']);
      await bootAndMount(tester);
      await suspend(tester);

      MagicRoute.push(MagicStarterConfig.billingRoute());
      await tester.pumpAndSettle();
      expectOnlyTheGate();

      MagicRoute.push('/inbox');
      await tester.pumpAndSettle();
      expect(find.text('inbox'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('the email gate leaves an open path to it', (tester) async {
      Config.set('magic_starter.features.email_verification', true);
      addTearDown(
        () => Config.set('magic_starter.features.email_verification', null),
      );
      await bootAndMount(tester);
      final EnsureEmailVerified guard = EnsureEmailVerified();
      String? redirect(String path) =>
          guard.redirectTargetFor(Uri(path: path), path);
      final String billing = MagicStarterConfig.billingRoute();
      final String notice = MagicStarterConfig.verifyEmailNoticeRoute();

      Auth.guard().setUser(
        MagicStarterAuthUser.fromMap(<String, dynamic>{
          'id': 1,
          'requires_email_verification': true,
        }),
      );
      expect(redirect(billing), notice);

      Auth.guard().setUser(
        MagicStarterAuthUser.fromMap(<String, dynamic>{
          'id': 1,
          'requires_email_verification': true,
          'suspension': spam,
        }),
      );
      expect(SuspensionGate.isClosed, isTrue);
      expect(redirect(billing), isNull);
      expect(redirect('/inbox'), notice);
      await tester.pumpAndSettle();
      await finish(tester);
    });
  });

  group('opens', () {
    testWidgets('on the page it closed over', (tester) async {
      await bootAndMount(tester);
      MagicRoute.to('/inbox', query: <String, String>{'tab': 'new'});
      await tester.pumpAndSettle();
      await suspend(tester);

      serverSuspension = null;
      expect(
        await SuspensionGate.checkAgain(),
        MagicStarterSuspensionCheck.lifted,
      );
      await tester.pumpAndSettle();

      expect(gate, findsNothing);
      expect(MagicRouter.instance.currentLocation, '/inbox?tab=new');
      MagicRoute.back(fallback: '/');
      await tester.pumpAndSettle();
      expect(home, findsOneWidget, reason: 'back never returns to the gate');
      await finish(tester);
    });

    testWidgets('on the last link that arrived meanwhile', (tester) async {
      await bootAndMount(tester);
      await suspend(tester);
      MagicRoute.to('/inbox');
      await tester.pumpAndSettle();

      serverSuspension = null;
      await SuspensionGate.checkAgain();
      await tester.pumpAndSettle();

      expect(find.text('inbox'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('at home when the last link has no page', (tester) async {
      await bootAndMount(tester);
      await suspend(tester);
      MagicRoute.to('/nope');
      await tester.pumpAndSettle();
      expectOnlyTheGate();

      serverSuspension = null;
      await SuspensionGate.checkAgain();
      await tester.pumpAndSettle();
      expect(home, findsOneWidget);
      await finish(tester);
    });

    testWidgets('at home when the last link has no page and an open path is '
        'left', (tester) async {
      await bootAndMount(tester);
      await suspend(tester);
      MagicRoute.to('/nope');
      await tester.pumpAndSettle();
      MagicRoute.push(MagicStarterConfig.billingRoute());
      await tester.pumpAndSettle();

      serverSuspension = null;
      await SuspensionGate.checkAgain();
      await tester.pumpAndSettle();
      expect(find.text('billing'), findsOneWidget);

      MagicRoute.back(fallback: '/');
      await tester.pumpAndSettle();
      expect(home, findsOneWidget);
      await finish(tester);
    });

    testWidgets('at home for an account that takes over on an open path', (
      tester,
    ) async {
      await bootAndMount(tester);
      MagicRoute.to('/inbox');
      await tester.pumpAndSettle();
      await suspend(tester);
      MagicRoute.push(MagicStarterConfig.billingRoute());
      await tester.pumpAndSettle();
      serverSuspension = null;
      await SuspensionGate.checkAgain();
      await tester.pumpAndSettle();
      expect(find.text('billing'), findsOneWidget);

      Auth.guard().setUser(account(id: 2));
      await tester.pumpAndSettle();

      expect(home, findsOneWidget);
      expect(find.text('inbox'), findsNothing);
      await finish(tester);
    });

    testWidgets('under an open path, which stays until it is left', (
      tester,
    ) async {
      await bootAndMount(tester);
      await suspend(tester);
      MagicRoute.push(MagicStarterConfig.billingRoute());
      await tester.pumpAndSettle();

      serverSuspension = null;
      await SuspensionGate.checkAgain();
      await tester.pumpAndSettle();
      expect(find.text('billing'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(home, findsOneWidget);
      expect(gate, findsNothing);
      await finish(tester);
    });

    for (final (String how, Future<void> Function(WidgetTester) leave)
        in <(String, Future<void> Function(WidgetTester))>[
          ('MagicRoute.back()', (_) async => MagicRoute.back(fallback: '/')),
          (
            'the system back',
            (tester) async => tester.binding.handlePopRoute(),
          ),
        ]) {
      testWidgets('on the held page when $how leaves the open path', (
        tester,
      ) async {
        await bootAndMount(tester);
        MagicRoute.to('/inbox', query: <String, String>{'tab': 'new'});
        await tester.pumpAndSettle();
        await suspend(tester);
        MagicRoute.push(MagicStarterConfig.billingRoute());
        await tester.pumpAndSettle();

        serverSuspension = null;
        await SuspensionGate.checkAgain();
        await tester.pumpAndSettle();
        expect(find.text('billing'), findsOneWidget);

        await leave(tester);
        await tester.pumpAndSettle();
        expect(MagicRouter.instance.currentLocation, '/inbox?tab=new');
        expect(tester.takeException(), isNull);
        await finish(tester);
      });
    }

    testWidgets('on the held page when the lift reloads the app over an open '
        'path', (tester) async {
      await boot();
      await tester.pumpWidget(
        MagicApplication(
          title: 'test',
          windTheme: WindThemeData(aliases: MagicStarterTokens.defaultAliases),
        ),
      );
      await tester.pumpAndSettle();
      MagicRoute.to('/inbox');
      await tester.pumpAndSettle();
      await suspend(tester);
      MagicRoute.push(MagicStarterConfig.billingRoute());
      await tester.pumpAndSettle();

      serverSuspension = null;
      await SuspensionGate.checkAgain();
      await tester.pumpAndSettle();

      expect(MagicRouter.instance.currentLocation, '/inbox');
      await finish(tester);
    });

    testWidgets('and its own address leads home', (tester) async {
      await bootAndMount(tester);
      MagicRoute.to('/inbox');
      await tester.pumpAndSettle();
      MagicRoute.to(MagicStarterConfig.suspendedRoute());
      await tester.pumpAndSettle();

      expect(home, findsOneWidget);
      await finish(tester);
    });

    testWidgets('at a path that needs encoding too', (tester) async {
      Config.set('magic_starter.routes.suspended', '/askıya alındı');
      await bootAndMount(tester);
      await suspend(tester);
      expectOnlyTheGate();

      serverSuspension = null;
      await SuspensionGate.checkAgain();
      await tester.pumpAndSettle();
      expect(home, findsOneWidget);
      await finish(tester);
    });

    testWidgets('on a sign-out, at the login page', (tester) async {
      await bootAndMount(tester);
      MagicRoute.to('/inbox');
      await tester.pumpAndSettle();
      await suspend(tester);

      await Auth.logout();
      await tester.pumpAndSettle();

      expect(SuspensionGate.isClosed, isFalse);
      expect(find.text('login'), findsOneWidget);
      expect(MagicRouter.instance.hasIntendedUrl, isFalse);

      // The next person does not land on the page of the one before.
      await Auth.login(<String, dynamic>{'token': 't'}, account(id: 2));
      MagicStarterAuthController.instance.navigateHome();
      await tester.pumpAndSettle();
      expect(home, findsOneWidget);
      await finish(tester);
    });

    testWidgets('on a sign-out from an open path, at the login page', (
      tester,
    ) async {
      await bootAndMount(tester);
      await suspend(tester);
      MagicRoute.push(MagicStarterConfig.billingRoute());
      await tester.pumpAndSettle();

      await Auth.logout();
      await tester.pumpAndSettle();

      expect(find.text('login'), findsOneWidget);
      expect(find.text('billing'), findsNothing);
      await finish(tester);
    });

    testWidgets('for another account that takes the session over', (
      tester,
    ) async {
      await bootAndMount(tester);
      await suspend(tester);

      Auth.guard().setUser(account(id: 2));
      await tester.pumpAndSettle();

      expect(SuspensionGate.isClosed, isFalse);
      expect(home, findsOneWidget);
      await finish(tester);
    });
  });

  group('checks again', () {
    testWidgets('on a resume, at most once a minute', (tester) async {
      await bootAndMount(tester);
      await suspend(tester);

      await resume(tester);
      await resume(tester);
      expect(reads, 1);
      expectOnlyTheGate();

      serverSuspension = null;
      await pass(tester, const Duration(minutes: 1));
      await resume(tester);
      expect(reads, 2);
      expect(home, findsOneWidget);

      await pass(tester, const Duration(minutes: 5));
      await resume(tester);
      expect(reads, 2, reason: 'an open gate asks nothing');
      await finish(tester);
    });

    testWidgets('once for two askers, and a failure moves nothing', (
      tester,
    ) async {
      await bootAndMount(tester);
      await suspend(tester);
      serverAnswers = false;

      final List<MagicStarterSuspensionCheck> answers = await Future.wait(
        <Future<MagicStarterSuspensionCheck>>[
          SuspensionGate.checkAgain(),
          SuspensionGate.checkAgain(),
        ],
      );

      expect(answers, <MagicStarterSuspensionCheck>[
        MagicStarterSuspensionCheck.failed,
        MagicStarterSuspensionCheck.failed,
      ]);
      expect(reads, 1);
      expectOnlyTheGate();
      await finish(tester);
    });

    testWidgets('when the end passes, far as it is', (tester) async {
      final DateTime end = noon.add(const Duration(days: 40));
      await bootAndMount(tester);
      await suspend(tester, until(end));

      for (int day = 0; day < 39; day++) {
        await pass(tester, const Duration(days: 1));
      }
      expect(reads, 0);
      expectOnlyTheGate();

      serverSuspension = null;
      await pass(tester, const Duration(days: 1));
      expect(reads, 1);
      expect(home, findsOneWidget);
      await finish(tester);
    });

    testWidgets('a minute later when the server had not reached the end, or '
        'did not answer', (tester) async {
      await bootAndMount(tester);
      await suspend(tester, until(noon.add(const Duration(hours: 1))));

      await pass(tester, const Duration(hours: 1));
      expect(reads, 1);
      expectOnlyTheGate();

      serverAnswers = false;
      await pass(tester, const Duration(minutes: 1));
      expect(reads, 2);
      expectOnlyTheGate();

      serverAnswers = true;
      serverSuspension = null;
      await pass(tester, const Duration(minutes: 1));
      expect(reads, 3);
      expect(home, findsOneWidget);
      await finish(tester);
    });
  });

  group('beside the required-update gate', () {
    void feed({int? minimum}) {
      Http.fake(
        (request) => Http.response(<String, dynamic>{
          'data': <Object>[],
          'meta': <String, dynamic>{
            'latest_build': <String, dynamic>{'ios': 15},
            'minimum_build': <String, dynamic>{'ios': minimum},
          },
        }),
      );
    }

    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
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
    });

    final Finder update = find.byType(MagicStarterRequiredUpdateView);

    testWidgets('the update wins, and this one shows once it opens', (
      tester,
    ) async {
      feed();
      await bootAndMount(tester);
      MagicRoute.to('/inbox');
      await tester.pumpAndSettle();
      await suspend(tester);
      expectOnlyTheGate();

      feed(minimum: 15);
      await pass(tester, const Duration(minutes: 15));
      await resume(tester);
      expect(update, findsOneWidget);
      expect(gate, findsNothing);

      MagicRoute.push(MagicStarterConfig.billingRoute());
      await tester.pumpAndSettle();
      expect(update, findsOneWidget);
      expect(find.text('billing'), findsNothing);

      // The update gate continues on the last link, so end on a closed page.
      MagicRoute.to('/inbox');
      await tester.pumpAndSettle();
      expect(update, findsOneWidget);

      feed();
      await pass(tester, const Duration(minutes: 15));
      await resume(tester);
      expect(update, findsNothing);
      expectOnlyTheGate();

      serverSuspension = null;
      await SuspensionGate.checkAgain();
      await tester.pumpAndSettle();
      expect(find.text('inbox'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('a suspension that comes and goes behind it shows nothing', (
      tester,
    ) async {
      feed(minimum: 15);
      await bootAndMount(tester);
      expect(update, findsOneWidget);

      await suspend(tester);
      expect(update, findsOneWidget);
      expect(gate, findsNothing);
      serverSuspension = null;
      await SuspensionGate.checkAgain();
      await tester.pumpAndSettle();
      expect(update, findsOneWidget);

      feed();
      await pass(tester, const Duration(minutes: 15));
      await resume(tester);
      expect(home, findsOneWidget);
      await finish(tester);
    });

    testWidgets('a lift behind it still continues on the held page', (
      tester,
    ) async {
      feed();
      await bootAndMount(tester);
      MagicRoute.to('/inbox');
      await tester.pumpAndSettle();
      await suspend(tester);
      feed(minimum: 15);
      await pass(tester, const Duration(minutes: 15));
      await resume(tester);
      expect(update, findsOneWidget);

      serverSuspension = null;
      await SuspensionGate.checkAgain();
      await tester.pumpAndSettle();
      expect(update, findsOneWidget);

      feed();
      await pass(tester, const Duration(minutes: 15));
      await resume(tester);
      expect(find.text('inbox'), findsOneWidget);
      await finish(tester);
    });
  });

  testWidgets('a check that finds it still closed does not remount the app, '
      'and a lift does', (tester) async {
    int mounts = 0;
    await boot();
    await tester.pumpWidget(
      MagicApplication(
        title: 'test',
        windTheme: WindThemeData(aliases: MagicStarterTokens.defaultAliases),
        builder: (_, child) =>
            _MountCounter(onMount: () => mounts++, child: child!),
      ),
    );
    await tester.pumpAndSettle();
    MagicRoute.to('/inbox');
    await tester.pumpAndSettle();
    await suspend(tester);

    await SuspensionGate.checkAgain();
    await tester.pumpAndSettle();
    expect(mounts, 1);
    expect(gate, findsOneWidget);

    serverSuspension = null;
    await SuspensionGate.checkAgain();
    await tester.pumpAndSettle();
    expect(mounts, 2);
    expect(find.text('inbox'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('with the feature off nothing is registered', (tester) async {
    Config.set('magic_starter.features.suspensions', false);
    await bootAndMount(tester);
    await suspend(tester);
    await Event.dispatch(AuthRestored(account(suspension: spam)));
    await resume(tester);

    expect(home, findsOneWidget);
    expect(SuspensionGate.isClosed, isFalse);
    expect(reads, 0);
    expect(
      MagicRouter.instance.allRoutes.map((route) => route.fullPath),
      isNot(contains(MagicStarterConfig.suspendedRoute())),
    );
    expect(Kernel.globalMiddleware, isEmpty);
    expect(MagicStarter.view.has(SuspensionGate.viewKey), isFalse);
    await finish(tester);
  });

  testWidgets('a registered view replaces the default and gets the facts', (
    tester,
  ) async {
    late MagicStarterSuspension received;
    await boot();
    MagicStarter.view.registerFor<MagicStarterSuspension>('account.suspended', (
      suspension,
    ) {
      received = suspension;

      return const Text('custom');
    });
    await mount(tester);
    await suspend(tester);

    expect(gate, findsNothing);
    expect(find.text('custom'), findsOneWidget);
    expect(received.reason, 'spam');

    serverSuspension = null;
    expect(await received.checkAgain(), MagicStarterSuspensionCheck.lifted);
    await tester.pumpAndSettle();
    expect(home, findsOneWidget);
    await finish(tester);
  });
}
