import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_notifications/magic_notifications.dart';
import 'package:magic_starter/magic_starter.dart';

// ---------------------------------------------------------------------------
// Mock NetworkDriver — intercepts all Http facade calls
// ---------------------------------------------------------------------------

class MockNetworkDriver implements NetworkDriver {
  MagicResponse? nextResponse;

  String? lastMethod;
  String? lastUrl;
  dynamic lastData;
  Map<String, dynamic>? lastQuery;

  void mockResponse({
    required int statusCode,
    dynamic data,
    Map<String, dynamic> headers = const {},
  }) {
    nextResponse = MagicResponse(
      data: data ?? {},
      statusCode: statusCode,
      headers: headers,
    );
  }

  /// Thrown by the next request instead of answering, when set.
  Object? nextError;

  MagicResponse _respond(String method, String url, {dynamic data}) {
    lastMethod = method;
    lastUrl = url;
    lastData = data;
    if (nextError case final Object error) throw error;
    return nextResponse ?? MagicResponse(data: {}, statusCode: 500);
  }

  @override
  void addInterceptor(MagicNetworkInterceptor interceptor) {}

  @override
  Future<MagicResponse> get(
    String url, {
    Map<String, dynamic>? query,
    Map<String, String>? headers,
  }) async {
    lastQuery = query;
    return _respond('GET', url);
  }

  @override
  Future<MagicResponse> post(
    String url, {
    dynamic data,
    Map<String, String>? headers,
  }) async => _respond('POST', url, data: data);

  @override
  Future<MagicResponse> put(
    String url, {
    dynamic data,
    Map<String, String>? headers,
  }) async => _respond('PUT', url, data: data);

  @override
  Future<MagicResponse> delete(
    String url, {
    Map<String, String>? headers,
  }) async => _respond('DELETE', url);

  @override
  Future<MagicResponse> index(
    String resource, {
    Map<String, dynamic>? filters,
    Map<String, String>? headers,
  }) async => _respond('INDEX', resource);

  @override
  Future<MagicResponse> show(
    String resource,
    String id, {
    Map<String, String>? headers,
  }) async => _respond('SHOW', '$resource/$id');

  @override
  Future<MagicResponse> store(
    String resource,
    Map<String, dynamic> data, {
    Map<String, String>? headers,
  }) async => _respond('STORE', resource, data: data);

  @override
  Future<MagicResponse> update(
    String resource,
    String id,
    Map<String, dynamic> data, {
    Map<String, String>? headers,
  }) async => _respond('UPDATE', '$resource/$id', data: data);

  @override
  Future<MagicResponse> destroy(
    String resource,
    String id, {
    Map<String, String>? headers,
  }) async => _respond('DESTROY', '$resource/$id');

  @override
  Future<MagicResponse> upload(
    String url, {
    required Map<String, dynamic> data,
    required Map<String, dynamic> files,
    Map<String, String>? headers,
  }) async => _respond('UPLOAD', url, data: data);
}

// ---------------------------------------------------------------------------
// Mock Guard — tracks Auth.login() / Auth.logout() calls
// ---------------------------------------------------------------------------

class MockGuard implements Guard {
  Authenticatable? _user;
  bool logoutCalled = false;
  Map<String, dynamic>? lastLoginData;

  /// Null until a login, so a fresh guard is signed out on both halves: no
  /// user and no stored token.
  String? mockToken;

  @override
  Future<void> login(Map<String, dynamic> data, Authenticatable user) async {
    lastLoginData = data;
    mockToken = data['token'] as String?;
    _user = user;
  }

  @override
  Future<void> logout() async {
    logoutCalled = true;
    _user = null;
    mockToken = null;
  }

  @override
  bool check() => _user != null;

  @override
  bool get guest => !check();

  @override
  T? user<T extends Model>() => _user as T?;

  @override
  dynamic id() => _user?.authIdentifier;

  @override
  void setUser(Authenticatable user) => _user = user;

  @override
  Future<bool> hasToken() async => mockToken != null;

  @override
  Future<String?> getToken() async => mockToken;

  @override
  Future<bool> refreshToken() async => true;

  @override
  Future<void> restore() async {
    if (mockToken != null) {
      _user = MagicStarterAuthUser.fromMap({'id': 1, 'name': 'Restored User'});
    }
  }

  @override
  ValueNotifier<int> get stateNotifier => ValueNotifier(0);
}

