import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

/// The package's shipped social and one-time-code copy, so the asserted copy is the copy a host
/// installs.
class _ShippedCatalogueLoader implements TranslationLoader {
  const _ShippedCatalogueLoader();

  @override
  Future<Map<String, dynamic>> load(Locale _) async {
    final stub = jsonDecode(
      File('assets/stubs/install/en.stub').readAsStringSync(),
    ) as Map<String, dynamic>;
    final social = stub['social'] as Map<String, dynamic>;
    final otp =
        (stub['magic_starter'] as Map<String, dynamic>)['otp']
            as Map<String, dynamic>;

    return {
      for (final entry in social.entries) 'social.${entry.key}': entry.value,
      for (final entry in otp.entries)
        'magic_starter.otp.${entry.key}': entry.value,
    };
  }
}

/// A guard serving one fixed user, which is all the dialog reads.
class _FakeGuard implements Guard {
  _FakeGuard(this._user);

  final Authenticatable _user;

  @override
  T? user<T extends Model>() => _user as T?;

  @override
  bool check() => true;

  @override
  bool get guest => false;

  @override
  ValueNotifier<int> get stateNotifier => ValueNotifier(0);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A bridge whose `confirm` answers a numbered token per call and records
/// every call, so a test can tell a reused token from a fresh one.
class _FakeSocialAuth implements MagicStarterSocialAuth {
  final List<String> confirmCalls = [];
  Object? confirmFailure;

  /// When set, `confirm` stays pending until the test completes it.
  Completer<String>? confirmGate;

  @override
  List<String> providers() => const ['google', 'github'];

  @override
  String label(String provider) => provider == 'google' ? 'Google' : 'GitHub';

  @override
  Widget icon(String provider) => const SizedBox.square(dimension: 16);

