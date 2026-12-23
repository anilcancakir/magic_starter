import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

class _ShippedCatalogueLoader implements TranslationLoader {
  const _ShippedCatalogueLoader();

  @override
  Future<Map<String, dynamic>> load(Locale _) async {
    final stub = jsonDecode(
      File('assets/stubs/install/en.stub').readAsStringSync(),
    ) as Map<String, dynamic>;
    final social = stub['social'] as Map<String, dynamic>;

    return {
      for (final entry in social.entries) 'social.${entry.key}': entry.value,
    };
  }
}

class _FakeGuard implements Guard {
  _FakeGuard(this._user);

  final Authenticatable _user;
  bool restoreCalled = false;

  @override
  dynamic id() => _user.authIdentifier;

  @override
  T? user<T extends Model>() => _user as T?;

  @override
  bool check() => true;

  @override
  bool get guest => false;

  @override
  Future<void> restore() async => restoreCalled = true;

  @override
  ValueNotifier<int> get stateNotifier => ValueNotifier(0);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSocialAuth implements MagicStarterSocialAuth {
  final List<String> confirmCalls = [];

  @override
  List<String> providers() => const ['google'];

  @override
  String label(String provider) => 'Google';

  @override
  Widget icon(String provider) => const SizedBox.square(dimension: 16);

  @override
  Future<String> confirm(String provider) async {
    confirmCalls.add(provider);

    return 'tok-${confirmCalls.length}';
  }

  @override
  Future<Map<String, dynamic>> signIn(String provider) =>
      throw UnimplementedError();

  @override
  Future<Future<Map<String, dynamic>> Function()> beginConnect(
    String provider,
    Map<String, String> proof,
  ) => throw UnimplementedError();

  @override
  Future<void> signOut() async {}
}

/// Records each request body and answers from a queue.
class _MockNetworkDriver implements NetworkDriver {
  final List<dynamic> bodies = [];
  final List<MagicResponse> queue = [];

  @override
  Future<MagicResponse> post(
    String url, {
    dynamic data,
    Map<String, String>? headers,
  }) async {
    bodies.add(data);

    return queue.isEmpty
        ? MagicResponse(data: {}, statusCode: 200)
        : queue.removeAt(0);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _stepUpRefusal() => {
  'message': 'Please confirm your identity to continue.',
  'code': 'step_up_required',
  'accepts': ['confirmation_token'],
};

void main() {
  late _FakeSocialAuth bridge;
  late _MockNetworkDriver driver;
  late MagicStarterProfileController controller;
  Map<String, String>? proof;
  var finished = false;

  void signInAs(Map<String, dynamic> attributes) {
    Auth.manager.forgetGuards();
    Auth.manager.extend(
      'fake',
      (_) => _FakeGuard(MagicStarterAuthUser.fromMap({'id': 1, ...attributes})),
    );
    Config.set('auth.defaults.guard', 'fake');
    Config.set('auth.guards', {
      'fake': {'driver': 'fake'},
    });
  }

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    Magic.singleton('log', () => LogManager());
    Magic.singleton('auth', () => AuthManager());
    driver = _MockNetworkDriver();
    Magic.singleton('network', () => driver);
    setUpMagicStarterForTests();
    Config.set('magic_starter.features.sessions', true);
    bridge = _FakeSocialAuth();
    MagicStarter.useSocialAuth(bridge);
    controller = MagicStarterProfileController();
    proof = null;
    finished = false;
    Translator.instance.setLoader(const _ShippedCatalogueLoader());
    await Translator.instance.setLocale(const Locale('en'));
  });

  tearDown(() {
    controller.dispose();
    Auth.manager.forgetGuards();
  });

  Future<void> mount(
    WidgetTester tester,
    Future<Map<String, String>?> Function(BuildContext context) run,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            WindTheme(data: WindThemeData(), child: child!),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                proof = await run(context);
                finished = true;
              },
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
  }

