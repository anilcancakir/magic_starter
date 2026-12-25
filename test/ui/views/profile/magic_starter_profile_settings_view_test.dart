import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

import '../../../support/menu_theme_expectation.dart';

// ---------------------------------------------------------------------------
// Mock NetworkDriver
// ---------------------------------------------------------------------------

class MockNetworkDriver implements NetworkDriver {
  MagicResponse? nextResponse;
  String? lastMethod;
  String? lastUrl;
  dynamic lastData;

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
// Mock Guard
// ---------------------------------------------------------------------------

class MockGuard implements Guard {
  Authenticatable? _user;
  bool logoutCalled = false;
  bool restoreCalled = false;
  String? mockToken = 'mock-token';

  @override
  Future<void> login(Map<String, dynamic> data, Authenticatable user) async {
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
    restoreCalled = true;
    if (mockToken != null) {
      _user = MagicStarterAuthUser.fromMap({'id': 1, 'name': 'Restored User'});
    }
  }

  @override
  ValueNotifier<int> get stateNotifier => ValueNotifier(0);
}

/// Short labels for the two raw keys too wide for a 390 px right-aligned row.
class _ShortLabelLoader implements TranslationLoader {
  @override
  Future<Map<String, dynamic>> load(Locale locale) async => {
    'profile.update_password': 'Update',
    'magic_starter.profile.delete_account.button': 'Delete',
  };
}

// ---------------------------------------------------------------------------
// Test Suite
// ---------------------------------------------------------------------------

void main() {
  Widget wrap(Widget widget) {
    return MaterialApp(
      home: WindTheme(
        data: WindThemeData(),
        child: Scaffold(body: SingleChildScrollView(child: widget)),
      ),
    );
  }

  group('MagicStarterProfileSettingsView', () {
    late MockNetworkDriver mockDriver;
    late MockGuard mockGuard;

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      MagicApp.reset();
      Magic.flush();

      // Config defaults
      Config.set('magic_starter.features.extended_profile', true);

      // 1. Bind mock network driver.
      mockDriver = MockNetworkDriver();
      Magic.singleton('network', () => mockDriver);

      // 2. Bind log manager.
      Magic.singleton('log', () => LogManager());

      // 3. Bind auth with mock guard.
      mockGuard = MockGuard();
      Magic.singleton('auth', () => AuthManager());
      Auth.manager.forgetGuards();
      Auth.manager.extend('mock', (_) => mockGuard);
      Config.set('auth.defaults.guard', 'mock');
      Config.set('auth.guards', {
        'mock': {'driver': 'mock'},
      });

      // 4. Set authenticated user.
      mockGuard.setUser(
        MagicStarterAuthUser.fromMap({
          'id': 1,
          'name': 'Test User',
          'email': 'test@example.com',
          'phone': '+905301234567',
          'timezone': 'Europe/Istanbul',
          'language': 'tr',
        }),
      );

      // 5. Bind MagicStarterManager.
      Magic.singleton('magic_starter', () => MagicStarterManager());

      // 6. Create and inject controller.
      Magic.put(MagicStarterProfileController());

      // 7. Register Gate abilities — non-guest user has all abilities.
      Gate.flush();
      Gate.define('starter.update-profile-photo', (user, [_]) => true);
      Gate.define('starter.update-email', (user, [_]) => true);
      Gate.define('starter.update-phone', (user, [_]) => true);
      Gate.define('starter.update-password', (user, [_]) => true);
      Gate.define('starter.verify-email', (user, [_]) => true);
      Gate.define('starter.manage-two-factor', (user, [_]) => true);
      Gate.define('starter.manage-newsletter', (user, [_]) => true);
      Gate.define('starter.logout-sessions', (user, [_]) => true);
      Gate.define('starter.delete-account', (user, [_]) => true);
    });

    tearDown(() {
      Auth.manager.forgetGuards();
      Gate.flush();
    });

    // -----------------------------------------------------------------------
    // Merged profile section tests
    // -----------------------------------------------------------------------

    testWidgets('each select wears the menu theme', (tester) async {
      await expectSelectsWearMenuTheme(tester, () async {
        await tester.pumpWidget(wrap(const MagicStarterProfileSettingsView()));
        await tester.pumpAndSettle();
      }, selects: 2);
    });

    testWidgets('merged profile section renders all fields in a single card', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(const MagicStarterProfileSettingsView()));

      // The old separate "extended-profile-section" card must NOT exist.
      expect(find.byKey(const Key('extended-profile-section')), findsNothing);

      // All five fields should be present: name, email, phone (inputs)
      // + timezone, language (selects).
      expect(find.byType(WFormInput), findsWidgets);
      expect(find.byType(WFormSelect<String>), findsOneWidget);
      expect(find.byType(MagicStarterTimezoneSelect), findsOneWidget);
    });

    testWidgets(
      'extended fields hidden when feature disabled but core fields remain',
      (tester) async {
        Config.set('magic_starter.features.extended_profile', false);

        await tester.pumpWidget(wrap(const MagicStarterProfileSettingsView()));

        // No separate extended section card.
        expect(find.byKey(const Key('extended-profile-section')), findsNothing);

        // Phone field should NOT be rendered.
        expect(find.text('profile.phone_label'), findsNothing);

        // Timezone and language selects should NOT be rendered.
        expect(find.byType(WFormSelect<String>), findsNothing);
        expect(find.byType(MagicStarterTimezoneSelect), findsNothing);

        // Core fields (name, email) should still be present.
        expect(find.text('attributes.name'), findsOneWidget);
        expect(find.text('attributes.email'), findsOneWidget);
      },
    );

    testWidgets('the Save button is a 44 px tap target on a phone and saves', (
      tester,
    ) async {
      mockDriver.mockResponse(statusCode: 200, data: {'data': {}});
      // Ahem paints every glyph as wide as it is tall, so the two raw keys that
      // sit in a right-aligned row would overflow a 390 px card.
      Translator.instance.setLoader(_ShortLabelLoader());
      await Translator.instance.setLocale(const Locale('en'));
      addTearDown(Translator.reset);
      final handle = tester.ensureSemantics();
      tester.view.physicalSize = const Size(390, 844) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(wrap(const MagicStarterProfileSettingsView()));

      final saveButton = find.widgetWithText(MSButton, 'common.save').first;
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(saveButton).rect.height,
        greaterThanOrEqualTo(44),
      );

      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(mockDriver.lastMethod, 'PUT');
      expect(mockDriver.lastUrl, contains('/user/profile'));
      handle.dispose();
    });

    testWidgets(
      'backend validation errors display on form fields after failed submit',
      (tester) async {
        // Mock a 422 validation error for the 'name' field.
        mockDriver.mockResponse(
          statusCode: 422,
          data: {
            'message': 'The given data was invalid.',
            'errors': {
              'name': ['The name field is required.'],
            },
          },
        );

        await tester.pumpWidget(wrap(const MagicStarterProfileSettingsView()));

        // Scroll to and tap the profile save button.
        final saveButtons = find.widgetWithText(MSButton, 'common.save');
        expect(saveButtons, findsWidgets);

        await tester.ensureVisible(saveButtons.first);
        await tester.pumpAndSettle();
        await tester.tap(saveButtons.first);
        await tester.pumpAndSettle();

        // The backend validation error message should now be visible.
        expect(find.text('The name field is required.'), findsOneWidget);
      },
    );

    // -----------------------------------------------------------------------
    // Slot injection tests
    // -----------------------------------------------------------------------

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
        ]) {
      testWidgets('a password change refused by $name says why until the next '
          'try', (tester) async {
        tester.view.physicalSize = const Size(1200, 4000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(wrap(const MagicStarterProfileSettingsView()));
        mockDriver.nextResponse = answer;

        for (final String field in <String>[
          'attributes.current_password',
          'attributes.new_password',
          'attributes.password_confirmation',
        ]) {
          await tester.enterText(
            find.widgetWithText(WFormInput, field),
            'new-secret-123',
          );
        }
        final submit = find.widgetWithText(MSButton, 'profile.update_password');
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

    testWidgets(
      'a password try the form itself stops clears the last refusal',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 4000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(wrap(const MagicStarterProfileSettingsView()));
        mockDriver.nextResponse = Http.failure(MagicNetworkFailure.connection);

        final current = find.widgetWithText(
          WFormInput,
          'attributes.current_password',
        );
        await tester.enterText(current, 'old-secret-123');
        for (final String field in <String>[
          'attributes.new_password',
          'attributes.password_confirmation',
        ]) {
          await tester.enterText(
            find.widgetWithText(WFormInput, field),
            'new-secret-123',
          );
        }
        final submit = find.widgetWithText(MSButton, 'profile.update_password');
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(find.text('errors.network_error'), findsOneWidget);

        await tester.enterText(current, '');
        await tester.tap(submit);
        await tester.pumpAndSettle();

        expect(find.text('errors.network_error'), findsNothing);
      },
    );

    group('password eye names', () {
      // A tall surface keeps every form on screen, so the taps land.
      void useTallView(WidgetTester tester) {
        tester.view.physicalSize = const Size(900, 6000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
      }

      testWidgets('the three change-password eyes are named and follow their '
          'state', (tester) async {
        useTallView(tester);
        final handle = tester.ensureSemantics();

        await tester.pumpWidget(wrap(const MagicStarterProfileSettingsView()));
        await tester.pumpAndSettle();

        expect(find.bySemanticsLabel('Show password'), findsNWidgets(3));
        expect(find.bySemanticsLabel('Hide password'), findsNothing);

        await tester.tap(find.bySemanticsLabel('Show password').first);
        await tester.pumpAndSettle();

        expect(find.bySemanticsLabel('Show password'), findsNWidgets(2));
        expect(find.bySemanticsLabel('Hide password'), findsOneWidget);

        handle.dispose();
      });

      testWidgets('the two guest upgrade eyes are named and follow their '
          'state', (tester) async {
        useTallView(tester);
        final handle = tester.ensureSemantics();
        Gate.define('starter.delete-account', (user, [_]) => false);
        Gate.define('starter.update-password', (user, [_]) => false);

        await tester.pumpWidget(wrap(const MagicStarterProfileSettingsView()));
        await tester.pumpAndSettle();

        expect(find.bySemanticsLabel('Show password'), findsNWidgets(2));

        await tester.tap(find.bySemanticsLabel('Show password').last);
        await tester.pumpAndSettle();

        expect(find.bySemanticsLabel('Show password'), findsOneWidget);
        expect(find.bySemanticsLabel('Hide password'), findsOneWidget);

        handle.dispose();
      });
    });

    group('slot injection', () {
      testWidgets('header slot renders injected widget', (tester) async {
        MagicStarter.view.slot(
          'profile.settings',
          'header',
          (ctx) => const Text('Custom Header'),
        );

        await tester.pumpWidget(wrap(const MagicStarterProfileSettingsView()));

        expect(find.text('Custom Header'), findsOneWidget);
      });

      testWidgets('footer slot renders injected widget', (tester) async {
        MagicStarter.view.slot(
          'profile.settings',
          'footer',
          (ctx) => const Text('Custom Footer'),
        );

        await tester.pumpWidget(wrap(const MagicStarterProfileSettingsView()));

        expect(find.text('Custom Footer'), findsOneWidget);
      });
    });

    // -----------------------------------------------------------------------
    // Sessions section
    // -----------------------------------------------------------------------

    testWidgets('a native session is named by its application', (tester) async {
      // This screen kept building the row title from platform and browser
      // alone while the sessions screen moved onto `sessionDeviceTitle`, so a
      // phone still rendered as the page heading beside a mobile icon. Both
      // screens are published, so an adopter who published this one saw the
      // old behaviour after the fix.
      Config.set('magic_starter.features.sessions', true);
      mockDriver.mockResponse(
        statusCode: 200,
        data: {
          'data': [
            {
              'id': 7,
              'ip_address': '10.0.0.1',
              'is_current_device': false,
              'agent': {
                'is_desktop': false,
                'platform': 'iOS',
                'browser': '',
                'app': 'Uptizm',
              },
              'location': {'city': 'Istanbul', 'country': 'Turkey'},
            },
          ],
        },
      );

      await tester.pumpWidget(wrap(const MagicStarterProfileSettingsView()));
      await tester.pumpAndSettle();

      expect(find.text('iOS - Uptizm'), findsOneWidget);
    });

    testWidgets('an unreadable agent falls back to the key, not to nothing', (
      tester,
    ) async {
      // The half that was silently rendering an empty title here, and the half
      // the CHANGELOG calls a live regression on upgrade: an app whose
      // catalogue predates the key sees `profile.unknown_device` rendered as
      // itself, which is loud, where an empty row says nothing at all.
      Config.set('magic_starter.features.sessions', true);
      mockDriver.mockResponse(
        statusCode: 200,
        data: {
          'data': [
            {
              'id': 9,
              'ip_address': '10.0.0.2',
              'is_current_device': false,
              'agent': <String, dynamic>{'is_desktop': true},
              'location': <String, dynamic>{},
            },
          ],
        },
      );

      await tester.pumpWidget(wrap(const MagicStarterProfileSettingsView()));
      await tester.pumpAndSettle();

      expect(find.text('profile.unknown_device'), findsOneWidget);
    });

    // -----------------------------------------------------------------------
    // Theme consumption tests
    // -----------------------------------------------------------------------

    group('theme consumption', () {
      testWidgets('custom FormTheme renders without crash', (tester) async {
        MagicStarter.useFormTheme(
          const MagicStarterFormTheme(
            inputClassName: 'rounded-none border-2 border-blue-500',
            labelClassName: 'text-xs font-bold text-blue-700',
          ),
        );

        await tester.pumpWidget(wrap(const MagicStarterProfileSettingsView()));

        expect(tester.takeException(), isNull);
      });
    });
  });
}