  @override
  Future<String> confirm(String provider) async {
    confirmCalls.add(provider);
    final failure = confirmFailure;
    if (failure != null) throw failure;
    if (confirmGate != null) return confirmGate!.future;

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

MagicStarterAuthUser _user({
  bool twoFactor = false,
  List<Map<String, dynamic>> accounts = const [],
  String? codeChannel,
}) {
  return MagicStarterAuthUser.fromMap({
    'id': 1,
    'has_password': false,
    'two_factor_enabled': twoFactor,
    'social_accounts': accounts,
    'name': 'Ada',
    'email': 'a@example.com',
    'phone': '+905301234567',
    'identity_code_channel': codeChannel,
  });
}

Map<String, dynamic> _google({String? revokedAt}) => {
  'provider': 'google',
  'email_at_link': 'a@example.com',
  'created_at': '2026-01-01T00:00:00Z',
  'revoked_at': revokedAt,
};

void main() {
  late _FakeSocialAuth bridge;
  Map<String, String>? result;
  var closed = false;

  void signInAs(MagicStarterAuthUser user) {
    Auth.manager.forgetGuards();
    Auth.manager.extend('fake', (_) => _FakeGuard(user));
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
    setUpMagicStarterForTests();
    bridge = _FakeSocialAuth();
    MagicStarter.useSocialAuth(bridge);
    result = null;
    closed = false;
    Translator.instance.setLoader(const _ShippedCatalogueLoader());
    await Translator.instance.setLocale(const Locale('en'));
  });

  Future<void> open(
    WidgetTester tester, {
    ValueListenable<List<String>?>? accepts,
    Future<String?> Function(Map<String, String> proof)? onProof,
    Size size = const Size(1200, 900),
  }) async {
    tester.view.physicalSize = size;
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
                result = await MagicStarterStepUpDialog.show(
                  context,
                  accepts: accepts,
                  onProof: onProof,
                );
                closed = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  final providerRows = find.descendant(
    of: find.byType(MagicStarterStepUpDialog),
    matching: find.byType(MSButton),
  );

  group('MagicStarterStepUpDialog', () {
    testWidgets(
      'offers nothing but the sentence with no 2FA and no linked account',
      (tester) async {
        signInAs(_user());

        await open(tester);

        expect(find.text(trans('social.step_up_required')), findsOneWidget);
        expect(find.byType(WFormInput), findsNothing);
        expect(providerRows, findsNothing);
      },
    );

    testWidgets('asks for a code when 2FA is enabled and returns it', (
      tester,
    ) async {
      signInAs(_user(twoFactor: true));

      await open(tester);
      await tester.enterText(find.byType(EditableText), '123456');
      await tester.tap(find.text('common.confirm'));
      await tester.pumpAndSettle();

      expect(closed, isTrue);
      expect(result, equals({'code': '123456'}));
    });

    testWidgets('lists one row per active linked account, not a revoked one', (
      tester,
    ) async {
      signInAs(
        _user(
          accounts: [
            _google(),
            {..._google(), 'provider': 'github', 'revoked_at': '2026-02-01'},
          ],
        ),
      );

      await open(tester);

      expect(find.text('Confirm with Google'), findsOneWidget);
      expect(find.text('Confirm with GitHub'), findsNothing);
      expect(providerRows, findsOneWidget);
      expect(find.byType(WFormInput), findsNothing);
    });

    group('provider row and the button theme', () {
      // The row is a secondary `md` button with the form theme's secondary
      // string, which names no shape, padding or label size.
      const standardSize =
          'px-5 py-[11px] text-[17px] leading-[22px] font-semibold';

      Finder rowButton() =>
          find.descendant(of: providerRows, matching: find.byType(WButton));

      testWidgets('keeps the stock md look: 38 px, large radius, 14 medium', (
        tester,
      ) async {
        signInAs(_user(accounts: [_google()]));

        await open(tester);

        final label = tester
            .renderObject<RenderParagraph>(find.text('Confirm with Google'))
            .text
            .style!;

        expect(tester.getSize(rowButton()).height, 38);
        expect(label.fontSize, 14);
        expect(label.fontWeight, FontWeight.w500);
      });

      testWidgets('follows a 44 px capsule button theme', (tester) async {
        signInAs(_user(accounts: [_google()]));
        MagicStarter.useButtonTheme(
          const MagicStarterButtonTheme(
            shapeClassName: 'rounded-full',
            smClassName: standardSize,
            mdClassName: standardSize,
            lgClassName: standardSize,
            secondaryBorderClassName: '',
          ),
        );

        await open(tester);

        final decoration = tester
            .widgetList<Container>(
              find.descendant(
                of: rowButton(),
                matching: find.byType(Container),
              ),
            )
            .map((container) => container.decoration)
            .whereType<BoxDecoration>()
            .first;
        final label = tester
            .renderObject<RenderParagraph>(find.text('Confirm with Google'))
            .text
            .style!;

        expect(tester.getSize(rowButton()).height, 44);
        expect(decoration.borderRadius, BorderRadius.circular(9999));
        expect(decoration.border, isNull);
        expect(label.fontSize, 17);
        expect(label.fontWeight, FontWeight.w600);
      });
    });

    testWidgets('a provider tap calls confirm at once and returns its token', (
      tester,
    ) async {
      signInAs(_user(accounts: [_google()]));

      await open(tester);
      await tester.tap(providerRows);

      // Before any frame is pumped: the popup has to open inside the tap.
      expect(bridge.confirmCalls, ['google']);

      await tester.pumpAndSettle();

      expect(closed, isTrue);
      expect(result, equals({'confirmation_token': 'tok-1'}));
    });

    testWidgets('a refusal shows inline, keeps the dialog, and the next tap '
        'sends a new token', (tester) async {
      signInAs(_user(accounts: [_google()]));
      final sent = <Map<String, String>>[];

      await open(
        tester,
        onProof: (proof) async {
          sent.add(proof);

          return sent.length == 1 ? 'refused by the server' : null;
        },
      );
      await tester.tap(providerRows);
      await tester.pumpAndSettle();

      expect(closed, isFalse);
      expect(find.text('refused by the server'), findsOneWidget);

      await tester.tap(providerRows);
      await tester.pumpAndSettle();

      expect(sent, [
        {'confirmation_token': 'tok-1'},
        {'confirmation_token': 'tok-2'},
      ]);
      expect(closed, isTrue);
      expect(result, equals({'confirmation_token': 'tok-2'}));
    });

    testWidgets('a cancelled provider flow shows nothing and stays open', (
      tester,
    ) async {
      signInAs(_user(accounts: [_google()]));
      bridge.confirmFailure = const MagicStarterSocialException(
        cancelled: true,
      );

      await open(tester);
      await tester.tap(providerRows);
      await tester.pumpAndSettle();

      expect(closed, isFalse);
      expect(find.text(trans('errors.unexpected')), findsNothing);
      expect(providerRows, findsOneWidget);
    });

    testWidgets('a coded provider failure shows its catalogue sentence', (
      tester,
    ) async {
      signInAs(_user(accounts: [_google()]));
      bridge.confirmFailure = const MagicStarterSocialException(
        code: 'flow_expired',
        message: 'fallback',
      );

      await open(tester);
      await tester.tap(providerRows);
      await tester.pumpAndSettle();

      expect(closed, isFalse);
      expect(find.text(trans('social.flow_expired')), findsOneWidget);
      expect(find.text('fallback'), findsNothing);
    });

    testWidgets('accepts narrows the options to what the server takes', (
      tester,
    ) async {
      signInAs(_user(twoFactor: true, accounts: [_google()]));
      final accepts = ValueNotifier<List<String>?>(null);
      addTearDown(accepts.dispose);

      await open(tester, accepts: accepts);
      expect(find.byType(WFormInput), findsOneWidget);
      expect(providerRows, findsOneWidget);

      accepts.value = ['confirmation_token'];
      await tester.pumpAndSettle();

      expect(find.byType(WFormInput), findsNothing);
      expect(providerRows, findsOneWidget);
    });

    testWidgets('cancel stays available while a provider confirm is pending, '
        'and the late token is discarded', (tester) async {
      signInAs(_user(accounts: [_google()]));
      bridge.confirmGate = Completer<String>();
      var proofs = 0;

      await open(
        tester,
        onProof: (proof) async {
          proofs++;

          return null;
        },
      );
      await tester.tap(providerRows);
      await tester.pump();

      expect(bridge.confirmCalls, ['google']);

      await tester.tap(find.text('common.cancel'));
      await tester.pumpAndSettle();

      expect(closed, isTrue);
      expect(result, isNull);
      expect(find.byType(MagicStarterStepUpDialog), findsNothing);

      bridge.confirmGate!.complete('late-token');
      await tester.pumpAndSettle();

      expect(proofs, 0);
      expect(tester.takeException(), isNull);
    });

    group('one-time code', () {
      final sendButton = find.text('Send Code');
      final resend = find.text('Resend code');
      final confirm = find.text('common.confirm');

      /// Answers the send, and every confirmation with a numbered token.
      FakeNetworkDriver fakeBackend({
        MagicResponse? send,
        MagicResponse? verify,
      }) {
        var tokens = 0;

        return Http.fake((MagicRequest request) {
          if (request.url.endsWith('/auth/otp/send')) {
            return send ?? Http.response({'message': 'sent'});
          }

          return verify ??
              Http.response({
                'data': {'confirmation_token': 'otp-${++tokens}'},
              });
        });
      }

      List<List<Object?>> sentTo(FakeNetworkDriver network) => [
        for (final (request, _) in network.recorded)
          [request.url, request.data],
      ];

      testWidgets('sends a code to the account email and trades it for a '
          'token', (tester) async {
        signInAs(_user(codeChannel: 'email'));
        final network = fakeBackend();

        await open(tester);
        expect(find.byType(WFormInput), findsNothing);
        expect(confirm, findsNothing);

        await tester.tap(sendButton);
        await tester.pumpAndSettle();

        expect(
          find.text('Enter the verification code sent to a@example.com.'),
          findsOneWidget,
        );

        await tester.enterText(find.byType(EditableText), '123456');
        await tester.tap(confirm);
        await tester.pumpAndSettle();

        expect(sentTo(network), [
          [
            '/auth/otp/send',
            {'email': 'a@example.com'},
          ],
          [
            '/user/confirm-identity',
            {'code': '123456'},
          ],
        ]);
        expect(closed, isTrue);
        expect(result, equals({'confirmation_token': 'otp-1'}));
      });

      testWidgets('sends to the phone when that is the channel', (
        tester,
      ) async {
        signInAs(_user(codeChannel: 'phone'));
        final network = fakeBackend();

        await open(tester);
        await tester.tap(sendButton);
        await tester.pumpAndSettle();

        expect(sentTo(network), [
          [
            '/auth/otp/send',
            {'phone': '+905301234567'},
          ],
        ]);
        expect(
          find.text('Enter the verification code sent to your phone number.'),
          findsOneWidget,
        );
      });

      testWidgets('a refused send shows why and keeps the button', (
        tester,
      ) async {
        signInAs(_user(codeChannel: 'email'));
        fakeBackend(send: Http.response({'message': 'Wait 30 seconds.'}, 429));

        await open(tester);
        await tester.tap(sendButton);
        await tester.pumpAndSettle();

        expect(find.text('Wait 30 seconds.'), findsOneWidget);
        expect(sendButton, findsOneWidget);
        expect(find.byType(WFormInput), findsNothing);
      });

      for (final (String name, MagicResponse answer)
          in <(String, MagicResponse)>[
            ('no connection', Http.failure(MagicNetworkFailure.connection)),
            ('a timeout', Http.failure(MagicNetworkFailure.timeout)),
            ('a 500', Http.response({'message': 'Server Error'}, 500)),
          ]) {
        testWidgets(
          "$name shows the dialog's own sentence, never the raw one",
          (tester) async {
            signInAs(_user(codeChannel: 'email'));
            fakeBackend(send: answer);

            await open(tester);
            await tester.tap(sendButton);
            await tester.pumpAndSettle();

            expect(
              find.text('Failed to send verification code. Please try again.'),
              findsOneWidget,
            );
          },
        );
      }

      for (final (String name, MagicResponse answer, String sentence)
          in <(String, MagicResponse, String)>[
            (
              "the framework's 429",
              Http.response({'message': 'Too Many Attempts.'}, 429),
              'Too many attempts. Please wait a moment and try again.',
            ),
            (
              'a switched-off feature',
              Http.response({
                'code': 'feature_switched_off',
                'message': 'Codes are back at noon.',
              }, 503),
              'Codes are back at noon.',
            ),
            (
              'a 422 with only field errors',
              Http.response({
                'errors': {
                  'email': ['This address is blocked.'],
                },
              }, 422),
              'This address is blocked.',
            ),
          ]) {
        testWidgets('$name shows why', (tester) async {
          signInAs(_user(codeChannel: 'email'));
          fakeBackend(send: answer);

          await open(tester);
          await tester.tap(sendButton);
          await tester.pumpAndSettle();

          expect(find.text(sentence), findsOneWidget);
        });
      }

      for (final int status in <int>[403, 409, 422]) {
        testWidgets('a sentence the server wrote with a $status is shown', (
          tester,
        ) async {
          signInAs(_user(codeChannel: 'email'));
          fakeBackend(
            send: Http.response({'message': 'Ask your admin first.'}, status),
          );

          await open(tester);
          await tester.tap(sendButton);
          await tester.pumpAndSettle();

          expect(find.text('Ask your admin first.'), findsOneWidget);
        });
      }

      testWidgets('a wrong code shows inline, keeps the field and never '
          'reaches the action', (tester) async {
        signInAs(_user(codeChannel: 'email'));
        fakeBackend(
          verify: Http.response({
            'message': 'Wrong code.',
            'errors': {
              'code': ['Wrong code.'],
            },
          }, 422),
        );
        var proofs = 0;

        await open(
          tester,
          onProof: (_) async {
            proofs++;

            return null;
          },
        );
        await tester.tap(sendButton);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(EditableText), '000000');
        await tester.tap(confirm);
        await tester.pumpAndSettle();

        expect(find.text('Wrong code.'), findsOneWidget);
        expect(find.byType(WFormInput), findsOneWidget);
        expect(proofs, 0);
        expect(closed, isFalse);
      });

      testWidgets('a token the action refuses asks for a new code', (
        tester,
      ) async {
        signInAs(_user(codeChannel: 'email'));
        fakeBackend();

        await open(tester, onProof: (_) async => 'refused by the server');
        await tester.tap(sendButton);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(EditableText), '123456');
        await tester.tap(confirm);
        await tester.pumpAndSettle();

        // The code is spent, so the field it was typed in is gone.
        expect(find.text('refused by the server'), findsOneWidget);
        expect(find.byType(WFormInput), findsNothing);
        expect(sendButton, findsOneWidget);
      });

      for (final (String name, Object? body) in <(String, Object?)>[
        ('a page instead of JSON', '<html></html>'),
        ('no token', {'data': <String, dynamic>{}}),
      ]) {
        testWidgets('a success with $name shows an error and leaves Cancel '
            'working', (tester) async {
          signInAs(_user(codeChannel: 'email'));
          fakeBackend(verify: Http.response(body));

          await open(tester);
          await tester.tap(sendButton);
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(EditableText), '123456');
          await tester.tap(confirm);
          await tester.pumpAndSettle();

          expect(
            find.text('Failed to verify code. Please try again.'),
            findsOneWidget,
          );

          await tester.tap(find.text('common.cancel'));
          await tester.pumpAndSettle();
          expect(closed, isTrue);
          expect(result, isNull);
        });
      }

      testWidgets('is not offered for a channel this version does not know', (
        tester,
      ) async {
        signInAs(_user(codeChannel: 'name'));

        await open(tester);

        expect(sendButton, findsNothing);
      });

      testWidgets('the field stays while the action runs', (tester) async {
        signInAs(_user(codeChannel: 'email'));
        fakeBackend();
        final answer = Completer<String?>();

        await open(tester, onProof: (_) => answer.future);
        await tester.tap(sendButton);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(EditableText), '123456');
        await tester.tap(confirm);
        await tester.pump();
        await tester.pump();

        expect(find.byType(WFormInput), findsOneWidget);
        expect(sendButton, findsNothing);

        answer.complete(null);
        await tester.pumpAndSettle();
        expect(closed, isTrue);
      });

      testWidgets('resend asks for another code and empties the field', (
        tester,
      ) async {
        signInAs(_user(codeChannel: 'email'));
        final network = fakeBackend();

        await open(tester);
        await tester.tap(sendButton);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(EditableText), '123');
        await tester.tap(resend);
        await tester.pumpAndSettle();

        expect(sentTo(network), hasLength(2));
        expect(
          tester
              .widget<EditableText>(find.byType(EditableText))
              .controller
              .text,
          isEmpty,
        );
      });

      testWidgets('stands beside a linked provider', (tester) async {
        signInAs(_user(codeChannel: 'email', accounts: [_google()]));

        await open(tester);

        expect(sendButton, findsOneWidget);
        expect(find.text('Confirm with Google'), findsOneWidget);
      });

      testWidgets('is not offered when the server takes no token', (
        tester,
      ) async {
        signInAs(_user(codeChannel: 'email'));
        final accepts = ValueNotifier<List<String>?>(['code']);
        addTearDown(accepts.dispose);

        await open(tester, accepts: accepts);

        expect(sendButton, findsNothing);
        expect(find.byType(WFormInput), findsOneWidget);
      });
    });