  final providerRow = find.descendant(
    of: find.byType(MagicStarterStepUpDialog),
    matching: find.byType(MSButton),
  );

  group('confirmIdentity', () {
    testWidgets('a user with a password is asked for it and sends {password}', (
      tester,
    ) async {
      signInAs({'has_password': true});

      await mount(tester, (context) => confirmIdentity(context));

      expect(find.byType(MagicStarterPasswordConfirmDialog), findsOneWidget);
      expect(find.byType(MagicStarterStepUpDialog), findsNothing);

      await tester.enterText(find.byType(EditableText), 'secret-123');
      await tester.tap(find.text('common.confirm'));
      await tester.pumpAndSettle();

      expect(proof, equals({'password': 'secret-123'}));
    });

    testWidgets('an account that predates has_password is a password user', (
      tester,
    ) async {
      signInAs({});

      await mount(tester, (context) => confirmIdentity(context));

      expect(find.byType(MagicStarterPasswordConfirmDialog), findsOneWidget);
    });

    testWidgets('a guest sends no proof and sees no dialog', (tester) async {
      signInAs({'has_password': false, 'is_guest': true});

      await mount(tester, (context) => confirmIdentity(context));

      expect(find.byType(MagicStarterPasswordConfirmDialog), findsNothing);
      expect(find.byType(MagicStarterStepUpDialog), findsNothing);
      expect(finished, isTrue);
      expect(proof, equals(<String, String>{}));
    });

    testWidgets('a password-less 2FA user sends {code}', (tester) async {
      signInAs({'has_password': false, 'two_factor_enabled': true});

      await mount(tester, (context) => confirmIdentity(context));
      await tester.enterText(find.byType(EditableText), '654321');
      await tester.tap(find.text('common.confirm'));
      await tester.pumpAndSettle();

      expect(proof, equals({'code': '654321'}));
    });

    testWidgets('a password-less user with Google sends the bridge token', (
      tester,
    ) async {
      signInAs({
        'has_password': false,
        'social_accounts': [
          {'provider': 'google', 'revoked_at': null},
        ],
      });

      await mount(tester, (context) => confirmIdentity(context));
      await tester.tap(providerRow);
      await tester.pumpAndSettle();

      expect(bridge.confirmCalls, ['google']);
      expect(proof, equals({'confirmation_token': 'tok-1'}));
    });

    testWidgets('cancelling the dialog answers null', (tester) async {
      signInAs({'has_password': true});

      await mount(tester, (context) => confirmIdentity(context));
      await tester.tap(find.text('common.cancel'));
      await tester.pumpAndSettle();

      expect(finished, isTrue);
      expect(proof, isNull);
    });
  });

