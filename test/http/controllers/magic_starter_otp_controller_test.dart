import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

// ---------------------------------------------------------------------------
// Reuse MockNetworkDriver and MockGuard patterns from auth_controller_test
// ---------------------------------------------------------------------------

class MockNetworkDriver implements NetworkDriver {
  MagicResponse? nextResponse;

  String? lastMethod;
  String? lastUrl;
  dynamic lastData;
  Map<String, String>? lastHeaders;

  /// How many requests reached the driver.
  int requests = 0;

  /// Thrown instead of an answer, as a driver that fails outright does.
  Object? failure;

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

  MagicResponse _respond(String method, String url, {dynamic data}) {
    requests++;
    lastMethod = method;
    lastUrl = url;
    lastData = data;
    final Object? thrown = failure;
    if (thrown != null) throw thrown;

    return nextResponse ?? MagicResponse(data: {}, statusCode: 500);
  }

  @override
  void addInterceptor(MagicNetworkInterceptor interceptor) {}

  @override
  Future<MagicResponse> get(
    String url, {
    Map<String, dynamic>? query,
    Map<String, String>? headers,
  }) async => _respond('GET', url);

  @override
  Future<MagicResponse> post(
    String url, {
    dynamic data,
    Map<String, String>? headers,
  }) async {
    lastHeaders = headers;

    return _respond('POST', url, data: data);
  }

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

class MockGuard implements Guard {
  Authenticatable? _user;
  bool logoutCalled = false;
  Map<String, dynamic>? lastLoginData;
  String? mockToken = 'mock-token';

  /// Holds a login back until it completes, as storing the token does.
  Future<void>? loginGate;

  /// Thrown by a login, as a device that cannot store the token does.
  Object? loginFailure;

