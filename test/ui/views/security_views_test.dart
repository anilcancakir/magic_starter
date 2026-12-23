import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:magic_starter/src/ui/views/settings/security/magic_starter_two_factor_view.dart';
import 'package:magic_starter/src/ui/views/settings/security/magic_starter_password_view.dart';
import 'package:magic_starter/src/ui/views/settings/security/magic_starter_sessions_view.dart';

// ---------------------------------------------------------------------------
// Mock NetworkDriver — intercepts all Http facade calls. Supports a small
// response queue so multi-request flows (e.g. session load) resolve in order.
// ---------------------------------------------------------------------------

class MockNetworkDriver implements NetworkDriver {
  final List<MagicResponse> _queue = <MagicResponse>[];

  String? lastMethod;
  String? lastUrl;
  dynamic lastData;

  void mockResponse({required int statusCode, dynamic data}) {
    _queue.add(
      MagicResponse(data: data ?? <String, dynamic>{}, statusCode: statusCode),
    );
  }

  void enqueue(MagicResponse response) => _queue.add(response);

  MagicResponse _respond(String method, String url, {dynamic data}) {
    lastMethod = method;
    lastUrl = url;
    lastData = data;

    if (_queue.isNotEmpty) {
      return _queue.removeAt(0);
    }

    return MagicResponse(data: <String, dynamic>{}, statusCode: 500);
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
// Mock Guard — configurable authenticated user state for security views.
// ---------------------------------------------------------------------------

class MockGuard implements Guard {
  Map<String, dynamic>? _userData;
  String? _token = 'mock-token';

  void setUserWithTwoFactorDisabled() {
    _userData = <String, dynamic>{
      'id': 1,
      'name': 'Alice',
      'email': 'alice@example.com',
      'email_verified_at': '2025-01-15T10:00:00.000000Z',
      'two_factor_enabled': false,
    };
  }

  /// An account created through a provider: no password, 2FA confirmed.
  void setPasswordlessUser() {
    _userData = <String, dynamic>{
      'id': 1,
      'name': 'Alice',
      'email': 'alice@example.com',
      'has_password': false,
      'two_factor_enabled': true,
    };
  }

  /// Runs on every [restore], so a test can move the account on the way the
  /// backend would.
  void Function()? onRestore;

  void setUserWithTwoFactorEnabled() {
    _userData = <String, dynamic>{
      'id': 1,
      'name': 'Alice',
      'email': 'alice@example.com',
      'email_verified_at': '2025-01-15T10:00:00.000000Z',
      'two_factor_enabled': true,
    };
  }

  @override
  Future<void> login(Map<String, dynamic> data, Authenticatable user) async {
    _token = data['token'] as String?;
  }

  @override
  Future<void> logout() async {
    _userData = null;
    _token = null;
  }

  @override
  bool check() => _userData != null;

  @override
  bool get guest => !check();

  @override
  T? user<T extends Model>() {
    if (_userData == null) return null;

    return MagicStarterAuthUser.fromMap(_userData!) as T?;
  }

  @override
  dynamic id() => _userData?['id'];

  @override
  void setUser(Authenticatable user) {}

  @override
  Future<bool> hasToken() async => _token != null;

  @override
  Future<String?> getToken() async => _token;

  @override
  Future<bool> refreshToken() async => true;

  @override
  Future<void> restore() async => onRestore?.call();

  @override
  ValueNotifier<int> get stateNotifier => ValueNotifier<int>(0);
}

// ---------------------------------------------------------------------------
// Test Suite
// ---------------------------------------------------------------------------

void main() {
  Widget wrap(Widget widget) {
    return MaterialApp(
      builder: (context, child) =>
          WindTheme(data: WindThemeData(), child: child!),
      home: Scaffold(body: widget),
    );
  }

  late MockNetworkDriver mockDriver;
  late MockGuard mockGuard;

  void bootMagic() {
    MagicApp.reset();
    Magic.flush();

    mockDriver = MockNetworkDriver();
    Magic.singleton('network', () => mockDriver);

    Magic.singleton('log', () => LogManager());
    Config.set('logging', <String, dynamic>{
      'default': 'console',
      'channels': <String, dynamic>{
        'console': <String, dynamic>{'driver': 'console', 'level': 'debug'},
      },
    });

    mockGuard = MockGuard();
    Magic.singleton('auth', () => AuthManager());
    Auth.manager.forgetGuards();
    Auth.manager.extend('mock', (_) => mockGuard);
    Config.set('auth.defaults.guard', 'mock');
    Config.set('auth.guards', <String, dynamic>{
      'mock': <String, dynamic>{'driver': 'mock'},
    });
    mockGuard.setUserWithTwoFactorDisabled();

    Config.set('magic_starter.features.two_factor', true);
    Config.set('magic_starter.features.sessions', true);

    Magic.singleton('magic_starter', () => MagicStarterManager());
    Magic.put(MagicStarterProfileController());

    Gate.flush();
    Gate.define('starter.update-password', (user, [_]) => true);
    Gate.define('starter.manage-two-factor', (user, [_]) => true);
    Gate.define('starter.logout-sessions', (user, [_]) => true);
    Gate.define('starter.delete-account', (user, [_]) => true);
  }

  setUp(bootMagic);

  tearDown(() {
    Auth.manager.forgetGuards();
    Gate.flush();
    Config.set('magic_starter.routes.account_deletion', null);
    Config.set('magic_starter.account.allow_immediate_deletion', null);
  });

  // -------------------------------------------------------------------------
  // Two-Factor view
  // -------------------------------------------------------------------------

  group('MagicStarterTwoFactorView', () {
    testWidgets('renders inside a SettingsScaffold with back to the hub', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(wrap(const MagicStarterTwoFactorView()));
      await tester.pump();

      expect(find.byType(MSPageScaffold), findsOneWidget);

      final scaffold = tester.widget<MSPageScaffold>(
        find.byType(MSPageScaffold),
      );
      expect(scaffold.backLabel, isNotNull);
      expect(scaffold.backFallback, MagicStarterConfig.settingsHubRoute());
    });

    testWidgets('shows disabled state with the Enable button', (
      WidgetTester tester,
    ) async {
      mockGuard.setUserWithTwoFactorDisabled();

      await tester.pumpWidget(wrap(const MagicStarterTwoFactorView()));
      await tester.pump();

      expect(
        find.byWidgetPredicate(
          (Widget w) =>
              w is MSButton &&
              w.child is WText &&
              (w.child as WText).data == trans('profile.two_factor_enable'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('shows enabled state with the Disable button', (
      WidgetTester tester,
    ) async {
      mockGuard.setUserWithTwoFactorEnabled();

      await tester.pumpWidget(wrap(const MagicStarterTwoFactorView()));
      await tester.pump();

      expect(
        find.byWidgetPredicate(
          (Widget w) =>
              w is WText && w.data == trans('profile.two_factor_enabled'),
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (Widget w) =>
              w is MSButton &&
              w.child is WText &&
              (w.child as WText).data == trans('profile.two_factor_disable'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('Disable button opens the password-confirm dialog', (
      WidgetTester tester,
    ) async {
      mockGuard.setUserWithTwoFactorEnabled();

      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(wrap(const MagicStarterTwoFactorView()));
      await tester.pump();

      final btn = find.byWidgetPredicate(
        (Widget w) =>
            w is MSButton &&
            w.child is WText &&
            (w.child as WText).data == trans('profile.two_factor_disable'),
      );
      await tester.ensureVisible(btn);
      await tester.tap(btn);
      await tester.pumpAndSettle();

      expect(find.byType(MagicStarterPasswordConfirmDialog), findsOneWidget);
    });

    for (final (String name, Widget view) in <(String, Widget)>[
      ('security page', const MagicStarterTwoFactorView()),
      (
        'profile page',
        const SingleChildScrollView(child: MagicStarterProfileSettingsView()),
      ),
    ]) {
      testWidgets('enabling on the $name restores the user once the recovery '
          'codes are left', (WidgetTester tester) async {
        Config.set('magic_starter.features.sessions', false);
        var restores = 0;
        mockGuard.onRestore = () => restores++;
        mockDriver.mockResponse(
          statusCode: 200,
          data: <String, dynamic>{
            'data': <String, dynamic>{
              'secret': 'S3CRET',
              'recovery_codes': <String>['one', 'two'],
            },
          },
        );
        mockDriver.mockResponse(statusCode: 200);

        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        // 1. Confirm the password.
        await tester.pumpWidget(wrap(view));
        await tester.pump();
        final enable = find.text('profile.two_factor_enable');
        await tester.ensureVisible(enable);
        await tester.tap(enable);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.descendant(
            of: find.byType(MagicStarterPasswordConfirmDialog),
            matching: find.byType(EditableText),
          ),
          'secret-password',
        );
        await tester.tap(find.text('common.confirm'));
        await tester.pumpAndSettle();

        // 2. Confirm the authenticator. The recovery codes are still on
        //    screen, and a restore can remount the app under them.
        await tester.enterText(
          // The secret above the field is selectable, so editable text too.
          find.descendant(
            of: find.descendant(
              of: find.byType(MagicStarterTwoFactorModal),
              matching: find.byType(WFormInput),
            ),
            matching: find.byType(EditableText),
          ),
          '123456',
        );
        await tester.tap(find.text('common.confirm'));
        await tester.pumpAndSettle();
        expect(find.text('one'), findsOneWidget);
        expect(restores, 0);

        // 3. Leave with the system back gesture rather than Done.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();

        expect(find.byType(MagicStarterTwoFactorModal), findsNothing);
        expect(restores, 1);
        expect(find.text('profile.two_factor_disable'), findsOneWidget);
      });
    }

    testWidgets(
      'a password-less account is asked for a code, which the call carries',
      (WidgetTester tester) async {
        mockGuard.setPasswordlessUser();
        mockDriver.mockResponse(statusCode: 200, data: <String, dynamic>{});

        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(wrap(const MagicStarterTwoFactorView()));
        await tester.pump();

        final btn = find.byWidgetPredicate(
          (Widget w) =>
              w is MSButton &&
              w.child is WText &&
              (w.child as WText).data == trans('profile.two_factor_disable'),
        );
        await tester.ensureVisible(btn);
        await tester.tap(btn);
        await tester.pumpAndSettle();

        expect(find.byType(MagicStarterPasswordConfirmDialog), findsNothing);
        expect(find.byType(MagicStarterStepUpDialog), findsOneWidget);

        await tester.enterText(find.byType(EditableText), '123456');
        await tester.tap(find.text('common.confirm'));
        await tester.pumpAndSettle();

        expect(mockDriver.lastUrl, contains('/two-factor-authentication'));
        expect(
          mockDriver.lastData,
          equals(<String, dynamic>{'_method': 'DELETE', 'code': '123456'}),
        );
      },
    );
  });

  // -------------------------------------------------------------------------
  // Password view
  // -------------------------------------------------------------------------

  group('MagicStarterPasswordView', () {
    testWidgets('renders inside a SettingsScaffold with back to the hub', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(wrap(const MagicStarterPasswordView()));
      await tester.pump();

      expect(find.byType(MSPageScaffold), findsOneWidget);

      final scaffold = tester.widget<MSPageScaffold>(
        find.byType(MSPageScaffold),
      );
      expect(scaffold.backFallback, MagicStarterConfig.settingsHubRoute());
    });

    testWidgets('names the eye of each of its three password fields', (
      WidgetTester tester,
    ) async {
      final handle = tester.ensureSemantics();
      tester.view.physicalSize = const Size(1200, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(wrap(const MagicStarterPasswordView()));
      await tester.pump();

      expect(find.bySemanticsLabel('Show password'), findsNWidgets(3));

      await tester.tap(find.bySemanticsLabel('Show password').first);
      await tester.pump();

      expect(find.bySemanticsLabel('Hide password'), findsOneWidget);
      expect(find.bySemanticsLabel('Show password'), findsNWidgets(2));

      handle.dispose();
    });

    testWidgets('submitting the form calls PUT /user/password', (
      WidgetTester tester,
    ) async {
      mockDriver.mockResponse(statusCode: 200, data: <String, dynamic>{});

      tester.view.physicalSize = const Size(1200, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(wrap(const MagicStarterPasswordView()));
      await tester.pump();

      final inputs = find.byType(WFormInput);
      expect(inputs, findsNWidgets(3));
      await tester.enterText(inputs.at(0), 'current-secret');
      await tester.enterText(inputs.at(1), 'new-secret-123');
      await tester.enterText(inputs.at(2), 'new-secret-123');

      final submit = find.byWidgetPredicate(
        (Widget w) =>
            w is MSButton &&
            w.child is WText &&
            (w.child as WText).data == trans('profile.update_password'),
      );
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();

      expect(mockDriver.lastMethod, 'PUT');
      expect(mockDriver.lastUrl, contains('/user/password'));
      expect(mockDriver.lastData['current_password'], 'current-secret');
    });

    for (final (String name, MagicResponse answer, String sentence)
        in <(String, MagicResponse, String)>[
          (
            'no connection',
            Http.failure(MagicNetworkFailure.connection),
            'errors.network_error',
          ),
          (
            'a 500',
            Http.response({'message': 'Server Error'}, 500),
            'errors.unexpected',
          ),
          (
            "the framework's 429",
            Http.response({'message': 'Too Many Attempts.'}, 429),
            'Too many attempts. Please wait a moment and try again.',
          ),
          (
            'a sentence without a field',
            Http.response({'message': 'Changed an hour ago.'}, 422),
            'Changed an hour ago.',
          ),
        ]) {
      testWidgets('a change refused by $name says why until the next try', (
        WidgetTester tester,
      ) async {
        mockDriver.enqueue(answer);
        tester.view.physicalSize = const Size(1200, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(wrap(const MagicStarterPasswordView()));
        await tester.pump();
        final inputs = find.byType(WFormInput);
        await tester.enterText(inputs.at(0), 'current-secret');
        await tester.enterText(inputs.at(1), 'new-secret-123');
        await tester.enterText(inputs.at(2), 'new-secret-123');
        final submit = find.byType(MSButton);
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();

        // Without a host alias `text-destructive` draws nothing.
        expect(
          tester
              .renderObject<RenderParagraph>(find.text(sentence))
              .text
              .style
              ?.color,
          WindThemeData().getColor('red', 600),
        );

        mockDriver.mockResponse(
          statusCode: 422,
          data: {
            'message': 'Wrong password.',
            'errors': {
              'current_password': ['Wrong password.'],
            },
          },
        );
        await tester.tap(submit);
        await tester.pumpAndSettle();

        expect(find.text(sentence), findsNothing);
        expect(find.text('Wrong password.'), findsOneWidget);
      });
    }
  });

  group('MagicStarterPasswordView: a try the form itself stops', () {
    for (final (String form, MagicResponse answer, String sentence)
        in <(String, MagicResponse, String)>[
          (
            'change',
            Http.failure(MagicNetworkFailure.connection),
            'errors.network_error',
          ),
          (
            'set',
            Http.response({
              'message': 'No password yet.',
              'code': 'password_not_set',
            }, 409),
            'social.password_not_set',
          ),
        ]) {
      testWidgets('clears the last refusal on the $form form', (
        WidgetTester tester,
      ) async {
        if (form == 'set') mockGuard.onRestore = mockGuard.setPasswordlessUser;
        mockDriver.enqueue(answer);
        tester.view.physicalSize = const Size(1200, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(wrap(const MagicStarterPasswordView()));
        await tester.pump();
        final inputs = find.byType(WFormInput);
        await tester.enterText(inputs.at(0), 'current-secret');
        await tester.enterText(inputs.at(1), 'new-secret-123');
        await tester.enterText(inputs.at(2), 'new-secret-123');
        await tester.tap(find.byType(MSButton));
        await tester.pumpAndSettle();
        expect(find.text(sentence), findsOneWidget);
        expect(inputs, findsNWidgets(form == 'set' ? 2 : 3));

        await tester.enterText(inputs.first, '');
        await tester.tap(find.byType(MSButton));
        await tester.pumpAndSettle();

        expect(find.text(sentence), findsNothing);
      });
    }
  });

  group('MagicStarterPasswordView: a password-less account', () {
    Future<void> openView(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(wrap(const MagicStarterPasswordView()));
      await tester.pump();
    }

    final setButton = find.byWidgetPredicate(
      (Widget w) =>
          w is MSButton &&
          w.child is WText &&
          (w.child as WText).data == trans('profile.set_password'),
    );

    testWidgets('sees a set-password form with no current password', (
      WidgetTester tester,
    ) async {
      mockGuard.setPasswordlessUser();

      await openView(tester);

      expect(find.byType(WFormInput), findsNWidgets(2));
      expect(setButton, findsOneWidget);
    });

    testWidgets('confirms with a code, then posts /user/password/set', (
      WidgetTester tester,
    ) async {
      mockGuard.setPasswordlessUser();
      mockDriver.mockResponse(statusCode: 200, data: <String, dynamic>{});

      await openView(tester);

      final inputs = find.byType(WFormInput);
      await tester.enterText(inputs.at(0), 'NewSecret123');
      await tester.enterText(inputs.at(1), 'NewSecret123');
      await tester.ensureVisible(setButton);
      await tester.tap(setButton);
      await tester.pumpAndSettle();

      // Nothing is sent until identity is confirmed.
      expect(mockDriver.lastUrl, isNull);
      expect(find.byType(MagicStarterStepUpDialog), findsOneWidget);

      await tester.enterText(find.byType(EditableText).last, '123456');
      await tester.tap(find.text('common.confirm'));
      await tester.pumpAndSettle();

      expect(mockDriver.lastMethod, 'POST');
      expect(mockDriver.lastUrl, contains('/user/password/set'));
      expect(
        mockDriver.lastData,
        equals(<String, dynamic>{
          'password': 'NewSecret123',
          'password_confirmation': 'NewSecret123',
          'code': '123456',
        }),
      );
    });

    testWidgets('password_already_set switches to the change form', (
      WidgetTester tester,
    ) async {
      mockGuard.setPasswordlessUser();
      mockGuard.onRestore = mockGuard.setUserWithTwoFactorEnabled;
      mockDriver.mockResponse(
        statusCode: 422,
        data: <String, dynamic>{
          'message': 'Your account already has a password set.',
          'code': 'password_already_set',
        },
      );

      await openView(tester);

      final inputs = find.byType(WFormInput);
      await tester.enterText(inputs.at(0), 'NewSecret123');
      await tester.enterText(inputs.at(1), 'NewSecret123');
      await tester.ensureVisible(setButton);
      await tester.tap(setButton);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).last, '123456');
      await tester.tap(find.text('common.confirm'));
      await tester.pumpAndSettle();

      // The refusal is no proof problem: the dialog closes and the restored
      // user lands the page on the change form.
      expect(find.byType(MagicStarterStepUpDialog), findsNothing);
      expect(find.byType(WFormInput), findsNWidgets(3));
      expect(setButton, findsNothing);
    });
  });

  // -------------------------------------------------------------------------
  // Sessions view
  // -------------------------------------------------------------------------

  group('MagicStarterSessionsView', () {
    testWidgets('renders inside a SettingsScaffold with back to the hub', (
      WidgetTester tester,
    ) async {
      mockDriver.mockResponse(
        statusCode: 200,
        data: <String, dynamic>{'data': <dynamic>[]},
      );

      await tester.pumpWidget(wrap(const MagicStarterSessionsView()));
      await tester.pump();
      await tester.pump();

      expect(find.byType(MSPageScaffold), findsOneWidget);

      final scaffold = tester.widget<MSPageScaffold>(
        find.byType(MSPageScaffold),
      );
      expect(scaffold.backFallback, MagicStarterConfig.settingsHubRoute());
    });

    testWidgets('loads sessions via GET /sessions on init', (
      WidgetTester tester,
    ) async {
      mockDriver.mockResponse(
        statusCode: 200,
        data: <String, dynamic>{
          'data': <dynamic>[
            <String, dynamic>{
              'id': '99',
              'is_current_device': false,
              'agent': <String, dynamic>{
                'is_desktop': true,
                'platform': 'macOS',
                'browser': 'Chrome',
              },
              'ip_address': '10.0.0.1',
              'location': <String, dynamic>{},
            },
          ],
        },
      );

      await tester.pumpWidget(wrap(const MagicStarterSessionsView()));
      await tester.pump();
      await tester.pump();

      expect(mockDriver.lastMethod, 'GET');
      expect(mockDriver.lastUrl, contains('/sessions'));

      // A SettingsRow is rendered per device.
      expect(find.byType(MSSettingsRow), findsWidgets);
    });

    testWidgets(
      'revoke-other-sessions button opens the password-confirm dialog',
      (WidgetTester tester) async {
        mockDriver.mockResponse(
          statusCode: 200,
          data: <String, dynamic>{'data': <dynamic>[]},
        );

        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(wrap(const MagicStarterSessionsView()));
        await tester.pump();
        await tester.pump();

        final btn = find.byWidgetPredicate(
          (Widget w) =>
              w is MSButton &&
              w.child is WText &&
              (w.child as WText).data == trans('profile.logout_other_sessions'),
        );
        await tester.ensureVisible(btn);
        await tester.tap(btn);
        await tester.pumpAndSettle();

        expect(find.byType(MagicStarterPasswordConfirmDialog), findsOneWidget);
      },
    );

    testWidgets(
      'a password-less account revoking other sessions is offered the '
      'step-up dialog, and delete-account asks for it too',
      (WidgetTester tester) async {
        mockGuard.setPasswordlessUser();
        mockDriver.mockResponse(
          statusCode: 200,
          data: <String, dynamic>{'data': <dynamic>[]},
        );

        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(wrap(const MagicStarterSessionsView()));
        await tester.pump();
        await tester.pump();

        final btn = find.byWidgetPredicate(
          (Widget w) =>
              w is MSButton &&
              w.child is WText &&
              (w.child as WText).data == trans('profile.logout_other_sessions'),
        );
        await tester.ensureVisible(btn);
        await tester.tap(btn);
        await tester.pumpAndSettle();

        expect(find.byType(MagicStarterPasswordConfirmDialog), findsNothing);
        expect(find.byType(MagicStarterStepUpDialog), findsOneWidget);

        await tester.tap(find.text('common.cancel'));
        await tester.pumpAndSettle();

        final deleteRow = find.text(
          trans('magic_starter.profile.delete_account.button'),
        );
        await tester.ensureVisible(deleteRow);
        await tester.tap(deleteRow);
        await tester.pumpAndSettle();

        await tester.tap(
          find.text('magic_starter.profile.delete_account.option_scheduled'),
        );
        await tester.pumpAndSettle();

        expect(find.byType(MagicStarterPasswordConfirmDialog), findsNothing);
        expect(find.byType(MagicStarterStepUpDialog), findsOneWidget);
      },
    );

    testWidgets('delete-account offers both choices and "Delete now" posts '
        'immediately: true with the proof', (WidgetTester tester) async {
      // Refused, so the test needs no router to land on: the flag is on the
      // request either way.
      mockDriver.mockResponse(
        statusCode: 422,
        data: <String, dynamic>{
          'message': 'The server wording.',
          'code': 'owns_shared_teams',
          'errors': <String, dynamic>{
            'user': <dynamic>['The server wording.'],
          },
        },
      );

      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(wrap(const MagicStarterSessionsView()));
      await tester.pump();
      await tester.pump();

      final deleteRow = find.text(
        trans('magic_starter.profile.delete_account.button'),
      );
      await tester.ensureVisible(deleteRow);
      await tester.tap(deleteRow);
      await tester.pumpAndSettle();

      expect(
        find.text('magic_starter.profile.delete_account.option_scheduled'),
        findsOneWidget,
      );
      await tester.tap(
        find.text('magic_starter.profile.delete_account.option_immediate'),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.descendant(
          of: find.byType(MagicStarterPasswordConfirmDialog),
          matching: find.byType(EditableText),
        ),
        'mysecretpass',
      );
      await tester.tap(find.text('common.confirm'));
      await tester.pumpAndSettle();

      expect(mockDriver.lastUrl, '/user');
      expect(
        mockDriver.lastData,
        equals(<String, dynamic>{
          '_method': 'DELETE',
          'password': 'mysecretpass',
          'immediately': true,
        }),
      );
      expect(Auth.check(), isTrue);
    });

    testWidgets('with routes.account_deletion set the delete row opens that '
        'page with no dialog, and Back returns', (WidgetTester tester) async {
      Config.set('magic_starter.routes.account_deletion', '/account/delete');

      MagicRouter.reset();
      addTearDown(MagicRouter.reset);
      MagicRoute.page('/', () => const MagicStarterSessionsView());
      MagicRoute.page('/account/delete', () => const Text('own deletion page'));
      MagicRouter.instance.setInitialLocation('/');

      await tester.pumpWidget(
        WindTheme(
          data: WindThemeData(),
          child: MaterialApp.router(
            routerConfig: MagicRouter.instance.routerConfig,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final deleteRow = find.text(
        trans('magic_starter.profile.delete_account.button'),
      );
      await tester.ensureVisible(deleteRow);
      await tester.tap(deleteRow);
      await tester.pumpAndSettle();

      expect(find.text('own deletion page'), findsOneWidget);
      expect(find.byType(MSDialog), findsNothing);

      MagicRoute.back();
      await tester.pumpAndSettle();

      expect(find.byType(MagicStarterSessionsView), findsOneWidget);
      expect(find.text('own deletion page'), findsNothing);
    });

    testWidgets('with routes.account_deletion set a refusing gate still hides '
        'the delete row', (WidgetTester tester) async {
      Config.set('magic_starter.routes.account_deletion', '/account/delete');
      Gate.define('starter.delete-account', (user, [_]) => false);

      await tester.pumpWidget(wrap(const MagicStarterSessionsView()));
      await tester.pump();
      await tester.pump();

      expect(
        find.text(trans('magic_starter.profile.delete_account.button')),
        findsNothing,
      );
    });

    testWidgets('with account.allow_immediate_deletion off the delete row '
        'names the grace period and asks for the proof at once', (
      WidgetTester tester,
    ) async {
      Config.set('magic_starter.account.allow_immediate_deletion', false);

      await tester.pumpWidget(wrap(const MagicStarterSessionsView()));
      await tester.pump();
      await tester.pump();

      expect(
        find.text('magic_starter.profile.delete_account.scheduled_description'),
        findsOneWidget,
      );
      expect(
        find.text('magic_starter.profile.delete_account.description'),
        findsNothing,
      );

      final deleteRow = find.text(
        trans('magic_starter.profile.delete_account.button'),
      );
      await tester.ensureVisible(deleteRow);
      await tester.tap(deleteRow);
      await tester.pumpAndSettle();

      expect(
        find.text('magic_starter.profile.delete_account.option_scheduled'),
        findsNothing,
      );
      expect(find.byType(MagicStarterPasswordConfirmDialog), findsOneWidget);
    });
  });
}