    testWidgets('cancel closes with no proof', (tester) async {
      signInAs(_user(twoFactor: true));

      await open(tester);
      await tester.tap(find.text('common.cancel'));
      await tester.pumpAndSettle();

      expect(closed, isTrue);
      expect(result, isNull);
    });
  });

  group('Cancel and large text', () {
    final Finder cancel = find.byWidgetPredicate(
      (widget) =>
          widget is WAnchor &&
          widget.child is WDiv &&
          (widget.child as WDiv).child is WText,
    );

    testWidgets(
      'takes a tap beside the drawn Cancel on a phone',
      (tester) async {
        signInAs(_user(codeChannel: 'email'));
        await open(tester, size: const Size(390, 844));

        final Rect drawn = tester.getRect(cancel);
        expect(drawn.height, lessThan(44));

        await tester.tapAt(drawn.topCenter - const Offset(0, 3));
        await tester.pumpAndSettle();

        expect(closed, isTrue);
        expect(result, isNull);
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.iOS,
        TargetPlatform.android,
      }),
    );

    for (final Size size in const [Size(390, 844), Size(375, 667)]) {
      for (final double scale in const [1.3, 2.0]) {
        for (final bool twoFactor in const [false, true]) {
          final String proof = twoFactor ? 'two-factor' : 'one-time code';

          testWidgets('nothing overflows at $scale on $size with a $proof '
              'account', (tester) async {
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            Http.fake((request) async => Http.response(<String, dynamic>{}));
            addTearDown(Http.unfake);
            signInAs(
              _user(
                twoFactor: twoFactor,
                codeChannel: 'email',
                accounts: [
                  _google(),
                  {..._google(), 'provider': 'github'},
                ],
              ),
            );
            await open(tester, size: size);

            // An overflow is reported only once its box is painted, so every
            // part of the body is scrolled into view.
            Future<void> show(Finder finder) async {
              await tester.ensureVisible(finder);
              await tester.pumpAndSettle();
            }

            if (!twoFactor) {
              final Finder send = find.text(
                trans('magic_starter.otp.send_code_button'),
              );
              await show(send);
              await tester.tap(send);
              await tester.pumpAndSettle();
              await show(find.text(trans('magic_starter.otp.resend_link')));
            }
            await show(find.byType(WFormInput));
            await show(providerRows.last);

            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });
}