  @override
  Future<void> login(Map<String, dynamic> data, Authenticatable user) async {
    await loginGate;
    final Object? thrown = loginFailure;
    if (thrown != null) throw thrown;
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

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MagicStarterOtpController', () {
    late MockNetworkDriver mockDriver;

    /// Receives the revoke of a dropped session.
    late MockNetworkDriver revoker;
    late MockGuard mockGuard;
    late MagicStarterOtpController controller;

    setUp(() {
      // 1. Reset IoC container.
      MagicApp.reset();
      Magic.flush();

      // 2. Bind mock network driver for Http facade.
      mockDriver = MockNetworkDriver();
      Magic.singleton('network', () => mockDriver);

      // 3. Bind LogManager so Log.error() works in catch blocks.
      Magic.singleton('log', () => LogManager());

      // 4. Bind MockGuard for Auth facade.
      mockGuard = MockGuard();
      Magic.singleton('auth', () => AuthManager());
      Auth.manager.forgetGuards();
      Auth.manager.extend('mock', (_) => mockGuard);
      Config.set('auth.defaults.guard', 'mock');
      Config.set('auth.guards', {
        'mock': {'driver': 'mock'},
      });

      // 5. Bind MagicStarterManager.
      Magic.singleton('magic_starter', () => MagicStarterManager());

      // 6. Create controller.
      revoker = MockNetworkDriver()..mockResponse(statusCode: 200);
      controller = MagicStarterOtpController(driver: () => revoker);
    });

    tearDown(() {
      controller.dispose();
      Auth.manager.forgetGuards();
    });

    // -----------------------------------------------------------------------
    // Initial state
    // -----------------------------------------------------------------------

    test('initial state: starts on phoneInput step', () {
      expect(controller.step, OtpStep.phoneInput);
      expect(controller.isLoading, isFalse);
      expect(controller.isError, isFalse);
    });

    // -----------------------------------------------------------------------
    // sendOtp
    // -----------------------------------------------------------------------

    test('sendOtp — success: transitions to codeInput step', () async {
      mockDriver.mockResponse(statusCode: 200, data: {});

      await controller.sendOtp(phone: '+905301234567');

      expect(mockDriver.lastMethod, 'POST');
      expect(mockDriver.lastUrl, '/auth/otp/send');
      expect(
        (mockDriver.lastData as Map<String, dynamic>)['phone'],
        '+905301234567',
      );
      expect(controller.step, OtpStep.codeInput);
      expect(controller.isLoading, isFalse);
      expect(controller.isError, isFalse);
    });

    test('sendOtp: keeps how long the code works', () async {
      mockDriver.mockResponse(statusCode: 200, data: {'expires_in': 300});
      await controller.sendOtp(email: 'ayse@example.com');
      expect(controller.codeLifetime, const Duration(minutes: 5));

      // The first recipient's code still works.
      mockDriver.mockResponse(statusCode: 500, data: {});
      await controller.sendOtp(email: 'bora@example.com');
      expect(controller.codeLifetime, const Duration(minutes: 5));

      // An older backend does not say it.
      mockDriver.mockResponse(statusCode: 200, data: {'message': 'Sent'});
      await controller.sendOtp(email: 'cem@example.com');
      expect(controller.codeLifetime, isNull);
    });

    for (final (String name, void Function(MagicStarterOtpController) leave)
        in [
          ('resetToPhoneInput', (c) => c.resetToPhoneInput()),
          ('forgetRecipient', (c) => c.forgetRecipient()),
        ]) {
      test('$name: drops how long the code works', () async {
        mockDriver.mockResponse(statusCode: 200, data: {'expires_in': 300});
        await controller.sendOtp(email: 'ayse@example.com');

        leave(controller);

        expect(controller.codeLifetime, isNull);
      });
    }

    test('sendOtp — API error: sets error state', () async {
      mockDriver.mockResponse(
        statusCode: 422,
        data: {
          'message': 'The phone field is required.',
          'errors': {
            'phone': ['The phone field is required.'],
          },
        },
      );

      await controller.sendOtp(phone: '');

      expect(controller.step, OtpStep.phoneInput);
      expect(controller.isError, isTrue);
      expect(controller.isLoading, isFalse);
    });

    test('sendOtp — stores phone number for verifyOtp step', () async {
      mockDriver.mockResponse(statusCode: 200, data: {});

      await controller.sendOtp(phone: '+905301234567');

      expect(controller.phoneNumber, '+905301234567');
    });

    // -----------------------------------------------------------------------
    // verifyOtp
    // -----------------------------------------------------------------------

    test('verifyOtp — success: Auth.login called with token', () async {
      // Arrange — get to code_input step first.
      mockDriver.mockResponse(statusCode: 200, data: {});
      await controller.sendOtp(phone: '+905301234567');

      // The backend answers every token it issues as `{data: {user, token}}`.
      mockDriver.mockResponse(
        statusCode: 200,
        data: {
          'data': {
            'token': 'otp-auth-token-123',
            'user': {'id': 1, 'name': 'Test User', 'email': 'test@example.com'},
          },
          'message': 'Login successful',
        },
      );

      await controller.verifyOtp(phone: '+905301234567', code: '123456');

      expect(mockDriver.lastMethod, 'POST');
      expect(mockDriver.lastUrl, '/auth/otp/verify');
      expect(
        (mockDriver.lastData as Map<String, dynamic>)['phone'],
        '+905301234567',
      );
      expect((mockDriver.lastData as Map<String, dynamic>)['code'], '123456');
      expect(mockGuard.lastLoginData?['token'], 'otp-auth-token-123');
      expect(controller.isError, isFalse);
    });

    test('verifyOtp: a body without a token is an error, not a '
        'signed-out trip home', () async {
      mockDriver.mockResponse(statusCode: 200, data: {});
      await controller.sendOtp(phone: '+905301234567');

      mockDriver.mockResponse(statusCode: 200, data: {'message': 'OK'});

      await controller.verifyOtp(phone: '+905301234567', code: '123456');

      expect(controller.isError, isTrue);
      expect(mockGuard.check(), isFalse);
    });

    test(
      'verifyOtp — invalid code: sets error state, stays on code step',
      () async {
        // Arrange — get to code_input step first.
        mockDriver.mockResponse(statusCode: 200, data: {});
        await controller.sendOtp(phone: '+905301234567');

        mockDriver.mockResponse(
          statusCode: 422,
          data: {
            'message': 'The provided OTP code is invalid.',
            'errors': {
              'code': ['The provided OTP code is invalid.'],
            },
          },
        );

        await controller.verifyOtp(phone: '+905301234567', code: '000000');

        expect(controller.step, OtpStep.codeInput);
        expect(controller.isError, isTrue);
        expect(controller.isLoading, isFalse);
        // Auth.login must NOT have been called.
        expect(mockGuard.check(), isFalse);
      },
    );

    test('verifyOtp — expired code: sets error state', () async {
      // Arrange — get to code_input step first.
      mockDriver.mockResponse(statusCode: 200, data: {});
      await controller.sendOtp(phone: '+905301234567');

      mockDriver.mockResponse(
        statusCode: 422,
        data: {
          'message': 'The OTP code has expired.',
          'errors': {
            'code': ['The OTP code has expired.'],
          },
        },
      );

      await controller.verifyOtp(phone: '+905301234567', code: '111111');

      expect(controller.isError, isTrue);
      expect(controller.step, OtpStep.codeInput);
    });

    // -----------------------------------------------------------------------
    // resetToPhoneInput
    // -----------------------------------------------------------------------

    test(
      'resetToPhoneInput: returns to phoneInput step and clears error',
      () async {
        // Arrange — advance to code step.
        mockDriver.mockResponse(statusCode: 200, data: {});
        await controller.sendOtp(phone: '+905301234567');
        expect(controller.step, OtpStep.codeInput);

        controller.resetToPhoneInput();

        expect(controller.step, OtpStep.phoneInput);
      },
    );

    // -----------------------------------------------------------------------
    // Email channel
    // -----------------------------------------------------------------------

    test('sendOtp: an email address is the only recipient sent', () async {
      mockDriver.mockResponse(statusCode: 200, data: {});

      await controller.sendOtp(email: 'ayse@example.com');

      expect(mockDriver.lastUrl, '/auth/otp/send');
      expect(mockDriver.lastData, {'email': 'ayse@example.com'});
      expect(controller.step, OtpStep.codeInput);
      expect(controller.email, 'ayse@example.com');
      expect(controller.phoneNumber, isNull);
    });

    test('sendOtp: a phone number is sent as before, alone', () async {
      mockDriver.mockResponse(statusCode: 200, data: {});

      await controller.sendOtp(phone: '+905301234567');

      expect(mockDriver.lastData, {'phone': '+905301234567'});
      expect(controller.email, isNull);
    });

    test('sendOtp: the next recipient replaces the other channel', () async {
      mockDriver.mockResponse(statusCode: 200, data: {});

      await controller.sendOtp(phone: '+905301234567');
      await controller.sendOtp(email: 'ayse@example.com');

      expect(controller.phoneNumber, isNull);
      expect(controller.email, 'ayse@example.com');

      await controller.sendOtp(phone: '+905301234567');

      expect(controller.phoneNumber, '+905301234567');
      expect(controller.email, isNull);
    });

    test('sendOtp: a refused send keeps the recipient before it', () async {
      mockDriver.mockResponse(statusCode: 200, data: {});
      await controller.sendOtp(phone: '+905301234567');

      mockDriver.mockResponse(statusCode: 429, data: {'message': 'Wait.'});
      await controller.sendOtp(email: 'ayse@example.com');

      expect(controller.phoneNumber, '+905301234567');
      expect(controller.email, isNull);
      expect(controller.step, OtpStep.codeInput);
    });

    for (final (String name, void Function() leave) in [
      ('forgetRecipient', () => controller.forgetRecipient()),
      ('resetToPhoneInput', () => controller.resetToPhoneInput()),
      ('dispose', () => controller.dispose()),
    ]) {
      test('sendOtp: an answer after $name is dropped', () async {
        mockDriver.mockResponse(statusCode: 200, data: {});

        final Future<void> request = controller.sendOtp(
          email: 'ayse@example.com',
        );
        leave();
        await expectLater(request, completes);

        expect(controller.step, OtpStep.phoneInput);
        expect(controller.email, isNull);
      });
    }

    test('sendOtp: a dropped send does not hold up the next one', () async {
      mockDriver.mockResponse(statusCode: 200, data: {});
      final Future<void> dropped = controller.sendOtp(
        email: 'ayse@example.com',
      );
      controller.resetToPhoneInput();

      final Future<void> next = controller.sendOtp(phone: '+905301234567');
      await dropped;
      await next;

      expect(controller.phoneNumber, '+905301234567');
      expect(controller.step, OtpStep.codeInput);
    });

    test('verifyOtp: a refusal after forgetRecipient sets no error', () async {
      mockDriver.mockResponse(statusCode: 200, data: {});
      await controller.sendOtp(email: 'ayse@example.com');
      mockDriver.mockResponse(statusCode: 401, data: {'message': 'Invalid.'});

      final Future<void> request = controller.verifyOtp(code: '123456');
      controller.forgetRecipient();
      await request;

      expect(controller.isError, isFalse);
    });

    test('verifyOtp: a session answered after Back signs nobody in', () async {
      mockDriver.mockResponse(statusCode: 200, data: {});
      await controller.sendOtp(email: 'ayse@example.com');
      mockDriver.mockResponse(
        statusCode: 200,
        data: {
          'data': {
            'token': 'late',
            'user': {'id': 1, 'name': 'Ayse'},
          },
        },
      );

      final Future<void> request = controller.verifyOtp(code: '123456');
      controller.resetToPhoneInput();
      await request;

      expect(mockGuard.check(), isFalse);
      expect(controller.email, 'ayse@example.com');
      expect(revoker.lastUrl, '/auth/logout');
      expect(revoker.lastHeaders, {'Authorization': 'Bearer late'});
    });

    test('resetToPhoneInput: Back waits for a sign-in under way', () async {
      mockDriver.mockResponse(statusCode: 200, data: {});
      await controller.sendOtp(email: 'ayse@example.com');
      mockDriver.mockResponse(
        statusCode: 200,
        data: {
          'data': {
            'token': 'accepted',
            'user': {'id': 1, 'name': 'Ayse'},
          },
        },
      );
      final Completer<void> storing = Completer<void>();
      mockGuard.loginGate = storing.future;

      final Future<void> request = controller.verifyOtp(code: '123456');
      await pumpEventQueue();
      controller.resetToPhoneInput();
      expect(controller.step, OtpStep.codeInput);
      expect(controller.isLoading, isTrue);

      storing.complete();
      await request;
      expect(mockGuard.check(), isTrue);
      expect(controller.isSuccess, isTrue);
      expect(revoker.lastUrl, isNull);

      // The next attempt is free again.
      mockDriver.mockResponse(statusCode: 200, data: {});
      await controller.sendOtp(email: 'zeynep@example.com');
      controller.resetToPhoneInput();
      expect(controller.step, OtpStep.phoneInput);
    });

    test('resetToPhoneInput: an older sign-in does not free Back', () async {
      const Map<String, dynamic> session = {
        'data': {
          'token': 'accepted',
          'user': {'id': 1, 'name': 'Ayse'},
        },
      };
      mockDriver.mockResponse(statusCode: 200, data: {});
      await controller.sendOtp(email: 'ayse@example.com');
      final Completer<void> storingFirst = Completer<void>();
      mockGuard.loginGate = storingFirst.future;
      mockDriver.mockResponse(statusCode: 200, data: session);
      final Future<void> first = controller.verifyOtp(code: '123456');
      await pumpEventQueue();
      controller.forgetRecipient();

      mockDriver.mockResponse(statusCode: 200, data: {});
      await controller.sendOtp(email: 'zeynep@example.com');
      final Completer<void> storingSecond = Completer<void>();
      mockGuard.loginGate = storingSecond.future;
      mockDriver.mockResponse(statusCode: 200, data: session);
      final Future<void> second = controller.verifyOtp(code: '654321');
      await pumpEventQueue();

      storingFirst.complete();
      await first;
      controller.resetToPhoneInput();
      expect(controller.step, OtpStep.codeInput);

      storingSecond.complete();
      await second;
      expect(controller.isSuccess, isTrue);
    });

    test('forgetRecipient: the next person starts on step one', () async {
      mockDriver.mockResponse(statusCode: 200, data: {});
      await controller.sendOtp(email: 'ayse@example.com');

      controller.forgetRecipient();

      expect(controller.step, OtpStep.phoneInput);
      expect(controller.email, isNull);
      expect(controller.phoneNumber, isNull);
    });

    test('sendOtp: both recipients or neither is refused', () async {
      await expectLater(
        controller.sendOtp(phone: '+905301234567', email: 'ayse@example.com'),
        throwsA(isA<AssertionError>()),
      );
      await expectLater(controller.sendOtp(), throwsA(isA<AssertionError>()));

      expect(mockDriver.lastUrl, isNull);
    });

    test('verifyOtp: the remembered email goes with the code', () async {
      mockDriver.mockResponse(statusCode: 200, data: {});
      await controller.sendOtp(email: 'ayse@example.com');

      await controller.verifyOtp(code: '123456');

      expect(mockDriver.lastUrl, '/auth/otp/verify');
      expect(mockDriver.lastData, {
        'email': 'ayse@example.com',
        'code': '123456',
      });

      // An empty phone falls back to the remembered recipient, as it always did.
      await controller.verifyOtp(phone: '', code: '123456');

      expect(mockDriver.lastData, {
        'email': 'ayse@example.com',
        'code': '123456',
      });
    });

    test('verifyOtp: a supplied email and name are sent', () async {
      await controller.verifyOtp(
        email: 'mehmet@example.com',
        code: '123456',
        name: 'Mehmet',
      );

      expect(mockDriver.lastData, {
        'email': 'mehmet@example.com',
        'code': '123456',
        'name': 'Mehmet',
      });
    });

    test('verifyOtp: a phone call sends the same payload as before', () async {
      mockDriver.mockResponse(statusCode: 200, data: {});
      await controller.sendOtp(phone: '+905301234567');

      await controller.verifyOtp(phone: '+905301234567', code: '123456');

      expect(mockDriver.lastData, {'phone': '+905301234567', 'code': '123456'});
    });

    test(
      'verifyOtp: a sign-in leaves no address for the next person',
      () async {
        mockDriver.mockResponse(statusCode: 200, data: {});
        await controller.sendOtp(email: 'ayse@example.com');
        mockDriver.mockResponse(
          statusCode: 200,
          data: {'two_factor': true, 'two_factor_token': 'challenge'},
        );

        await controller.verifyOtp(code: '123456');

        expect(controller.step, OtpStep.phoneInput);
        expect(controller.email, isNull);
        expect(controller.phoneNumber, isNull);
      },
    );

    test('verifyOtp: both recipients are refused', () async {
      await expectLater(
        controller.verifyOtp(
          phone: '+905301234567',
          email: 'ayse@example.com',
          code: '123456',
        ),
        throwsA(isA<AssertionError>()),
      );

      expect(mockDriver.lastUrl, isNull);
    });

    for (final (int status, String message) in [
      (401, 'The code is invalid.'),
      (404, 'No account holds this address.'),
      (409, 'Confirm this address first.'),
      (429, 'Wait 30 seconds.'),
    ]) {
      test('verifyOtp: a $status shows the server message on the code '
          'step', () async {
        mockDriver.mockResponse(statusCode: 200, data: {});
        await controller.sendOtp(email: 'ayse@example.com');

        mockDriver.mockResponse(statusCode: status, data: {'message': message});
        await controller.verifyOtp(code: '123456');

        expect(controller.rxStatus.message, message);
        expect(controller.step, OtpStep.codeInput);
        expect(mockGuard.check(), isFalse);
      });
    }

    for (final (String name, int status, Map<String, dynamic> body, String why)
        in [
          (
            "the framework's 429",
            429,
            {'message': 'Too Many Attempts.'},
            'Too many attempts. Please wait a moment and try again.',
          ),
          (
            'a switched-off feature',
            503,
            {'code': 'feature_switched_off', 'message': 'Back at noon.'},
            'Back at noon.',
          ),
        ]) {
      test('$name shows why on both steps', () async {
        mockDriver.mockResponse(statusCode: status, data: body);
        await controller.sendOtp(email: 'ayse@example.com');
        expect(controller.rxStatus.message, why);

        await controller.verifyOtp(email: 'ayse@example.com', code: '123456');
        expect(controller.rxStatus.message, why);
      });
    }

    test('sendOtp: a 429 shows the server message on step one', () async {
      mockDriver.mockResponse(
        statusCode: 429,
        data: {'message': 'Wait before asking again.'},
      );

      await controller.sendOtp(email: 'ayse@example.com');

      expect(controller.rxStatus.message, 'Wait before asking again.');
      expect(controller.step, OtpStep.phoneInput);
    });

    test('verifyOtp: a two-factor answer signs nobody in yet', () async {
      mockDriver.mockResponse(statusCode: 200, data: {});
      await controller.sendOtp(email: 'ayse@example.com');

      mockDriver.mockResponse(
        statusCode: 200,
        data: {'two_factor': true, 'two_factor_token': 'challenge'},
      );
      await controller.verifyOtp(code: '123456');

      expect(controller.isError, isFalse);
      expect(mockGuard.check(), isFalse);
    });

    test(
      'verifyOtp: a signed-in device is still answered by Http.fake',
      () async {
        mockGuard.setUser(
          MagicStarterAuthUser.fromMap({'id': 7, 'is_guest': true}),
        );
        final FakeNetworkDriver server = Http.fake(
          (MagicRequest request) => Http.response({'message': 'Wrong.'}, 401),
        );
        addTearDown(Http.unfake);
        // The default driver, as an app's own test builds it.
        final MagicStarterOtpController guest = MagicStarterOtpController();
        addTearDown(guest.dispose);

        await guest.verifyOtp(email: 'ayse@example.com', code: '000000');

        expect(server.recorded.map((entry) => entry.$1.url), [
          '/auth/otp/verify',
        ]);
        expect(guest.lastFailure, MagicStarterOtpFailure.invalidCode);
        expect(mockGuard.check(), isTrue);
      },
    );

    // -----------------------------------------------------------------------
    // Resend countdown
    // -----------------------------------------------------------------------

    group('extra sign-up fields', () {
      test('go along with the code', () async {
        mockDriver.mockResponse(statusCode: 401);

        await controller.verifyOtp(
          email: 'bob@example.com',
          code: '123456',
          extra: {'referral_code': 'ABC', 'source': null},
        );

        expect(mockDriver.lastUrl, '/auth/otp/verify');
        expect(mockDriver.lastData, {
          'referral_code': 'ABC',
          'email': 'bob@example.com',
          'code': '123456',
        });
      });

      test('a key the starter sends itself is refused', () async {
        for (final String key in const ['email', 'phone', 'code', 'name']) {
          await expectLater(
            controller.verifyOtp(
              email: 'bob@example.com',
              code: '123456',
              extra: {key: 'other'},
            ),
            throwsAssertionError,
            reason: key,
          );
        }

        expect(mockDriver.lastUrl, isNull);
      });

      test('stay behind when a code cannot create an account', () async {
        Config.set('magic_starter.features.remote_config', true);
        addTearDown(() {
          Config.set('magic_starter.features.remote_config', false);
          MagicStarterRemoteConfig.resetForTesting();
        });
        mockDriver.mockResponse(
          statusCode: 200,
          data: {
            'features': {'otp_registration': false},
          },
        );
        MagicStarterRemoteConfig.instance.start();
        await pumpEventQueue();
        mockDriver.mockResponse(statusCode: 401);

        await controller.verifyOtp(
          email: 'bob@example.com',
          code: '123456',
          extra: {'referral_code': 'ABC'},
        );

        expect(mockDriver.lastData, {
          'email': 'bob@example.com',
          'code': '123456',
        });
      });
    });

    group('resend countdown', () {
      /// The countdown runs on a real `Timer`, so each case runs on the widget
      /// tester's fake clock and leaves the flow before it ends.
      Future<void> passSeconds(WidgetTester tester, int seconds) =>
          tester.pump(Duration(seconds: seconds));

      testWidgets('a sent code starts it from the config, down to 0', (
        tester,
      ) async {
        mockDriver.mockResponse(statusCode: 200);

        await controller.sendOtp(email: 'ayse@example.com');

        expect(controller.resendCountdown.value, 30);
        await passSeconds(tester, 29);
        expect(controller.resendCountdown.value, 1);
        await passSeconds(tester, 1);
        expect(controller.resendCountdown.value, 0);
      });

      testWidgets('reads magic_starter.otp.resend_seconds', (tester) async {
        Config.set('magic_starter.otp.resend_seconds', 45);
        addTearDown(() => Config.set('magic_starter.otp.resend_seconds', null));
        mockDriver.mockResponse(statusCode: 200);

        await controller.sendOtp(phone: '+905301234567');

        expect(controller.resendCountdown.value, 45);
        controller.forgetRecipient();
      });

      testWidgets('a 429 starts it from its Retry-After', (tester) async {
        mockDriver.mockResponse(
          statusCode: 429,
          headers: {'retry-after': '12'},
        );

        await controller.sendOtp(email: 'ayse@example.com');

        expect(controller.resendCountdown.value, 12);
        controller.forgetRecipient();
      });

      for (final (String name, int status, Map<String, String> headers) in [
        ('a 422', 422, const <String, String>{}),
        ('a 500', 500, const <String, String>{}),
        ('a 429 that names no wait', 429, const <String, String>{}),
        ('a 503 with a Retry-After', 503, const {'retry-after': '12'}),
      ]) {
        testWidgets('$name leaves it at 0', (tester) async {
          mockDriver.mockResponse(statusCode: status, headers: headers);

          await controller.sendOtp(email: 'ayse@example.com');

          expect(controller.resendCountdown.value, 0);
        });
      }

      testWidgets('a resend to the same recipient sends nothing', (
        tester,
      ) async {
        mockDriver.mockResponse(statusCode: 200);
        await controller.sendOtp(email: 'ayse@example.com');
        await passSeconds(tester, 5);

        // The server limits the lower-cased address.
        await controller.sendOtp(email: 'Ayse@Example.com');

        expect(mockDriver.requests, 1);
        expect(controller.rxStatus.message, contains('Too many attempts'));
        expect(controller.lastFailure, MagicStarterOtpFailure.throttled);
        expect(controller.lastRetryAfter, const Duration(seconds: 25));
        expect(controller.step, OtpStep.codeInput);
        controller.forgetRecipient();
      });

      testWidgets('a send to another recipient is not held back', (
        tester,
      ) async {
        mockDriver.mockResponse(statusCode: 200);
        await controller.sendOtp(email: 'ayse@example.com');
        await passSeconds(tester, 5);

        await controller.sendOtp(phone: '+905301234567');

        expect(mockDriver.requests, 2);
        expect(controller.resendCountdown.value, 30);

        // Now the phone is the recipient that has to wait.
        await controller.sendOtp(phone: '+905301234567');
        expect(mockDriver.requests, 2);
        controller.forgetRecipient();
      });

      testWidgets('a refused send to another recipient keeps the wait of '
          'the last one', (tester) async {
        mockDriver.mockResponse(statusCode: 200);
        await controller.sendOtp(email: 'ayse@example.com');
        mockDriver.mockResponse(statusCode: 500);

        await controller.sendOtp(phone: '+905301234567');
        await controller.sendOtp(email: 'ayse@example.com');

        expect(mockDriver.requests, 2);
        controller.forgetRecipient();
      });

      testWidgets('a 429 on verify does not start it', (tester) async {
        mockDriver.mockResponse(
          statusCode: 429,
          headers: {'retry-after': '40'},
        );

        await controller.verifyOtp(email: 'ayse@example.com', code: '123456');

        expect(controller.lastFailure, MagicStarterOtpFailure.throttled);
        expect(controller.lastRetryAfter, const Duration(seconds: 40));
        expect(controller.resendCountdown.value, 0);
      });

      for (final (String name, void Function() leave) in [
        ('forgetRecipient', () => controller.forgetRecipient()),
        ('resetToPhoneInput', () => controller.resetToPhoneInput()),
      ]) {
        testWidgets('$name stops it, so the next send starts fresh', (
          tester,
        ) async {
          mockDriver.mockResponse(statusCode: 200);
          await controller.sendOtp(email: 'ayse@example.com');

          leave();

          expect(controller.resendCountdown.value, 0);
          await controller.sendOtp(email: 'ayse@example.com');
          expect(mockDriver.requests, 2);
          controller.forgetRecipient();
        });

        testWidgets('an answer after $name starts no countdown', (
          tester,
        ) async {
          for (final (int status, Map<String, String> headers) in [
            (200, const <String, String>{}),
            (429, const {'retry-after': '12'}),
          ]) {
            mockDriver.mockResponse(statusCode: status, headers: headers);
            final Future<void> request = controller.sendOtp(
              email: 'ayse@example.com',
            );
            leave();
            await request;

            expect(controller.resendCountdown.value, 0);
            expect(controller.lastFailure, isNull);
          }
        });
      }

      testWidgets('its ticks and forgetRecipient notify no listener of the '
          'controller', (tester) async {
        mockDriver.mockResponse(statusCode: 200);
        await controller.sendOtp(email: 'ayse@example.com');
        int notified = 0;
        controller.addListener(() => notified++);

        await passSeconds(tester, 3);
        controller.forgetRecipient();

        expect(controller.resendCountdown.value, 0);
        expect(notified, 0);
      });

      /// Freezes the clock [away] from the instant a code went out, which is
      /// what a suspended app comes back to: time passed, no tick ran.
      for (final (String name, Duration away, int left) in [
        ('40 seconds away', const Duration(seconds: 40), 0),
        ('20 seconds away', const Duration(seconds: 20), 10),
        ('a clock moved back an hour', const Duration(hours: -1), 29),
      ]) {
        testWidgets('after $name the next tick reads $left', (tester) async {
          final Carbon sent = Carbon.now();
          Carbon.setTestNow(sent);
          addTearDown(Carbon.setTestNow);
          mockDriver.mockResponse(statusCode: 200);
          await controller.sendOtp(email: 'ayse@example.com');

          Carbon.setTestNow(sent.addSeconds(away.inSeconds));
          await passSeconds(tester, 1);

          expect(controller.resendCountdown.value, left);
          controller.forgetRecipient();
        });
      }

      testWidgets('a stop reads 0 at once and tells its listeners after '
          'the call', (tester) async {
        mockDriver.mockResponse(statusCode: 200);
        await controller.sendOtp(email: 'ayse@example.com');
        final List<int> heard = [];
        controller.resendCountdown.addListener(
          () => heard.add(controller.resendCountdown.value),
        );

        // A page leaving calls this while the widget tree is locked.
        controller.forgetRecipient();

        expect(controller.resendCountdown.value, 0);
        expect(heard, isEmpty);
        await tester.pump();
        expect(heard, [0]);
      });
    });

    // -----------------------------------------------------------------------
    // Failure kinds
    // -----------------------------------------------------------------------

    group('lastFailure', () {
      for (final (
            String name,
            int status,
            Map<String, dynamic> body,
            MagicStarterOtpFailure kind,
          )
          in [
            (
              'a 401',
              401,
              <String, dynamic>{},
              MagicStarterOtpFailure.invalidCode,
            ),
            (
              'a 429',
              429,
              <String, dynamic>{},
              MagicStarterOtpFailure.throttled,
            ),
            (
              'a 409',
              409,
              <String, dynamic>{'code': 'account_unverified'},
              MagicStarterOtpFailure.refused,
            ),
            (
              'a 500',
              500,
              <String, dynamic>{},
              MagicStarterOtpFailure.unavailable,
            ),
            (
              'no connection',
              0,
              <String, dynamic>{},
              MagicStarterOtpFailure.unavailable,
            ),
            (
              'an answer without a session',
              200,
              <String, dynamic>{'message': 'OK'},
              MagicStarterOtpFailure.notCompleted,
            ),
          ]) {
        test('verifyOtp: $name is ${kind.name}', () async {
          mockDriver.mockResponse(statusCode: status, data: body);

          await controller.verifyOtp(email: 'ayse@example.com', code: '123456');

          expect(controller.lastFailure, kind);
          expect(controller.isError, isTrue);
        });
      }

      test('verifyOtp: a thrown exception is unavailable', () async {
        mockDriver.failure = StateError('boom');

        await controller.verifyOtp(email: 'ayse@example.com', code: '123456');

        expect(controller.lastFailure, MagicStarterOtpFailure.unavailable);
      });

      test(
        'verifyOtp: a session that cannot be stored is notCompleted',
        () async {
          mockGuard.loginFailure = StateError('the vault is locked');
          mockDriver.mockResponse(
            statusCode: 200,
            data: {
              'data': {
                'token': 'token-1',
                'user': {'id': 1, 'name': 'Ayse'},
              },
            },
          );

          await controller.verifyOtp(email: 'ayse@example.com', code: '123456');

          expect(controller.lastFailure, MagicStarterOtpFailure.notCompleted);
          expect(
            controller.rxStatus.message,
            'magic_starter.otp.not_completed',
          );
        },
      );

      test('verifyOtp: a 200 that is not an object is notCompleted', () async {
        mockDriver.mockResponse(statusCode: 200, data: <Object>[]);

        await controller.verifyOtp(email: 'ayse@example.com', code: '123456');

        expect(controller.lastFailure, MagicStarterOtpFailure.notCompleted);
        expect(controller.rxStatus.message, 'magic_starter.otp.not_completed');
      });

      for (final (String name, Object body) in [
        ('without a session', <String, dynamic>{'message': 'OK'}),
        ('that is not an object', <Object>[]),
      ]) {
        test('a listener can go back to step 1 on a 200 $name', () async {
          mockDriver.mockResponse(statusCode: 200, data: {});
          await controller.sendOtp(email: 'ayse@example.com');
          controller.addListener(() {
            if (controller.isError) controller.resetToPhoneInput();
          });
          mockDriver.mockResponse(statusCode: 200, data: body);

          await controller.verifyOtp(code: '123456');

          expect(controller.step, OtpStep.phoneInput);
          expect(controller.isError, isFalse);
        });
      }

      test('verifyOtp: a 429 keeps its Retry-After', () async {
        mockDriver.mockResponse(
          statusCode: 429,
          headers: {'Retry-After': '40'},
        );

        await controller.verifyOtp(email: 'ayse@example.com', code: '123456');

        expect(controller.lastRetryAfter, const Duration(seconds: 40));
        expect(controller.lastRefusalCode, isNull);
      });

      test('verifyOtp: a 409 keeps its code', () async {
        mockDriver.mockResponse(
          statusCode: 409,
          data: {'message': 'Use another way in.', 'code': 'account_owned'},
        );

        await controller.verifyOtp(email: 'ayse@example.com', code: '123456');

        expect(controller.lastRefusalCode, 'account_owned');
        expect(controller.lastRetryAfter, isNull);
      });

      test('verifyOtp: a 422 goes to the field errors, with no kind', () async {
        mockDriver.mockResponse(
          statusCode: 422,
          data: {
            'message': 'The code field is required.',
            'errors': {
              'code': ['The code field is required.'],
            },
          },
        );

        await controller.verifyOtp(email: 'ayse@example.com', code: '');

        expect(controller.lastFailure, isNull);
        expect(controller.hasError('code'), isTrue);
      });

      test('sendOtp: a 429 is throttled', () async {
        mockDriver.mockResponse(statusCode: 429);

        await controller.sendOtp(email: 'ayse@example.com');

        expect(controller.lastFailure, MagicStarterOtpFailure.throttled);
        expect(controller.lastRetryAfter, isNull);
      });

      for (final int status in [401, 409, 500]) {
        test('sendOtp: a $status is unavailable', () async {
          mockDriver.mockResponse(
            statusCode: status,
            data: {'code': 'feature_switched_off'},
          );

          await controller.sendOtp(email: 'ayse@example.com');

          expect(controller.lastFailure, MagicStarterOtpFailure.unavailable);
          expect(controller.lastRefusalCode, isNull);
        });
      }

      test('sendOtp: a thrown exception is unavailable', () async {
        mockDriver.failure = StateError('boom');

        await controller.sendOtp(email: 'ayse@example.com');

        expect(controller.lastFailure, MagicStarterOtpFailure.unavailable);
      });

      test('is set when the listeners hear of the error', () async {
        final List<MagicStarterOtpFailure?> seen = [];
        controller.addListener(() {
          if (controller.isError) seen.add(controller.lastFailure);
        });
        mockDriver.mockResponse(statusCode: 401);

        await controller.verifyOtp(email: 'ayse@example.com', code: '123456');

        expect(seen, [MagicStarterOtpFailure.invalidCode]);
      });

      /// Leaves all three kinds of detail behind, one refusal at a time.
      Future<void> refuse(int status) async {
        mockDriver.mockResponse(
          statusCode: status,
          data: {'code': 'account_owned'},
          headers: {'retry-after': '40'},
        );
        await controller.verifyOtp(email: 'ayse@example.com', code: '123456');
        expect(controller.lastFailure, isNotNull);
      }

      void expectCleared() {
        expect(controller.lastFailure, isNull);
        expect(controller.lastRetryAfter, isNull);
        expect(controller.lastRefusalCode, isNull);
      }

      for (final (String name, Future<void> Function() next) in [
        ('sendOtp', () => controller.sendOtp(email: 'zeynep@example.com')),
        (
          'verifyOtp',
          () => controller.verifyOtp(email: 'ayse@example.com', code: '1'),
        ),
        ('resetToPhoneInput', () async => controller.resetToPhoneInput()),
        ('forgetRecipient', () async => controller.forgetRecipient()),
      ]) {
        for (final int status in [409, 429]) {
          test('$name clears what a $status left', () async {
            await refuse(status);
            mockDriver.mockResponse(statusCode: 204);

            await next();

            // A verify answered 204 carries no session: that is its own
            // failure, so only the details of the old one have to be gone.
            if (name == 'verifyOtp') {
              expect(
                controller.lastFailure,
                MagicStarterOtpFailure.notCompleted,
              );
              expect(controller.lastRetryAfter, isNull);
              expect(controller.lastRefusalCode, isNull);
            } else {
              expectCleared();
            }
          });
        }
      }
    });
  });
}
