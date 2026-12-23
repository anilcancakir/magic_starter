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

  void mockResponse({required int statusCode, dynamic data}) {
    nextResponse = MagicResponse(data: data ?? {}, statusCode: statusCode);
  }

  MagicResponse _respond(String method, String url, {dynamic data}) {
    lastMethod = method;
    lastUrl = url;
    lastData = data;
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

  @override
  Future<void> login(Map<String, dynamic> data, Authenticatable user) async {
    await loginGate;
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
  });
}