  group('confirmAndRun', () {
    testWidgets('a password user posts {password} through the action', (
      tester,
    ) async {
      signInAs({'has_password': true});
      driver.queue.add(MagicResponse(data: {}, statusCode: 200));
      var ok = false;

      await mount(tester, (context) async {
        ok = await confirmAndRun(
          context,
          controller,
          action: (proof) => controller.doRevokeOtherSessions(proof: proof),
        );

        return null;
      });
      await tester.enterText(find.byType(EditableText), 'secret-123');
      await tester.tap(find.text('common.confirm'));
      await tester.pumpAndSettle();

      expect(ok, isTrue);
      expect(
        driver.bodies.single,
        equals({'_method': 'DELETE', 'password': 'secret-123'}),
      );
    });

    testWidgets('a guest runs the action with no proof and no dialog', (
      tester,
    ) async {
      signInAs({'has_password': false, 'is_guest': true});
      var ok = false;

      await mount(tester, (context) async {
        ok = await confirmAndRun(
          context,
          controller,
          action: (proof) => controller.doRevokeOtherSessions(proof: proof),
        );

        return null;
      });

      expect(ok, isTrue);
      expect(find.byType(MagicStarterStepUpDialog), findsNothing);
      expect(driver.bodies.single, equals({'_method': 'DELETE'}));
    });

    testWidgets('after step_up_required the second attempt mints a new token', (
      tester,
    ) async {
      signInAs({
        'has_password': false,
        'two_factor_enabled': true,
        'social_accounts': [
          {'provider': 'google', 'revoked_at': null},
        ],
      });
      driver.queue
        ..add(MagicResponse(data: _stepUpRefusal(), statusCode: 422))
        ..add(MagicResponse(data: {}, statusCode: 200));
      var ok = false;

      await mount(tester, (context) async {
        ok = await confirmAndRun(
          context,
          controller,
          action: (proof) => controller.doRevokeOtherSessions(proof: proof),
        );

        return null;
      });
      expect(find.byType(WFormInput), findsOneWidget);

      await tester.tap(providerRow);
      await tester.pumpAndSettle();

      // The refusal stays inline, and the code field is gone: the server only
      // takes a confirmation token.
      expect(ok, isFalse);
      expect(find.byType(MagicStarterStepUpDialog), findsOneWidget);
      expect(find.text(trans('social.step_up_required')), findsWidgets);
      expect(find.byType(WFormInput), findsNothing);

      await tester.tap(providerRow);
      await tester.pumpAndSettle();

      expect(ok, isTrue);
      expect(bridge.confirmCalls, ['google', 'google']);
      expect(driver.bodies, [
        {'_method': 'DELETE', 'confirmation_token': 'tok-1'},
        {'_method': 'DELETE', 'confirmation_token': 'tok-2'},
      ]);
    });

    testWidgets('a wrong password shows inline and the retry sends a new one', (
      tester,
    ) async {
      signInAs({'has_password': true});
      driver.queue
        ..add(
          MagicResponse(
            data: {
              'message': 'Incorrect password',
              'errors': {
                'password': ['The password is incorrect.'],
              },
            },
            statusCode: 422,
          ),
        )
        ..add(MagicResponse(data: {}, statusCode: 200));
      var ok = false;

      await mount(tester, (context) async {
        ok = await confirmAndRun(
          context,
          controller,
          action: (proof) => controller.doRevokeOtherSessions(proof: proof),
        );

        return null;
      });
      await tester.enterText(find.byType(EditableText), 'wrong');
      await tester.tap(find.text('common.confirm'));
      await tester.pumpAndSettle();

      expect(ok, isFalse);
      expect(find.byType(MagicStarterPasswordConfirmDialog), findsOneWidget);

      await tester.enterText(find.byType(EditableText), 'right');
      await tester.tap(find.text('common.confirm'));
      await tester.pumpAndSettle();

      expect(ok, isTrue);
      expect(driver.bodies, [
        {'_method': 'DELETE', 'password': 'wrong'},
        {'_method': 'DELETE', 'password': 'right'},
      ]);
    });

    group('announces what the page does not draw', () {
      /// Runs a refused call from a page that draws nothing of it.
      Future<void> refuse(
        WidgetTester tester,
        MagicResponse answer, {
        bool guest = true,
        Set<String>? drawnFields,
        Future<bool> Function(Map<String, String> proof)? action,
        ValueNotifier<bool>? left,
      }) async {
        signInAs({'has_password': !guest, 'is_guest': guest});
        driver.queue.add(answer);

        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: MagicRouter.instance.navigatorKey,
            builder: (context, child) =>
                WindTheme(data: WindThemeData(), child: child!),
            home: ListenableBuilder(
              listenable: Listenable.merge([left]),
              builder: (context, page) =>
                  left?.value ?? false ? const Text('next page') : page!,
              child: Builder(
                builder: (context) => TextButton(
                  onPressed: () => confirmAndRun(
                    context,
                    controller,
                    drawnFields: drawnFields,
                    action:
                        action ??
                        (proof) =>
                            controller.doRevokeOtherSessions(proof: proof),
                  ),
                  child: const Text('go'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('go'));
        await tester.pump();
        await tester.pump();
      }

      MagicResponse switchedOff(String reason) => MagicResponse(
        data: {'code': 'feature_switched_off', 'message': reason},
        statusCode: 503,
      );

      for (final (String host, int? configured, String reason, int still)
          in <(String, int?, String, int)>[
            ('no configured duration', null, 'Back at noon.', 1500),
            ('no configured duration, longer', null, 'word ' * 24, 6500),
            ('6000 configured', 6000, 'Back at noon.', 5500),
          ]) {
        testWidgets('a short reason is a toast that lasts: $host', (
          tester,
        ) async {
          Config.set('view.toast.duration', configured);

          await refuse(tester, switchedOff(reason));

          await tester.pump(Duration(milliseconds: still));
          expect(find.text(reason), findsOneWidget);
          expect(find.byType(MSDialog), findsNothing);

          await tester.pump(const Duration(seconds: 1));
          await tester.pumpAndSettle();
          expect(find.text(reason), findsNothing);
        });
      }

      for (final (String shape, String reason) in <(String, String)>[
        ('500 characters', 'word ' * 100),
        ('20 line breaks', 'line\n' * 20),
      ]) {
        testWidgets('a reason of $shape waits in a dialog that can be read to '
            'its end on a phone', (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(375, 667);
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearAllTestValues);

          await refuse(tester, switchedOff(reason), guest: false);
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(EditableText), 'secret-123');
          await tester.tap(find.text('common.confirm'));
          await tester.pumpAndSettle(const Duration(seconds: 20));

          expect(tester.takeException(), isNull);
          expect(find.byType(MagicStarterPasswordConfirmDialog), findsNothing);
          final Finder text = find.text(reason);
          final Finder close = find.text('common.done');
          expect(tester.getRect(text).top, greaterThanOrEqualTo(0));

          await tester.dragFrom(
            tester.getTopLeft(text) + const Offset(20, 60),
            const Offset(0, -3000),
          );
          await tester.pumpAndSettle();
          expect(
            tester.getRect(text).bottom,
            lessThanOrEqualTo(tester.getRect(close).top),
          );

          await tester.tap(close);
          await tester.pumpAndSettle();
          expect(text, findsNothing);
        });
      }

      for (final (bool guest, bool long) in <(bool, bool)>[
        (true, true),
        (false, true),
        (true, false),
        (false, false),
      ]) {
        testWidgets('a refusal that finds its page closed is '
            '${long ? 'not a dialog over the next one' : 'still a toast'} '
            '(${guest ? 'guest' : 'password'})', (tester) async {
          final String reason = long ? 'word ' * 100 : 'Switched off.';
          final Completer<void> answered = Completer<void>();
          final ValueNotifier<bool> left = ValueNotifier<bool>(false);
          addTearDown(left.dispose);

          await refuse(
            tester,
            switchedOff(reason),
            guest: guest,
            left: left,
            action: (proof) async {
              await answered.future;

              return controller.doRevokeOtherSessions(proof: proof);
            },
          );
          if (!guest) {
            await tester.pumpAndSettle();
            await tester.enterText(find.byType(EditableText), 'secret-123');
            await tester.tap(find.text('common.confirm'));
            await tester.pump();
          }
          // As a shell does: the page goes, a dialog over it stays.
          left.value = true;
          await tester.pump();
          answered.complete();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));

          expect(find.text('next page'), findsOneWidget);
          expect(find.text(reason), long ? findsNothing : findsOneWidget);
          await tester.pumpAndSettle(const Duration(seconds: 10));
        });
      }

      testWidgets('a refusal with a way out waits in a dialog too', (
        tester,
      ) async {
        Config.set(
          'magic_starter.account.deletion_url',
          'https://example.com/account/delete',
        );
        addTearDown(
          () => Config.set('magic_starter.account.deletion_url', null),
        );
        final String reason = 'word ' * 36;

        await refuse(
          tester,
          MagicResponse(
            data: {
              'code': 'team_has_active_subscription',
              'team_ids': ['t1'],
              'team_providers': {'t1': 'stripe'},
            },
            statusCode: 422,
          ),
          action: (proof) async {
            final bool deleted = await controller.doDeleteAccount(proof: proof);
            controller.setError(reason);

            return deleted;
          },
        );
        await tester.pumpAndSettle(const Duration(seconds: 20));

        expect(controller.refusalAction, isNotNull);
        expect(find.text(reason), findsOneWidget);
        await tester.tap(find.text('common.done'));
        await tester.pumpAndSettle();
      });

      testWidgets('a refusal that ended the session is not announced', (
        tester,
      ) async {
        await refuse(
          tester,
          switchedOff('Back at noon.'),
          action: (proof) async {
            final bool done = await controller.doRevokeOtherSessions(
              proof: proof,
            );
            signInAs({'id': 9});

            return done;
          },
        );
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.text('Back at noon.'), findsNothing);
        await tester.pumpAndSettle(const Duration(seconds: 3));
      });

      testWidgets('a blank message is never an empty toast', (tester) async {
        await refuse(
          tester,
          MagicResponse(
            data: {
              'errors': {
                'device': [''],
              },
            },
            statusCode: 409,
          ),
        );
        await tester.pump(const Duration(milliseconds: 500));

        expect(find.text('common.error_occurred'), findsOneWidget);
        await tester.pumpAndSettle(const Duration(seconds: 3));
      });

      testWidgets('an error on a field the page draws is not said twice', (
        tester,
      ) async {
        final refusal = MagicResponse(
          data: {
            'message': 'Too short.',
            'errors': {
              'name': ['Too short.'],
            },
          },
          statusCode: 422,
        );

        await refuse(tester, refusal, drawnFields: {'name'});
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Too short.'), findsNothing);

        await refuse(tester, refusal, drawnFields: {});
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Too short.'), findsOneWidget);
        await tester.pumpAndSettle(const Duration(seconds: 3));
      });
    });