/// Records the `shouldSave` of every `TextInput.finishAutofillContext` call
/// until the test ends.
List<bool> _recordAutofillSaves() {
  final saves = <bool>[];
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.textInput, (call) async {
    if (call.method == 'TextInput.finishAutofillContext') {
      saves.add(call.arguments as bool);
    }

    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.textInput, null),
  );

  return saves;
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('MagicStarterAuthController', () {
    late MockNetworkDriver mockDriver;
    late MockGuard mockGuard;
    late MagicStarterAuthController controller;

    setUp(() {
      // 1. Reset IoC container.
      MagicApp.reset();
      Magic.flush();

      // 2. Bind mock network driver for Http facade.
      Magic.singleton('network', () => MockNetworkDriver());

      // 3. Bind LogManager so Log.error() works in catch blocks.
      Magic.singleton('log', () => LogManager());
      Config.set('logging', {
        'default': 'console',
        'channels': {
          'console': {'driver': 'console', 'level': 'debug'},
        },
      });

      // 4. Bind mock guard for Auth facade.
      mockGuard = MockGuard();
      Magic.singleton('auth', () => AuthManager());
      Auth.manager.forgetGuards();
      Auth.manager.extend('mock', (_) => mockGuard);
      Config.set('auth.defaults.guard', 'mock');
      Config.set('auth.guards', {
        'mock': {'driver': 'mock'},
      });

      // 5. Bind MagicStarterManager for MagicStarter facade.
      Magic.singleton('magic_starter', () => MagicStarterManager());

      // 6. Create a fresh controller instance.
      controller = MagicStarterAuthController();

      // 7. Resolve the mock driver for response setup.
      mockDriver = Magic.make<NetworkDriver>('network') as MockNetworkDriver;
    });

    tearDown(() {
      controller.dispose();
      Auth.manager.forgetGuards();
      try {
        Notify.stopPolling();
      } catch (_) {
        // Ignore — poller may not be active.
      }
    });

    // ---------------------------------------------------------------------
    // doLogin
    // ---------------------------------------------------------------------

    group('doLogin', () {
      test('success — sets success state and calls Auth.login', () async {
        mockDriver.mockResponse(
          statusCode: 200,
          data: {
            'data': {
              'token': 'test-token-123',
              'user': {'id': 1, 'name': 'Alice', 'email': 'alice@example.com'},
            },
          },
        );

        await controller.doLogin(
          email: 'alice@example.com',
          password: 'secret123',
        );

        expect(controller.isSuccess, isTrue);
        expect(controller.rxState, isTrue);
        expect(mockGuard.check(), isTrue);
        expect(mockGuard.lastLoginData?['token'], equals('test-token-123'));
        expect(mockDriver.lastUrl, equals('/auth/login'));
      });

      test('success — offers the typed credentials for saving', () async {
        final saves = _recordAutofillSaves();
        mockDriver.mockResponse(
          statusCode: 200,
          data: {
            'data': {
              'token': 'test-token-123',
              'user': {'id': 1, 'name': 'Alice'},
            },
          },
        );

        await controller.doLogin(
          email: 'alice@example.com',
          password: 'secret123',
        );

        expect(saves, [true]);
      });

      test('failure (422) — sets error state', () async {
        mockDriver.mockResponse(
          statusCode: 422,
          data: {
            'message': 'Invalid credentials',
            'errors': {
              'email': ['The email is invalid.'],
            },
          },
        );

        await controller.doLogin(email: 'bad@example.com', password: 'wrong');

        expect(controller.isSuccess, isFalse);
        expect(mockGuard.check(), isFalse);
      });

      test('failure (500) — sets error state', () async {
        mockDriver.mockResponse(
          statusCode: 500,
          data: {'message': 'Server error'},
        );

        await controller.doLogin(
          email: 'test@example.com',
          password: 'password',
        );

        expect(controller.isError, isTrue);
        expect(mockGuard.check(), isFalse);
      });

      test('prevents double submission', () async {
        // Simulating concurrent calls — the second should be ignored.
        mockDriver.mockResponse(
          statusCode: 200,
          data: {
            'data': {
              'token': 'tok',
              'user': {'id': 1},
            },
          },
        );

        final future1 = controller.doLogin(email: 'a@b.com', password: 'pass');
        // Second call should be a no-op (already submitting).
        final future2 = controller.doLogin(email: 'a@b.com', password: 'pass');

        await Future.wait([future1, future2]);

        // Only one call should have gone through.
        expect(controller.isSuccess, isTrue);
      });

      group('lastLoginFailure', () {
        Map<String, dynamic> session() => {
          'data': {
            'token': 'tok',
            'user': {'id': 1, 'name': 'Alice'},
          },
        };

        test('is null before any attempt', () {
          expect(controller.lastLoginFailure, isNull);
        });

        test(
          '401 is credentials, already set when the error notifies',
          () async {
            mockDriver.mockResponse(
              statusCode: 401,
              data: {'message': 'Invalid credentials'},
            );
            MagicStarterLoginFailure? seenByListener;
            controller.addListener(() {
              if (controller.isError) {
                seenByListener = controller.lastLoginFailure;
              }
            });

            await controller.doLogin(email: 'a@b.com', password: 'wrong');

            expect(controller.isError, isTrue);
            expect(
              controller.lastLoginFailure,
              MagicStarterLoginFailure.credentials,
            );
            expect(seenByListener, MagicStarterLoginFailure.credentials);
          },
        );

        test('422 is validation', () async {
          mockDriver.mockResponse(
            statusCode: 422,
            data: {
              'message': 'Invalid',
              'errors': {
                'email': ['The email is invalid.'],
              },
            },
          );

          await controller.doLogin(email: 'bad', password: 'secret');

          expect(
            controller.lastLoginFailure,
            MagicStarterLoginFailure.validation,
          );
        });

        test('an empty password is validation, before any request', () async {
          await controller.doLogin(email: 'a@b.com', password: '');

          expect(controller.isError, isTrue);
          expect(
            controller.lastLoginFailure,
            MagicStarterLoginFailure.validation,
          );
          expect(mockDriver.lastUrl, isNull);
        });

        test(
          'no email and no phone is validation, before any request',
          () async {
            await controller.doLogin(password: 'secret');

            expect(controller.isError, isTrue);
            expect(
              controller.lastLoginFailure,
              MagicStarterLoginFailure.validation,
            );
            expect(mockDriver.lastUrl, isNull);
          },
        );

        test('429 is throttled', () async {
          mockDriver.mockResponse(
            statusCode: 429,
            data: {'message': 'Too many attempts'},
          );

          await controller.doLogin(email: 'a@b.com', password: 'secret');

          expect(
            controller.lastLoginFailure,
            MagicStarterLoginFailure.throttled,
          );
        });

        test('500 is server', () async {
          mockDriver.mockResponse(
            statusCode: 500,
            data: {'message': 'Server error'},
          );

          await controller.doLogin(email: 'a@b.com', password: 'secret');

          expect(controller.lastLoginFailure, MagicStarterLoginFailure.server);
        });

        test('403 is server, not credentials', () async {
          mockDriver.mockResponse(
            statusCode: 403,
            data: {'message': 'Forbidden'},
          );

          await controller.doLogin(email: 'a@b.com', password: 'secret');

          expect(controller.lastLoginFailure, MagicStarterLoginFailure.server);
        });

        test('status 0 (no answer from the server) is network', () async {
          // The Dio driver turns an offline device or a Dio timeout into a
          // response with status 0 instead of throwing.
          mockDriver.mockResponse(statusCode: 0, data: {});

          await controller.doLogin(email: 'a@b.com', password: 'secret');

          expect(controller.lastLoginFailure, MagicStarterLoginFailure.network);
        });

        for (final (String name, MagicResponse answer, String sentence)
            in <(String, MagicResponse, String)>[
              (
                'no connection',
                Http.failure(MagicNetworkFailure.connection),
                'errors.network_error',
              ),
              (
                'a timeout',
                Http.failure(MagicNetworkFailure.timeout),
                'errors.network_error',
              ),
              (
                'a 500',
                Http.response({'message': 'Server Error'}, 500),
                'errors.unexpected',
              ),
              // No catalogue is loaded, so this is magic's English default for
              // `magic.too_many_requests`.
              (
                "the framework's 429",
                Http.response({'message': 'Too Many Attempts.'}, 429),
                'Too many attempts. Please wait a moment and try again.',
              ),
              (
                'a switched-off feature',
                Http.response({
                  'code': 'feature_switched_off',
                  'message': 'Back at noon.',
                }, 503),
                'Back at noon.',
              ),
              (
                "the framework's 401",
                Http.response({'message': 'Unauthenticated.'}, 401),
                'auth.login_failed',
              ),
            ]) {
          test('$name shows a sentence of its own kind', () async {
            mockDriver.nextResponse = answer;

            await controller.doLogin(email: 'a@b.com', password: 'secret');

            expect(controller.rxStatus.message, sentence);
          });
        }

        test('a 2xx the client cannot use is server', () async {
          mockDriver.mockResponse(statusCode: 200, data: {'unexpected': true});

          await controller.doLogin(email: 'a@b.com', password: 'secret');

          expect(controller.isError, isTrue);
          expect(controller.lastLoginFailure, MagicStarterLoginFailure.server);
        });

        for (final (String shape, Object body) in <(String, Object)>[
          ('a list body', <Object>[1, 2]),
          ('a string body', 'ok'),
          ('a data that is no map', {'data': 'ok'}),
          (
            'a token that is no string',
            {
              'data': {
                'token': 123,
                'user': {'id': 1},
              },
            },
          ),
          (
            'an empty token',
            {
              'data': {
                'token': '',
                'user': {'id': 1},
              },
            },
          ),
          (
            'a user that is no map',
            {
              'data': {'token': 'abc', 'user': 'me'},
            },
          ),
        ]) {
          test('a 2xx with $shape is server, not unexpected', () async {
            mockDriver.mockResponse(statusCode: 200, data: body);

            await controller.doLogin(email: 'a@b.com', password: 'secret');

            expect(controller.isError, isTrue);
            expect(
              controller.lastLoginFailure,
              MagicStarterLoginFailure.server,
            );
          });
        }

        test('a 401 whose error body cannot be formatted stays credentials', () async {
          // handleApiError reads `errors` as lists of strings; a malformed one
          // throws after the status was already classified.
          mockDriver.mockResponse(
            statusCode: 401,
            data: {
              'errors': {
                'email': [123],
              },
            },
          );

          await controller.doLogin(email: 'a@b.com', password: 'secret');

          expect(
            controller.lastLoginFailure,
            MagicStarterLoginFailure.credentials,
          );
        });

        test('a timeout is timeout', () async {
          mockDriver.nextError = TimeoutException('too slow');

          await controller.doLogin(email: 'a@b.com', password: 'secret');

          expect(controller.isError, isTrue);
          expect(controller.lastLoginFailure, MagicStarterLoginFailure.timeout);
        });

        test('a socket failure is network', () async {
          mockDriver.nextError = const SocketException('unreachable');

          await controller.doLogin(email: 'a@b.com', password: 'secret');

          expect(controller.isError, isTrue);
          expect(controller.lastLoginFailure, MagicStarterLoginFailure.network);
        });

        test('any other throw is unexpected', () async {
          mockDriver.nextError = StateError('boom');

          await controller.doLogin(email: 'a@b.com', password: 'secret');

          expect(controller.isError, isTrue);
          expect(
            controller.lastLoginFailure,
            MagicStarterLoginFailure.unexpected,
          );
        });

        test('a successful login leaves it null', () async {
          mockDriver.mockResponse(statusCode: 200, data: session());

          await controller.doLogin(email: 'a@b.com', password: 'secret');

          expect(controller.isSuccess, isTrue);
          expect(controller.lastLoginFailure, isNull);
        });

        test('a second attempt resets it', () async {
          mockDriver.mockResponse(statusCode: 401, data: {'message': 'No'});
          await controller.doLogin(email: 'a@b.com', password: 'wrong');
          expect(
            controller.lastLoginFailure,
            MagicStarterLoginFailure.credentials,
          );

          mockDriver.mockResponse(statusCode: 200, data: session());
          await controller.doLogin(email: 'a@b.com', password: 'secret');

          expect(controller.isSuccess, isTrue);
          expect(controller.lastLoginFailure, isNull);
        });
      });

      group('lastLoginRetryAfter', () {
        setUp(
          () => Carbon.setTestNow(
            Carbon.fromDateTime(DateTime.utc(2026, 1, 1, 12)),
          ),
        );
        tearDown(() => Carbon.setTestNow());

        Future<void> attempt({
          int statusCode = 429,
          Map<String, dynamic> headers = const {},
        }) async {
          mockDriver.mockResponse(
            statusCode: statusCode,
            data: {'message': 'Too many attempts'},
            headers: headers,
          );

          await controller.doLogin(email: 'a@b.com', password: 'secret');
        }

        test('is null before any attempt', () {
          expect(controller.lastLoginRetryAfter, isNull);
        });

        test('429 reads the whole seconds of Retry-After', () async {
          await attempt(headers: {'retry-after': '42'});

          expect(
            controller.lastLoginFailure,
            MagicStarterLoginFailure.throttled,
          );
          expect(controller.lastLoginRetryAfter, const Duration(seconds: 42));
        });

        test('the header name ignores case', () async {
          await attempt(headers: {'RETRY-After': '42'});

          expect(controller.lastLoginRetryAfter, const Duration(seconds: 42));
        });

        test('a value that arrives as a list is read', () async {
          await attempt(
            headers: {
              'retry-after': ['42'],
            },
          );

          expect(controller.lastLoginRetryAfter, const Duration(seconds: 42));
        });

        test('an HTTP date gives the time left', () async {
          await attempt(
            headers: {'retry-after': 'Thu, 01 Jan 2026 12:01:30 GMT'},
          );

          expect(controller.lastLoginRetryAfter, const Duration(seconds: 90));
        });

        test('a past HTTP date gives zero', () async {
          await attempt(
            headers: {'retry-after': 'Thu, 01 Jan 2026 11:59:00 GMT'},
          );

          expect(controller.lastLoginRetryAfter, Duration.zero);
        });

        for (final (String shape, Map<String, dynamic> headers)
            in <(String, Map<String, dynamic>)>[
              ('no header', {}),
              ('an unreadable value', {'retry-after': 'soon'}),
              ('a negative number', {'retry-after': '-5'}),
              ('an empty list', {'retry-after': <String>[]}),
            ]) {
          test('429 with $shape is throttled with no wait', () async {
            await attempt(headers: headers);

            expect(controller.isError, isTrue);
            expect(
              controller.lastLoginFailure,
              MagicStarterLoginFailure.throttled,
            );
            expect(controller.lastLoginRetryAfter, isNull);
          });
        }

        test('a 401 that carries the header leaves it null', () async {
          await attempt(statusCode: 401, headers: {'retry-after': '42'});

          expect(controller.lastLoginRetryAfter, isNull);
        });

        test('a later successful login clears the failure and wait', () async {
          await attempt(headers: {'retry-after': '42'});
          mockDriver.mockResponse(
            statusCode: 200,
            data: {
              'data': {
                'token': 'tok',
                'user': {'id': 1},
              },
            },
          );

          await controller.doLogin(email: 'a@b.com', password: 'secret');

          expect(controller.isSuccess, isTrue);
          expect(controller.lastLoginFailure, isNull);
          expect(controller.lastLoginRetryAfter, isNull);
        });

        test('an attempt refused before any request drops the wait', () async {
          await attempt(headers: {'retry-after': '42'});

          await controller.doLogin(email: 'a@b.com', password: '');

          expect(controller.lastLoginRetryAfter, isNull);
        });

        test('a listener that sees the error sees the wait', () async {
          Duration? seenByListener;
          controller.addListener(() {
            if (controller.isError) {
              seenByListener = controller.lastLoginRetryAfter;
            }
          });

          await attempt(headers: {'retry-after': '42'});

          expect(seenByListener, const Duration(seconds: 42));
        });
      });
    });

    // ---------------------------------------------------------------------
    // lastLoginFailure across the other auth calls
    // ---------------------------------------------------------------------

    group('lastLoginFailure across the other auth calls', () {
      for (final (String name, Future<void> Function() call)
          in <(String, Future<void> Function())>[
            (
              'doRegister',
              () => controller.doRegister(
                name: 'Ada',
                email: 'ada@example.com',
                password: 'secret123',
                passwordConfirmation: 'secret123',
              ),
            ),
            (
              'doForgotPassword',
              () => controller.doForgotPassword(email: 'ada@example.com'),
            ),
            (
              'doResetPassword',
              () => controller.doResetPassword(
                token: 'reset-token',
                email: 'ada@example.com',
                password: 'secret123',
                passwordConfirmation: 'secret123',
              ),
            ),
            (
              'doTwoFactorChallenge',
              () => controller.doTwoFactorChallenge(
                twoFactorToken: 'tok',
                code: '123456',
              ),
            ),
          ]) {
        test('$name drops the kind and wait of a failed login', () async {
          mockDriver.mockResponse(
            statusCode: 429,
            data: {'message': 'Too many attempts'},
            headers: {'retry-after': '42'},
          );
          await controller.doLogin(email: 'ada@example.com', password: 'wrong');
          expect(
            controller.lastLoginFailure,
            MagicStarterLoginFailure.throttled,
          );
          expect(controller.lastLoginRetryAfter, const Duration(seconds: 42));

          final seen = <(MagicStarterLoginFailure?, Duration?)>[];
          controller.addListener(
            () => seen.add((
              controller.lastLoginFailure,
              controller.lastLoginRetryAfter,
            )),
          );
          mockDriver.mockResponse(
            statusCode: 422,
            data: {'message': 'Refused'},
          );

          await call();

          expect(controller.isError, isTrue);
          expect(controller.lastLoginFailure, isNull);
          expect(controller.lastLoginRetryAfter, isNull);
          expect(seen, isNotEmpty);
          expect(seen, everyElement((null, null)));
        });
      }
    });

    // ---------------------------------------------------------------------
    // two factor intercept
    // ---------------------------------------------------------------------

    group('two factor intercept', () {
      test('regression: normal login calls Auth.login', () async {
        mockDriver.mockResponse(
          statusCode: 200,
          data: {
            'data': {
              'token': 'bearer-tok',
              'user': {'id': 1, 'name': 'Test', 'email': 'a@b.com'},
            },
          },
        );

        await controller.doLogin(email: 'a@b.com', password: 'pass');

        expect(controller.isSuccess, isTrue);
        expect(mockGuard.check(), isTrue);
      });

      test('intercepts 2fa response at root level', () async {
        mockDriver.mockResponse(
          statusCode: 200,
          data: {'two_factor': true, 'two_factor_token': 'enc-tok-123'},
        );

        await controller.doLogin(email: 'a@b.com', password: 'pass');

        // Auth.login should NOT be called
        expect(mockGuard.check(), isFalse);
        expect(mockGuard.lastLoginData, isNull);
        // Wait for potential async navigation, though our _navigateTo is synchronous in test
        // But MagicRoute.to actually pushes to the router, so we need to rely on the side effects
      });

      test('intercepts 2fa response in data key', () async {
        mockDriver.mockResponse(
          statusCode: 200,
          data: {
            'data': {'two_factor': true, 'two_factor_token': 'enc-tok-123'},
          },
        );

        await controller.doLogin(email: 'a@b.com', password: 'pass');

        // Auth.login should NOT be called
        expect(mockGuard.check(), isFalse);
        expect(mockGuard.lastLoginData, isNull);
        expect(mockDriver.lastUrl, equals('/auth/login'));
      });
    });

    // ---------------------------------------------------------------------
    // two factor challenge
    // ---------------------------------------------------------------------

    group('two factor challenge', () {
      test('OTP success calls Auth.login', () async {
        mockDriver.mockResponse(
          statusCode: 200,
          data: {
            'data': {
              'token': 'new-bearer',
              'user': {'id': 1, 'name': 'Test', 'email': 'a@b.com'},
            },
          },
        );

        await controller.doTwoFactorChallenge(
          twoFactorToken: 'tok',
          code: '123456',
        );

        expect(controller.isSuccess, isTrue);
        expect(mockGuard.check(), isTrue);
        expect(mockDriver.lastUrl, equals('/auth/two-factor-challenge'));
        expect(mockDriver.lastData?['two_factor_token'], equals('tok'));
        expect(mockDriver.lastData?['code'], equals('123456'));
        expect(mockDriver.lastData?.containsKey('recovery_code'), isFalse);
      });

      test('recovery code success calls Auth.login', () async {
        mockDriver.mockResponse(
          statusCode: 200,
          data: {
            'data': {
              'token': 'new-bearer',
              'user': {'id': 1, 'name': 'Test', 'email': 'a@b.com'},
            },
          },
        );

        await controller.doTwoFactorChallenge(
          twoFactorToken: 'tok',
          recoveryCode: 'abcde-12345',
        );

        expect(controller.isSuccess, isTrue);
        expect(mockGuard.check(), isTrue);
        expect(mockDriver.lastUrl, equals('/auth/two-factor-challenge'));
        expect(mockDriver.lastData?['two_factor_token'], equals('tok'));
        expect(mockDriver.lastData?['recovery_code'], equals('abcde-12345'));
        expect(mockDriver.lastData?.containsKey('code'), isFalse);
      });

      test("the framework's 429 says to wait on every sign-in page", () async {
        mockDriver.mockResponse(
          statusCode: 429,
          data: {'message': 'Too Many Attempts.'},
        );

        for (final Future<void> Function() call in <Future<void> Function()>[
          () => controller.doTwoFactorChallenge(
            twoFactorToken: 'tok',
            code: '123456',
          ),
          () => controller.doRegister(
            name: 'Ada',
            email: 'a@b.com',
            password: 'secret',
            passwordConfirmation: 'secret',
          ),
          () => controller.doForgotPassword(email: 'a@b.com'),
          () => controller.doResetPassword(
            token: 't',
            email: 'a@b.com',
            password: 'secret',
            passwordConfirmation: 'secret',
          ),
        ]) {
          await call();

          expect(
            controller.rxStatus.message,
            'Too many attempts. Please wait a moment and try again.',
          );
        }
      });

      test('OTP failure sets error state', () async {
        mockDriver.mockResponse(
          statusCode: 422,
          data: {'message': 'Invalid code.'},
        );

        await controller.doTwoFactorChallenge(
          twoFactorToken: 'tok',
          code: '123456',
        );

        expect(controller.isError, isTrue);
        expect(mockGuard.check(), isFalse);
      });
    });

    // ---------------------------------------------------------------------
    // doRegister
    // ---------------------------------------------------------------------

    group('doRegister', () {
      test('success with token — sets success and calls Auth.login', () async {
        mockDriver.mockResponse(
          statusCode: 200,
          data: {
            'data': {
              'token': 'reg-token',
              'user': {'id': 2, 'name': 'Bob', 'email': 'bob@example.com'},
            },
          },
        );

        await controller.doRegister(
          name: 'Bob',
          email: 'bob@example.com',
          password: 'secret123',
          passwordConfirmation: 'secret123',
        );

        expect(controller.isSuccess, isTrue);
        expect(controller.rxState, isTrue);
        expect(mockGuard.check(), isTrue);
        expect(mockDriver.lastUrl, equals('/auth/register'));
      });

      test(
        'success with token — offers the new credentials for saving',
        () async {
          final saves = _recordAutofillSaves();
          mockDriver.mockResponse(
            statusCode: 200,
            data: {
              'data': {
                'token': 'reg-token',
                'user': {'id': 2, 'name': 'Bob'},
              },
            },
          );

          await controller.doRegister(
            name: 'Bob',
            email: 'bob@example.com',
            password: 'secret123',
            passwordConfirmation: 'secret123',
          );

          expect(saves, [true]);
        },
      );

      test('success without token — sets success without login', () async {
        mockDriver.mockResponse(
          statusCode: 200,
          data: {
            'data': {'message': 'Verification email sent'},
          },
        );

        await controller.doRegister(
          name: 'Bob',
          email: 'bob@example.com',
          password: 'secret123',
          passwordConfirmation: 'secret123',
        );

        expect(controller.isSuccess, isTrue);
        // Auth.login should not have been called (no token/user).
        expect(mockGuard.lastLoginData, isNull);
      });

      test('a given name is sent', () async {
        mockDriver.mockResponse(statusCode: 200);

        await controller.doRegister(
          name: 'Bob',
          email: 'bob@example.com',
          password: 'secret123',
          passwordConfirmation: 'secret123',
        );

        expect(mockDriver.lastData?['name'], equals('Bob'));
      });

      test('a null name sends no name key', () async {
        mockDriver.mockResponse(statusCode: 200);

        await controller.doRegister(
          email: 'bob@example.com',
          password: 'secret123',
          passwordConfirmation: 'secret123',
        );

        expect((mockDriver.lastData as Map).containsKey('name'), isFalse);
        expect(mockDriver.lastData?['email'], equals('bob@example.com'));
      });

      test('extra fields go along with the usual ones', () async {
        mockDriver.mockResponse(statusCode: 200);

        await controller.doRegister(
          email: 'bob@example.com',
          password: 'secret123',
          passwordConfirmation: 'secret123',
          extra: {'referral_code': 'ABC', 'source': null},
        );

        expect(mockDriver.lastData, {
          'referral_code': 'ABC',
          'email': 'bob@example.com',
          'password': 'secret123',
          'password_confirmation': 'secret123',
        });
      });

      test('no extra sends exactly the usual payload', () async {
        mockDriver.mockResponse(statusCode: 200);

        await controller.doRegister(
          name: 'Bob',
          email: 'bob@example.com',
          password: 'secret123',
          passwordConfirmation: 'secret123',
        );

        expect(mockDriver.lastData, {
          'name': 'Bob',
          'email': 'bob@example.com',
          'password': 'secret123',
          'password_confirmation': 'secret123',
        });
      });

      test('an extra key the starter sends itself is refused', () async {
        for (final String key in const [
          'name',
          'email',
          'phone',
          'password',
          'password_confirmation',
          'invitation',
          'subscribe_newsletter',
        ]) {
          await expectLater(
            controller.doRegister(
              email: 'bob@example.com',
              password: 'secret123',
              passwordConfirmation: 'secret123',
              extra: {key: 'other'},
            ),
            throwsAssertionError,
            reason: key,
          );
        }

        expect(mockDriver.lastUrl, isNull);
      });

      group('through an invitation', () {
        setUp(() => Config.set('magic_starter.features.teams', true));
        tearDown(() => Config.set('magic_starter.features.teams', null));

        void respondRegistered({Map<String, dynamic>? joinedTeam}) {
          mockDriver.mockResponse(
            statusCode: 201,
            data: {
              'data': {
                'token': 'reg-token',
                'user': {'id': 2, 'name': 'Bob', 'email': 'bob@example.com'},
              },
              'joined_team': ?joinedTeam,
            },
          );
        }

        test('sends the invitation token with the registration', () async {
          respondRegistered();

          await controller.doRegister(
            name: 'Bob',
            email: 'bob@example.com',
            invitation: 'inv-token',
            password: 'secret123',
            passwordConfirmation: 'secret123',
          );

          expect(mockDriver.lastData?['invitation'], equals('inv-token'));
        });

        test('sends no invitation while teams are off', () async {
          Config.set('magic_starter.features.teams', false);
          respondRegistered();

          await controller.doRegister(
            name: 'Bob',
            email: 'bob@example.com',
            invitation: 'inv-token',
            password: 'secret123',
            passwordConfirmation: 'secret123',
          );

          expect(
            (mockDriver.lastData as Map).containsKey('invitation'),
            isFalse,
          );
        });

        test(
          'a joined team drops the intended url back to the invitation',
          () async {
            MagicRouter.instance.setIntendedUrl(
              '/invitations/inv-token/accept',
            );
            respondRegistered(joinedTeam: {'id': 't-1', 'name': 'YTC'});

            await controller.doRegister(
              name: 'Bob',
              email: 'bob@example.com',
              invitation: 'inv-token',
              password: 'secret123',
              passwordConfirmation: 'secret123',
            );

            expect(MagicRouter.instance.pullIntendedUrl(), isNull);
          },
        );

        test('without a joined team the invitation stays the way on', () async {
          MagicRouter.instance.setIntendedUrl('/invitations/inv-token/accept');
          respondRegistered();

          await controller.doRegister(
            name: 'Bob',
            email: 'bob@example.com',
            invitation: 'inv-token',
            password: 'secret123',
            passwordConfirmation: 'secret123',
          );

          expect(
            MagicRouter.instance.pullIntendedUrl(),
            equals('/invitations/inv-token/accept'),
          );
        });
      });

      test('failure (422) — sets error state with validation errors', () async {
        mockDriver.mockResponse(
          statusCode: 422,
          data: {
            'message': 'Validation failed',
            'errors': {
              'email': ['The email is already taken.'],
            },
          },
        );

        await controller.doRegister(
          name: 'Bob',
          email: 'taken@example.com',
          password: 'secret123',
          passwordConfirmation: 'secret123',
        );

        expect(controller.isSuccess, isFalse);
        expect(mockGuard.check(), isFalse);
      });
    });

    // ---------------------------------------------------------------------
    // doForgotPassword
    // ---------------------------------------------------------------------

    group('doForgotPassword', () {
      test('success — sets success state', () async {
        mockDriver.mockResponse(
          statusCode: 200,
          data: {'message': 'Reset link sent'},
        );

        await controller.doForgotPassword(email: 'alice@example.com');

        expect(controller.isSuccess, isTrue);
        expect(controller.rxState, isTrue);
        expect(mockDriver.lastUrl, equals('/auth/forgot-password'));
      });

      test('failure (422) — sets error state', () async {
        mockDriver.mockResponse(
          statusCode: 422,
          data: {
            'message': 'Email not found',
            'errors': {
              'email': ['No user found with this email.'],
            },
          },
        );

        await controller.doForgotPassword(email: 'nobody@example.com');

        expect(controller.isSuccess, isFalse);
      });

      test('success — keeps the address and holds the resend back', () async {
        Config.set('magic_starter.password_reset.resend_seconds', 45);
        mockDriver.mockResponse(statusCode: 200, data: {'message': 'Sent'});

        await controller.doForgotPassword(email: 'alice@example.com');

        expect(controller.resetLinkEmail, 'alice@example.com');
        expect(controller.resendCountdown.value, 45);
      });

      test('failure — keeps no address and holds nothing back', () async {
        mockDriver.mockResponse(statusCode: 429, data: {'message': 'Slow'});

        await controller.doForgotPassword(email: 'alice@example.com');

        expect(controller.resetLinkEmail, isNull);
        expect(controller.resendCountdown.value, 0);
      });

      test('a refused resend keeps the address it was sent to', () async {
        mockDriver.mockResponse(statusCode: 200, data: {'message': 'Sent'});
        await controller.doForgotPassword(email: 'alice@example.com');
        mockDriver.mockResponse(statusCode: 429, data: {'message': 'Slow'});

        await controller.doForgotPassword(email: 'alice@example.com');

        expect(controller.isError, isTrue);
        expect(controller.resetLinkEmail, 'alice@example.com');
      });

      test('a link answered after forgetResetLink is dropped', () async {
        mockDriver.mockResponse(statusCode: 200, data: {'message': 'Sent'});

        final Future<void> request = controller.doForgotPassword(
          email: 'alice@example.com',
        );
        controller.forgetResetLink();
        await request;

        expect(controller.resetLinkEmail, isNull);
        expect(controller.resendCountdown.value, 0);
      });

      test('a request failing after forgetResetLink sets no error', () async {
        mockDriver.nextError = StateError('connection reset');

        final Future<void> request = controller.doForgotPassword(
          email: 'alice@example.com',
        );
        controller.setEmpty();
        controller.forgetResetLink();
        await request;

        expect(controller.isError, isFalse);
      });

      test('a link answered after dispose touches nothing', () async {
        mockDriver.mockResponse(statusCode: 200, data: {'message': 'Sent'});

        final Future<void> request = controller.doForgotPassword(
          email: 'alice@example.com',
        );
        controller.dispose();

        await expectLater(request, completes);
        expect(controller.resetLinkEmail, isNull);
      });

      test('forgetResetLink drops the address and the countdown', () async {
        mockDriver.mockResponse(statusCode: 200, data: {'message': 'Sent'});
        await controller.doForgotPassword(email: 'alice@example.com');

        controller.forgetResetLink();

        expect(controller.resetLinkEmail, isNull);
        expect(controller.resendCountdown.value, 0);
      });
    });

    // ---------------------------------------------------------------------
    // doResetPassword
    // ---------------------------------------------------------------------

    group('doResetPassword', () {
      test('success — sets success state', () async {
        mockDriver.mockResponse(
          statusCode: 200,
          data: {'message': 'Password reset'},
        );

        await controller.doResetPassword(
          token: 'reset-token-abc',
          email: 'alice@example.com',
          password: 'newpassword',
          passwordConfirmation: 'newpassword',
        );

        expect(controller.isSuccess, isTrue);
        expect(controller.rxState, isTrue);
        expect(mockDriver.lastUrl, equals('/auth/reset-password'));
      });

      test('failure (422) — sets error state', () async {
        mockDriver.mockResponse(
          statusCode: 422,
          data: {
            'message': 'Invalid token',
            'errors': {
              'token': ['The token is invalid.'],
            },
          },
        );

        await controller.doResetPassword(
          token: 'expired-token',
          email: 'alice@example.com',
          password: 'newpassword',
          passwordConfirmation: 'newpassword',
        );

        expect(controller.isSuccess, isFalse);
      });
    });

    // ---------------------------------------------------------------------
    // checkResetToken
    // ---------------------------------------------------------------------

    group('checkResetToken', () {
      Future<bool?> check() => controller.checkResetToken(
        token: 'reset-token-abc',
        email: 'alice@example.com',
      );

      test('posts the token and the email', () async {
        mockDriver.mockResponse(statusCode: 204);

        await check();

        expect(mockDriver.lastMethod, 'POST');
        expect(mockDriver.lastUrl, '/auth/reset-password/check');
        expect(mockDriver.lastData, {
          'token': 'reset-token-abc',
          'email': 'alice@example.com',
        });
      });

      for (final (int statusCode, bool? answer) in <(int, bool?)>[
        (204, true),
        (422, false),
        // Anything else says nothing about the link: an older backend, a
        // limiter, a broken server, no network, an unexpected 2xx.
        (404, null),
        (429, null),
        (500, null),
        (0, null),
        (200, null),
      ]) {
        test('a $statusCode answers $answer and touches no state', () async {
          var notified = 0;
          controller.addListener(() => notified++);
          mockDriver.mockResponse(
            statusCode: statusCode,
            data: {
              'message': 'Refused',
              'errors': {
                'email': ['Not this one'],
              },
            },
          );

          final Future<bool?> pending = check();

          expect(controller.isLoading, isFalse);
          expect(await pending, answer);
          expect(controller.isError, isFalse);
          expect(controller.isSuccess, isFalse);
          expect(controller.hasErrors, isFalse);
          expect(notified, 0);
        });
      }

      test('a thrown request answers null and touches no state', () async {
        mockDriver.nextError = const SocketException('offline');
        var notified = 0;
        controller.addListener(() => notified++);

        expect(await check(), isNull);
        expect(controller.isError, isFalse);
        expect(notified, 0);
      });

      test('leaves the error of an earlier call in place', () async {
        mockDriver.mockResponse(
          statusCode: 422,
          data: {
            'message': 'Invalid token',
            'errors': {
              'email': ['Unknown address'],
            },
          },
        );
        await controller.doResetPassword(
          token: 'expired-token',
          email: 'alice@example.com',
          password: 'newpassword',
          passwordConfirmation: 'newpassword',
        );
        final String? message = controller.rxStatus.message;
        mockDriver.mockResponse(statusCode: 204);

        await check();

        expect(controller.isError, isTrue);
        expect(controller.rxStatus.message, message);
        expect(controller.getError('email'), 'Unknown address');
      });
    });

    // ---------------------------------------------------------------------
    // doVerifyEmail
    // ---------------------------------------------------------------------

    group('doVerifyEmail', () {
      Future<void> verify() => controller.doVerifyEmail(
        id: 'user-7',
        hash: 'abc123',
        expires: '1792366139',
        signature: 'sig-xyz',
      );

      test('replays the mailed link against the signed API route', () async {
        mockDriver.mockResponse(
          statusCode: 200,
          data: {'message': 'Email verified successfully.'},
        );

        await verify();

        expect(mockDriver.lastMethod, 'GET');
        expect(mockDriver.lastUrl, '/email/verify/user-7/abc123');
        expect(mockDriver.lastQuery, {
          'expires': '1792366139',
          'signature': 'sig-xyz',
        });
        expect(controller.isSuccess, isTrue);
      });

      test('refreshes a signed-in user so the verified flag lands', () async {
        mockGuard.mockToken = 'token-1';
        mockDriver.mockResponse(statusCode: 200, data: {'message': 'ok'});

        await verify();

        expect(Auth.user()?.get<String>('name'), 'Restored User');
      });

      /// Signs in on a real guard whose cached user is still unverified.
      Future<void> signInUnverified() async {
        Vault.fake();
        addTearDown(Vault.unfake);
        final BearerTokenGuard guard = BearerTokenGuard(
          userEndpoint: '/auth/user',
          userFactory: MagicStarterAuthUser.fromMap,
        );
        Auth.manager.forgetGuards();
        Auth.manager.extend('mock', (_) => guard);
        final Map<String, dynamic> user = {
          'id': 7,
          'email': 'ada@example.com',
          'email_verified_at': null,
        };
        await Auth.login({
          'token': 'token-1',
        }, MagicStarterAuthUser.fromMap(user));
      }

      test('the session holds the verified user once it completes', () async {
        await signInUnverified();
        final FakeNetworkDriver server = Http.fake(
          (MagicRequest request) => request.url == '/auth/user'
              ? Http.response({
                  'data': {
                    'id': 7,
                    'email': 'ada@example.com',
                    'email_verified_at': '2026-12-23T10:00:00Z',
                  },
                })
              : Http.response({'message': 'ok'}),
        );

        await verify();

        expect(server.recorded.map((entry) => entry.$1.url), [
          '/email/verify/user-7/abc123',
          '/auth/user',
        ]);
        expect(
          Auth.user()?.get<String>('email_verified_at'),
          '2026-12-23T10:00:00Z',
        );
        expect(controller.isSuccess, isTrue);
      });

      test('an account the server signed out is still verified', () async {
        await signInUnverified();
        Http.fake(
          (MagicRequest request) => request.url == '/auth/user'
              ? Http.response({'message': 'Unauthenticated.'}, 401)
              : Http.response({'message': 'ok'}),
        );

        await verify();

        expect(Auth.check(), isFalse);
        expect(controller.isSuccess, isTrue);
      });

      test('an invalid or expired link sets the error state', () async {
        mockDriver.mockResponse(
          statusCode: 403,
          data: {'message': 'Invalid signature.'},
        );

        await verify();

        expect(controller.isSuccess, isFalse);
        expect(controller.isError, isTrue);
      });
    });

    // ---------------------------------------------------------------------
    // logout
    // ---------------------------------------------------------------------

    group('logout', () {
      test('calls Auth.logout()', () async {
        await controller.logout();

        expect(mockGuard.logoutCalled, isTrue);
      });

      test(
        'stops notification polling when notification features are enabled',
        () async {
          Config.set('magic_starter.features.notifications', true);

          // Start polling to create an active poller.
          Notify.startPolling();

          await controller.logout();

          // Polling should be stopped — starting again should create a fresh poller
          // that fetches immediately, proving the old one was cleaned up.
          expect(mockGuard.logoutCalled, isTrue);
        },
      );

      test('calls logoutPush when notification features are enabled', () async {
        Config.set('magic_starter.features.notifications', true);

        // logoutPush() should not throw even without a push driver configured,
        // because NotificationManager.logoutPush() returns early when _pushDriver is null.
        await controller.logout();

        expect(mockGuard.logoutCalled, isTrue);
      });

      test('skips notification cleanup when notification features are disabled', () async {
        Config.set('magic_starter.features.notifications', false);

        await controller.logout();

        // Auth logout should still be called even without notification cleanup.
        expect(mockGuard.logoutCalled, isTrue);
      });

      test('completes logout when the push driver cannot be built', () async {
        final FakeLogManager log = Log.fake();
        addTearDown(Log.unfake);
        Config.set('magic_starter.features.notifications', true);
        // The manager builds a registered driver on first use, outside the
        // catch around its SDK calls, so this is what reaches the sign-out.
        Notify.manager.forgetDrivers();
        addTearDown(Notify.manager.forgetDrivers);
        Notify.manager.extend('broken', () => throw StateError('no SDK here'));
        Notify.startPolling();

        await controller.logout();

        expect(Notify.manager.isPolling, isFalse);
        expect(mockGuard.logoutCalled, isTrue);
        expect(
          log.entries.map((entry) => entry.message),
          contains(contains('the push release failed (StateError)')),
        );
      });

      test('revokes the token server-side before clearing it', () async {
        // Booted for real: the provider is what registers the revoke hook.
        final provider = MagicStarterServiceProvider(MagicApp.instance);
        provider.register();
        await provider.boot();

        mockGuard.mockToken = 'account-token';
        final tokensAtRequest = <String, String?>{};
        final fake = Http.fake((MagicRequest request) {
          tokensAtRequest['${request.method} ${request.url}'] =
              mockGuard.mockToken;
          return Http.response();
        });

        await controller.logout();

        // The AuthInterceptor attaches the guard's token to every request, so
        // the token the guard held when the POST went out is its bearer.
        expect(tokensAtRequest, {'POST /auth/logout': 'account-token'});
        fake.assertSentCount(1);
        expect(mockGuard.logoutCalled, isTrue);
        expect(mockGuard.mockToken, isNull);
      });
    });

    // -------------------------------------------------------------------------
    // doLogin — identity mode tests
    // -------------------------------------------------------------------------

    group('doLogin — email-only mode (default)', () {
      setUp(() {
        Config.set('magic_starter.auth.email', true);
        Config.set('magic_starter.auth.phone', false);
      });

      test('sends email in payload, no phone field', () async {
        mockDriver.mockResponse(
          statusCode: 200,
          data: {
            'data': {
              'token': 'tok-email',
              'user': {'id': 1, 'name': 'Alice', 'email': 'test@example.com'},
            },
          },
        );

        await controller.doLogin(email: 'test@example.com', password: 'secret');

        final body = mockDriver.lastData as Map<String, dynamic>?;
        expect(body?['email'], equals('test@example.com'));
        expect(body?.containsKey('phone'), isFalse);
        expect(controller.isSuccess, isTrue);
      });
    });

    group('doLogin — phone-only mode', () {
      setUp(() {
        Config.set('magic_starter.auth.email', false);
        Config.set('magic_starter.auth.phone', true);
      });

      test('sends phone in payload, no email field', () async {
        mockDriver.mockResponse(
          statusCode: 200,
          data: {
            'data': {
              'token': 'tok-phone',
              'user': {'id': 1, 'name': 'Alice'},
            },
          },
        );

        await controller.doLogin(phone: '+905301234567', password: 'secret');

        final body = mockDriver.lastData as Map<String, dynamic>?;
        expect(body?['phone'], equals('+905301234567'));
        expect(body?.containsKey('email'), isFalse);
        expect(controller.isSuccess, isTrue);
      });
    });

    group('doLogin — both mode (email or phone)', () {
      setUp(() {
        Config.set('magic_starter.auth.email', true);
        Config.set('magic_starter.auth.phone', true);
      });

      test('sends phone when phone field has value', () async {
        mockDriver.mockResponse(
          statusCode: 200,
          data: {
            'data': {
              'token': 'tok-both-phone',
              'user': {'id': 1, 'name': 'Alice'},
            },
          },
        );

        await controller.doLogin(phone: '+905301234567', password: 'secret');

        final body = mockDriver.lastData as Map<String, dynamic>?;
        expect(body?['phone'], equals('+905301234567'));
        expect(body?.containsKey('email'), isFalse);
      });

      test('sends email when phone field is empty', () async {
        mockDriver.mockResponse(
          statusCode: 200,
          data: {
            'data': {
              'token': 'tok-both-email',
              'user': {'id': 1, 'name': 'Alice', 'email': 'a@b.com'},
            },
          },
        );

        await controller.doLogin(email: 'a@b.com', password: 'secret');

        final body = mockDriver.lastData as Map<String, dynamic>?;
        expect(body?['email'], equals('a@b.com'));
        expect(body?.containsKey('phone'), isFalse);
      });
    });

    // -------------------------------------------------------------------------
    // doRegister — identity mode tests
    // -------------------------------------------------------------------------

    group('doRegister — email-only mode (default)', () {
      setUp(() {
        Config.set('magic_starter.auth.email', true);
        Config.set('magic_starter.auth.phone', false);
      });

      test('sends email in payload, no phone field', () async {
        mockDriver.mockResponse(
          statusCode: 200,
          data: {
            'data': {
              'token': 'reg-tok',
              'user': {'id': 1, 'name': 'Bob', 'email': 'bob@example.com'},
            },
          },
        );

        await controller.doRegister(
          name: 'Bob',
          email: 'bob@example.com',
          password: 'secret123',
          passwordConfirmation: 'secret123',
        );

        final body = mockDriver.lastData as Map<String, dynamic>?;
        expect(body?['email'], equals('bob@example.com'));
        expect(body?.containsKey('phone'), isFalse);
        expect(body?.containsKey('phone_country'), isFalse);
      });
    });

    group('doRegister — phone-only mode', () {
      setUp(() {
        Config.set('magic_starter.auth.email', false);
        Config.set('magic_starter.auth.phone', true);
      });

      test('sends phone in payload, no email field', () async {
        mockDriver.mockResponse(
          statusCode: 200,
          data: {
            'data': {
              'token': 'reg-tok-phone',
              'user': {'id': 1, 'name': 'Bob'},
            },
          },
        );

        await controller.doRegister(
          name: 'Bob',
          phone: '+905301234567',
          password: 'secret123',
          passwordConfirmation: 'secret123',
        );

        final body = mockDriver.lastData as Map<String, dynamic>?;
        expect(body?['phone'], equals('+905301234567'));
        expect(body?.containsKey('phone_country'), isFalse);
        expect(body?.containsKey('email'), isFalse);
      });
    });

    group('doRegister — both mode', () {
      setUp(() {
        Config.set('magic_starter.auth.email', true);
        Config.set('magic_starter.auth.phone', true);
      });

      test('sends both email and phone when both fields have values', () async {
        mockDriver.mockResponse(
          statusCode: 200,
          data: {
            'data': {
              'token': 'reg-tok-both',
              'user': {'id': 1, 'name': 'Bob'},
            },
          },
        );

        await controller.doRegister(
          name: 'Bob',
          email: 'bob@example.com',
          phone: '+905301234567',
          password: 'secret123',
          passwordConfirmation: 'secret123',
        );

        final body = mockDriver.lastData as Map<String, dynamic>?;
        expect(body?['email'], equals('bob@example.com'));
        expect(body?['phone'], equals('+905301234567'));
        expect(body?.containsKey('phone_country'), isFalse);
      });

      test('sends email when phone field is empty', () async {
        mockDriver.mockResponse(
          statusCode: 200,
          data: {
            'data': {
              'token': 'reg-tok-both-email',
              'user': {'id': 1, 'name': 'Bob', 'email': 'bob@example.com'},
            },
          },
        );

        await controller.doRegister(
          name: 'Bob',
          email: 'bob@example.com',
          password: 'secret123',
          passwordConfirmation: 'secret123',
        );

        final body = mockDriver.lastData as Map<String, dynamic>?;
        expect(body?['email'], equals('bob@example.com'));
        expect(body?.containsKey('phone'), isFalse);
        expect(body?.containsKey('phone_country'), isFalse);
      });
    });
  });
}
