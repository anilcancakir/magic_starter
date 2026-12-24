import 'package:flutter_test/flutter_test.dart' hide EventDispatcher;
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const String gated = '/settings';
  const String notice = 'The sign-out on this device did not finish.';

  /// What the person reads when the next start will not know about it.
  const String noRetry = '$notice Sign in and sign out again to finish it.';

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

  /// Starts the app again, on a new guard. [heard] gets what an app's own
  /// `AuthLogout` listener learns, and [userEndpoint] is where the guard
  /// checks the stored token.
  Future<void> startAgain({List<bool>? heard, String? userEndpoint}) async {
    EventDispatcher.instance.clear();
    if (heard != null) Event.listen<AuthLogout>(() => _AsksOnLogout(heard));
    useGuard(
      BearerTokenGuard(
        refreshTokenKey: 'refresh_token',
        userEndpoint: userEndpoint,
        userFactory: MagicStarterAuthUser.fromMap,
      ),
    );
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
      expect(find.text(noRetry), findsOneWidget);
      expect(loggedFailures(), [
        contains('MagicVaultException'),
        contains('StateError'),
      ]);

      await letNoticeGo(tester);
    });
  });

  for (final bool canWrite in [true, false]) {
    testWidgets('without a cache a vault that takes a write: $canWrite decides '
        'what the person reads', (tester) async {
      Cache.unfake();
      await signIn();
      await pumpApp(tester);
      vault
        ..failing.add('auth_token')
        ..refusesWrites = !canWrite;

      await MagicStarterAuthController.instance.logout();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text(noRetry), canWrite ? findsNothing : findsOneWidget);
      expect(find.textContaining(notice), findsOneWidget);

      await letNoticeGo(tester);
    });
  }

  testWidgets('a guard that throws with its session still open signed nobody '
      'out', (tester) async {
    useGuard(_ThrowingLogoutGuard());
    await signIn();
    await pumpApp(tester);

    await expectLater(
      MagicStarterAuthController.instance.logout(),
      throwsStateError,
    );
    await tester.pumpAndSettle();

    expect(find.text('settings'), findsOneWidget);
    expect(find.textContaining(notice), findsNothing);
    expect(Cache.has('magic_starter.sign_out_unfinished'), isFalse);
  });

  group('after an unfinished sign-out in the same run', () {
    Future<void> leave(WidgetTester tester) async {
      await signIn();
      await pumpApp(tester);
      vault.failing.add('auth_token');
      await MagicStarterAuthController.instance.logout();
      await letNoticeGo(tester);
    }

    for (final bool isSaved in [true, false]) {
      testWidgets('a guest session opens, with the reminder saved: $isSaved', (
        tester,
      ) async {
        if (!isSaved) Magic.app.setInstance('cache', _RefusingCache());
        await leave(tester);
        final fake = Http.fake(
          (_) => Http.response({
            'data': {
              'token': 'guest-token',
              'user': {'id': 9, 'name': 'Guest', 'is_guest': true},
            },
          }, 200),
        );

        expect(
          await MagicStarterGuestAuthController.instance.openGuestSession(),
          isTrue,
        );

        fake.assertSent((request) => request.url == '/auth/guest');
        expect(Auth.id(), 9);
      });
    }

    testWidgets('a mailed link keeps the person signed out', (tester) async {
      await leave(tester);
      Http.fake(
        (_) => Http.response({
          'data': {'id': 1, 'name': 'Ada'},
        }, 200),
      );

      await MagicStarterAuthController.instance.doVerifyEmail(
        id: '1',
        hash: 'h',
        expires: '1',
        signature: 's',
      );
      await tester.pumpAndSettle();

      expect(MagicStarterAuthController.instance.isSuccess, isTrue);
      expect(Auth.check(), isFalse);
      expect(find.text('login'), findsOneWidget);
    });

    testWidgets('the next start finishes it for a deleted account too', (
      tester,
    ) async {
      await signIn();
      await pumpApp(tester);
      vault.failing.add('auth_token');
      Http.fake((_) => Http.response({'message': 'Deleted.'}, 202));

      expect(
        await MagicStarterProfileController.instance.doDeleteAccount(
          proof: {'password': 'x'},
        ),
        isTrue,
      );
      await letNoticeGo(tester);
      vault.failing.clear();
      await startAgain();

      expect(Auth.check(), isFalse);
      expect(await vault.get('auth_token'), isNull);
    });
  });

  testWidgets('an ordinary sign-out says nothing', (tester) async {
    await signIn();
    await pumpApp(tester);
    final List<bool> heard = [];
    Event.listen<AuthLogout>(() => _AsksOnLogout(heard));

    await MagicStarterAuthController.instance.logout();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('login'), findsOneWidget);
    expect(find.textContaining(notice), findsNothing);
    expect(loggedFailures(), isEmpty);
    expect(heard, [false]);
  });

  group('the next start', () {
    /// Signs out while the device's storage refuses.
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

    /// What a new process finds: the token and the reminder on the device,
    /// and nothing in memory, which signing in on a booted provider clears.
    Future<void> leaveOnDevice() async {
      await bootProvider();
      await signIn();
      await Cache.put('magic_starter.sign_out_unfinished', true);
    }

    for (final bool refusesAgain in [true, false]) {
      testWidgets('tells a listener that the person had signed out, with '
          'storage that refuses again: $refusesAgain', (tester) async {
        await leaveOnDevice();
        if (refusesAgain) vault.failing.add('auth_token');
        final List<bool> heard = [];

        await startAgain(heard: heard);

        expect(heard, [true]);
        expect(await MagicStarter.hasUnfinishedSignOut(), refusesAgain);
      });
    }

    for (final bool holdsUser in [true, false]) {
      testWidgets('tells it the same when the server refuses the revoked token '
          'first, with the user still cached: $holdsUser', (tester) async {
        await leaveOnDevice();
        if (!holdsUser) await vault.remove('auth_user');
        Http.fake((_) => Http.response({'message': 'Unauthenticated.'}, 401));
        final List<bool> heard = [];

        await startAgain(heard: heard, userEndpoint: '/user');
        await tester.pumpAndSettle();

        // Without a cached user the restore waits for the refusal, so the
        // guard's own logout comes before the starter's.
        if (!holdsUser) expect(heard, hasLength(2));
        expect(heard, isNotEmpty);
        expect(heard, everyElement(isTrue));
        expect(Auth.check(), isFalse);
      });
    }

    testWidgets('leaves a session the server refused to the listener', (
      tester,
    ) async {
      await bootProvider();
      await signIn();
      Http.fake((_) => Http.response({'message': 'Unauthenticated.'}, 401));
      final List<bool> heard = [];

      await startAgain(heard: heard, userEndpoint: '/user');
      await tester.pumpAndSettle();

      expect(Auth.check(), isFalse);
      expect(heard, [false]);
    });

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

    testWidgets('leaves that person alone at every start, without a cache and '
        'with a reminder that cannot be deleted', (tester) async {
      Cache.unfake();
      await bootProvider();
      vault.failing.add('magic_starter.sign_out_unfinished');
      await leaveUnfinished(tester);
      await signIn();

      for (int start = 1; start <= 3; start++) {
        await startAgain();

        expect(Auth.check(), isTrue, reason: 'start $start');
      }
    });
  });

  for (final bool canOverwrite in [true, false]) {
    testWidgets('a handoff over a guest whose sign-out did not finish claims '
        'nothing, with a record that can be overwritten: $canOverwrite', (
      tester,
    ) async {
      Config.set('magic_starter.features.guest_auth', true);
      final claimApi = FakeNetworkDriver();
      MagicStarterGuestClaim.instance = MagicStarterGuestClaim(
        driver: () => claimApi,
      );
      addTearDown(() => MagicStarterGuestClaim.instance = null);
      final handoff = MagicStarterHandoffController(
        driver: () => FakeNetworkDriver(
          stubs: (_) => Http.response({
            'data': {
              'token': 'handed-token',
              'user': {'id': 2, 'name': 'Bob', 'email': 'bob@example.com'},
            },
          }),
        ),
      );
      const record = [
        MagicStarterGuestClaim.tokenKey,
        MagicStarterGuestClaim.userKey,
      ];

      await bootProvider();
      await Auth.login({
        'token': 'guest-token',
      }, MagicStarterAuthUser.fromMap({'id': 9, 'is_guest': true}));
      expect(await vault.get(record.first), 'guest-token');
      await pumpApp(tester);
      Http.fake((_) => Http.response({'message': 'Down.'}, 500));
      vault.failing.addAll(['auth_token', ...record]);
      if (!canOverwrite) vault.readOnly.addAll(record);

      await handoff.handOff(code: 'code');
      await handoff.confirm();
      await letNoticeGo(tester);

      expect(Auth.id(), 2);
      claimApi.assertNothingSent();

      if (canOverwrite) {
        await startAgain();
        await Event.dispatch(AuthRestored(Auth.user()!, changed: false));
        await tester.pumpAndSettle();
        expect(Auth.id(), 2);
        claimApi.assertNothingSent();
      }
    });
  }
}

/// An app's listener for the end of a session, which asks whose end it is.
class _AsksOnLogout extends MagicListener<AuthLogout> {
  _AsksOnLogout(this.heard);

  final List<bool> heard;

  @override
  Future<void> handle(AuthLogout event) async =>
      heard.add(await MagicStarter.hasUnfinishedSignOut());
}

/// Storage that refuses to delete the keys in [failing].
class _RefusingVault extends FakeVaultService {
  final Set<String> failing = {};

  /// Keys that take no write.
  final Set<String> readOnly = {};

  bool refusesWrites = false;

  @override
  Future<void> put(String key, String value) async {
    if (refusesWrites || readOnly.contains(key)) {
      throw MagicVaultException('the keychain is locked');
    }

    return super.put(key, value);
  }

  @override
  Future<void> remove(String key) async {
    if (failing.contains(key)) {
      throw MagicVaultException('the keychain is locked');
    }

    return super.remove(key);
  }
}

/// A host's guard whose logout throws before it ends the session.
class _ThrowingLogoutGuard extends BearerTokenGuard {
  _ThrowingLogoutGuard() : super(userFactory: MagicStarterAuthUser.fromMap);

  @override
  Future<void> logout() async => throw StateError('no network');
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