    testWidgets('a refusal no new proof can fix closes and keeps its error', (
      tester,
    ) async {
      signInAs({'has_password': true});
      driver.queue.add(
        MagicResponse(
          data: {'message': 'Owns teams', 'code': 'owns_shared_teams'},
          statusCode: 422,
        ),
      );
      var ok = true;

      await mount(tester, (context) async {
        ok = await confirmAndRun(
          context,
          controller,
          action: (proof) => controller.doDeleteAccount(proof: proof),
        );

        return null;
      });
      await tester.enterText(find.byType(EditableText), 'secret-123');
      await tester.tap(find.text('common.confirm'));
      await tester.pumpAndSettle();

      expect(ok, isFalse);
      expect(find.byType(MagicStarterPasswordConfirmDialog), findsNothing);
      expect(controller.rxStatus.message, trans('social.owns_shared_teams'));
      expect(driver.bodies, hasLength(1));
    });

    testWidgets('a 422 on the new password closes and keeps the field error', (
      tester,
    ) async {
      signInAs({'has_password': false, 'two_factor_enabled': true});
      driver.queue.add(
        MagicResponse(
          data: {
            'message': 'The password is too short.',
            'errors': {
              'password': ['The password must be at least 8 characters.'],
            },
          },
          statusCode: 422,
        ),
      );
      var ok = true;

      await mount(tester, (context) async {
        ok = await confirmAndRun(
          context,
          controller,
          action: (proof) => controller.doSetPassword(
            password: 'short',
            passwordConfirmation: 'short',
            proof: proof,
          ),
        );

        return null;
      });
      await tester.enterText(find.byType(EditableText), '654321');
      await tester.tap(find.text('common.confirm'));
      await tester.pumpAndSettle();

      expect(ok, isFalse);
      expect(find.byType(MagicStarterStepUpDialog), findsNothing);
      expect(
        controller.getError('password'),
        'The password must be at least 8 characters.',
      );
      expect(driver.bodies, hasLength(1));
    });
  });
}
