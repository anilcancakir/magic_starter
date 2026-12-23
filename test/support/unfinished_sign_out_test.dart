import 'package:flutter_test/flutter_test.dart' hide EventDispatcher;
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const String gated = '/settings';
  const String notice = 'The sign-out on this device did not finish.';

  late FakeLogManager log;
  late _RefusingVault vault;

  /// What this feature logged, which names the exception type and nothing the
  /// exception carries.
  Iterable<String> loggedFailures() => log.entries
      .where((entry) => entry.level == 'error')
      .map((entry) => entry.message)
      .where((message) => message.contains('sign-out'));

  /// Makes [guard] the app's guard, as a fresh start would build it.
  void useGuard(Guard guard) {
    Magic.singleton('auth', () => AuthManager());
    Auth.manager.forgetGuards();
    Auth.manager.extend('mock', (_) => guard);
    Config.set('auth.defaults.guard', 'mock');
    Config.set('auth.guards', {
      'mock': {'driver': 'mock'},
    });
  }

  BearerTokenGuard storageGuard() => BearerTokenGuard(
    refreshTokenKey: 'refresh_token',
    userFactory: MagicStarterAuthUser.fromMap,
  );

  Future<void> signIn() => Auth.login({
    'token': 'account-token',
    'refresh_token': 'account-refresh',
  }, MagicStarterAuthUser.fromMap({'id': 1, 'name': 'Ada'}));

  Future<void> bootProvider() async {
    final provider = MagicStarterServiceProvider(MagicApp.instance);
    provider.register();
    await provider.boot();
  }

  /// Starts the app again: a new guard restores what the device still holds,
  /// then the starter's provider boots.
  Future<void> startAgain() async {
    EventDispatcher.instance.clear();
    useGuard(storageGuard());
    await Auth.restore();
    await bootProvider();
  }

  setUp(() {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    log = Log.fake();
    Cache.fake();
    vault = _RefusingVault();
    Magic.singleton('vault', () => vault);
    Magic.singleton('magic_starter', () => MagicStarterManager());
    Config.set('magic_starter.features.notifications', false);
    Kernel.registerAll({
      'auth': () => EnsureAuthenticated(),
      'guest': () => RedirectIfAuthenticated(),
    });
    Http.fake();
    useGuard(storageGuard());
  });

  tearDown(() {
    EventDispatcher.instance.clear();
    Kernel.flush();
    Auth.manager.forgetGuards();
    Http.unfake();
    Cache.unfake();
    Log.unfake();
    MagicRouter.reset();
  });

  /// Mounts a router on a page only a signed-in person may open.
  Future<void> pumpApp(WidgetTester tester) async {
    MagicRoute.page('/', () => const Text('home'));
    MagicRoute.group(
      middleware: ['guest'],
      routes: () => MagicRoute.page(
        MagicStarterConfig.loginRoute(),
        () => const Text('login'),
      ),
    );
    MagicRoute.group(
      middleware: ['auth'],
      routes: () => MagicRoute.page(gated, () => const Text('settings')),
    );
    MagicRouter.instance.setInitialLocation(gated);

    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: MagicRouter.instance.routerConfig,
        builder: (context, child) =>
            WindTheme(data: WindThemeData(), child: child!),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('settings'), findsOneWidget);
  }

  /// Lets the notice run its time, so no timer outlives the test.
  Future<void> letNoticeGo(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  }

  group('a sign-out whose storage throws', () {
    testWidgets('lands on the sign-in page and says so', (tester) async {
      await signIn();
      await pumpApp(tester);
      vault.failing.add('auth_token');

      await MagicStarterAuthController.instance.logout();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(MagicRouter.instance.currentPath, MagicStarterConfig.loginRoute());
      expect(find.text('login'), findsOneWidget);
      expect(find.textContaining(notice), findsOneWidget);
      expect(loggedFailures(), [contains('MagicVaultException')]);
      expect(loggedFailures().single, isNot(contains('keychain')));

      await letNoticeGo(tester);
    });

    testWidgets('says so in the app\'s own words when it has them', (
      tester,
    ) async {
      addTearDown(Translator.reset);
      Translator.instance.setLoader(
        const _Catalogue({'auth.logout_unfinished': 'Çıkış tamamlanmadı.'}),
      );
      await Translator.instance.setLocale(const Locale('tr'));
      await signIn();
      await pumpApp(tester);
      vault.failing.add('auth_token');

      await MagicStarterAuthController.instance.logout();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Çıkış tamamlanmadı.'), findsOneWidget);

      await letNoticeGo(tester);
    });

    testWidgets('does the same behind an app\'s own onLogout', (tester) async {
      MagicStarter.useLogout(() async {
        await Auth.logout();
        MagicRoute.to(MagicStarterConfig.loginRoute());
      });
      await signIn();
      await pumpApp(tester);
      vault.failing.add('auth_token');

      await MagicStarter.signOut();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('login'), findsOneWidget);
      expect(find.textContaining(notice), findsOneWidget);
      expect(loggedFailures(), [contains('MagicVaultException')]);

      await letNoticeGo(tester);
    });

    testWidgets('leaves the error of an onLogout that signed nobody out to its '
        'caller', (tester) async {
      MagicStarter.useLogout(() async => throw StateError('no network'));
      await signIn();
      await pumpApp(tester);

      await expectLater(MagicStarter.signOut(), throwsStateError);
      await tester.pumpAndSettle();

      expect(Auth.check(), isTrue);
      expect(find.text('settings'), findsOneWidget);
      expect(find.textContaining(notice), findsNothing);
      await startAgain();
      expect(await vault.get('auth_token'), 'account-token');
    });

    testWidgets('leaves an onLogout error that is not the storage\'s to its '
        'caller', (tester) async {
      MagicStarter.useLogout(() async {
        await Auth.logout();
        throw StateError('no network');
      });
      await signIn();
      await pumpApp(tester);

      await expectLater(MagicStarter.signOut(), throwsStateError);
      await tester.pumpAndSettle();

      expect(Auth.check(), isFalse);
      expect(find.textContaining(notice), findsNothing);

      // No reminder, so a session that begins later is left alone.
      await vault.put('auth_token', 'account-token');
      await startAgain();
      expect(await vault.get('auth_token'), 'account-token');
    });

    testWidgets('still lands when the reminder cannot be written either', (
      tester,
    ) async {
      Magic.app.setInstance('cache', _RefusingCache());
      await signIn();
      await pumpApp(tester);
      vault.failing.add('auth_token');

      await MagicStarterAuthController.instance.logout();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('login'), findsOneWidget);
      expect(find.textContaining(notice), findsOneWidget);
      expect(loggedFailures(), [
        contains('MagicVaultException'),
        contains('StateError'),
      ]);

      await letNoticeGo(tester);
    });
  });

  testWidgets('an ordinary sign-out says nothing', (tester) async {
    await signIn();
    await pumpApp(tester);

    await MagicStarterAuthController.instance.logout();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('login'), findsOneWidget);
    expect(find.textContaining(notice), findsNothing);
    expect(loggedFailures(), isEmpty);
  });

  group('the next start', () {
    /// Leaves a token behind the way a locked keychain does.
    Future<void> leaveUnfinished(WidgetTester tester) async {
      await signIn();
      await pumpApp(tester);
      vault.failing.add('auth_token');
      await MagicStarterAuthController.instance.logout();
      await letNoticeGo(tester);
      expect(await vault.get('auth_token'), 'account-token');
    }

    for (final bool hasCache in [true, false]) {
      testWidgets('finishes the sign-out, with a cache: $hasCache', (
        tester,
      ) async {
        if (!hasCache) Cache.unfake();
        await leaveUnfinished(tester);
        vault.failing.clear();

        await startAgain();

        expect(Auth.check(), isFalse);
        expect(await vault.get('auth_token'), isNull);

        // It is done once: a session that begins later is left alone.
        await vault.put('auth_token', 'account-token');
        await startAgain();
        expect(await vault.get('auth_token'), 'account-token');
      });
    }

    testWidgets('signs out in memory and tries once more when storage still '
        'refuses', (tester) async {
      await leaveUnfinished(tester);

      await startAgain();
      expect(Auth.check(), isFalse);
      expect(await vault.get('auth_token'), 'account-token');

      vault.failing.clear();
      await startAgain();
      expect(await vault.get('auth_token'), isNull);
    });

    testWidgets('leaves a person alone who signed in again since', (
      tester,
    ) async {
      await bootProvider();
      await leaveUnfinished(tester);
      vault.failing.clear();
      await signIn();

      await startAgain();

      expect(await vault.get('auth_token'), 'account-token');
    });
  });
}

/// Storage that refuses to delete the keys in [failing].
class _RefusingVault extends FakeVaultService {
  final Set<String> failing = {};

  @override
  Future<void> remove(String key) async {
    if (failing.contains(key)) {
      throw MagicVaultException('the keychain is locked');
    }

    return super.remove(key);
  }
}

/// A cache on a disk that takes no more writes.
class _RefusingCache extends FakeCacheManager {
  @override
  Future<void> put(String key, dynamic value, {Duration? ttl}) async {
    throw StateError('The disk is full.');
  }
}

/// Serves [lines] as the app's catalogue for any locale.
class _Catalogue implements TranslationLoader {
  const _Catalogue(this.lines);

  final Map<String, dynamic> lines;

  @override
  Future<Map<String, dynamic>> load(Locale _) async => lines;
}
