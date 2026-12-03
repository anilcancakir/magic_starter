import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';

const String _deviceCode = 'dvc_Zm9yVGhlVGVzdFN1aXRlT25seQ';
const String _userCode = 'BCDF-GHJK';
const String _uri = 'https://watchools.com/device';
const String _uriComplete = 'https://watchools.com/device?code=BCDFGHJK';

/// The package's shipped English catalogue, flattened to the dotted keys
/// `trans()` reads, so a key the screen uses that the stub lacks renders raw
/// and fails here.
class _ShippedCatalogueLoader implements TranslationLoader {
  const _ShippedCatalogueLoader();

  @override
  Future<Map<String, dynamic>> load(Locale _) async {
    final Map<String, dynamic> stub = jsonDecode(
      File('assets/stubs/install/en.stub').readAsStringSync(),
    ) as Map<String, dynamic>;
    final Map<String, dynamic> flat = {};

    void walk(String prefix, Map<String, dynamic> node) {
      for (final MapEntry<String, dynamic> entry in node.entries) {
        final String key = prefix.isEmpty ? entry.key : '$prefix.${entry.key}';
        final Object? value = entry.value;
        if (value is Map<String, dynamic>) {
          walk(key, value);
        } else {
          flat[key] = value;
        }
      }
    }

    walk('', stub);

    return flat;
  }
}

MagicResponse _issued({int expiresIn = 600}) {
  return Http.response({
    'device_code': _deviceCode,
    'user_code': _userCode,
    'verification_uri': _uri,
    'verification_uri_complete': _uriComplete,
    'expires_in': expiresIn,
    'interval': 5,
  });
}

void main() {
  late FakeNetworkDriver server;

  /// The poll answers [pollError] (HTTP 400 `{error}`) every time.
  void arrange({String pollError = 'authorization_pending'}) {
    server = Http.fake((MagicRequest request) {
      if (request.url == MagicStarterDeviceCodeController.issuePath) {
        return _issued();
      }

      return Http.response({'error': pollError}, 400);
    });
  }

  int count(String path) =>
      server.recorded.where((entry) => entry.$1.url == path).length;

  Future<void> mount(WidgetTester tester) async {
    MagicStarterDeviceCodeController.instance;
    await tester.pumpWidget(
      MaterialApp(
        home: WindTheme(
          data: WindThemeData(),
          child: Scaffold(
            body: SingleChildScrollView(
              child: MagicStarter.view.make('auth.device_code'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Config.set('magic_starter.features.device_code', true);
    setUpMagicStarterForTests();
    Log.fake();
    Auth.fake();
    Translator.instance.setLoader(const _ShippedCatalogueLoader());
    await Translator.instance.setLocale(const Locale('en'));
  });

  tearDown(() {
    Http.unfake();
    Auth.unfake();
    Log.unfake();
    Translator.reset();
    MagicRouter.reset();
    MagicApp.reset();
    Magic.flush();
  });

  group('while waiting for approval', () {
    testWidgets('shows the plain code, a QR code and the plain address', (
      tester,
    ) async {
      arrange();

      await mount(tester);

      expect(find.text(_userCode), findsOneWidget);
      expect(find.byType(PrettyQrView), findsOneWidget);
      expect(find.text(_uri), findsOneWidget);
      expect(find.textContaining(_deviceCode), findsNothing);
    });

    testWidgets('a theme without the foreground aliases paints the fallback '
        'pair', (tester) async {
      arrange();

      await mount(tester);

      Color? painted(String data) => tester
          .widget<RichText>(
            find.descendant(
              of: find.byWidgetPredicate(
                (Widget widget) => widget is WText && widget.data == data,
              ),
              matching: find.byType(RichText),
            ),
          )
          .text
          .style
          ?.color;

      final WindThemeData stock = WindThemeData();
      expect(painted(_userCode), stock.getColor('gray', 900));
      expect(painted(_uri), stock.getColor('gray', 900));
      expect(
        painted(trans('magic_starter.device_code.url_label')),
        stock.getColor('gray', 500),
      );
    });

    testWidgets('counts down the code lifetime', (tester) async {
      arrange();

      await mount(tester);
      expect(find.textContaining('10:00'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      expect(find.textContaining('9:57'), findsOneWidget);
    });

    testWidgets('offers email sign-in and no guest button by default', (
      tester,
    ) async {
      arrange();

      await mount(tester);

      expect(
        find.text(trans('magic_starter.device_code.email_button')),
        findsOneWidget,
      );
      expect(
        find.text(trans('magic_starter.auth.continue_as_guest')),
        findsNothing,
      );
      expect(
        find.text(trans('magic_starter.device_code.new_code_button')),
        findsNothing,
      );
    });

    testWidgets('offers the guest action when guest sign-in is on', (
      tester,
    ) async {
      Config.set('magic_starter.features.guest_auth', true);
      arrange();

      await mount(tester);

      expect(
        find.text(trans('magic_starter.auth.continue_as_guest')),
        findsOneWidget,
      );
    });
  });

  group('when the code is no longer usable', () {
    testWidgets('an expired code offers a new one and never restarts alone', (
      tester,
    ) async {
      arrange(pollError: 'expired_token');

      await mount(tester);
      await tester.pump(const Duration(seconds: 5));

      expect(find.byType(PrettyQrView), findsNothing);
      expect(
        find.text(trans('magic_starter.device_code.new_code_button')),
        findsOneWidget,
      );

      await tester.pump(const Duration(seconds: 60));
      expect(count(MagicStarterDeviceCodeController.issuePath), 1);

      await tester.tap(
        find.text(trans('magic_starter.device_code.new_code_button')),
      );
      await tester.pump();

      expect(count(MagicStarterDeviceCodeController.issuePath), 2);
    });

    testWidgets('a declined code says so and offers a new one', (tester) async {
      arrange(pollError: 'access_denied');

      await mount(tester);
      await tester.pump(const Duration(seconds: 5));

      expect(
        find.text(trans('magic_starter.device_code.denied')),
        findsOneWidget,
      );
      expect(
        find.text(trans('magic_starter.device_code.new_code_button')),
        findsOneWidget,
      );
    });
  });

  group('leaving the screen', () {
    testWidgets('stops polling when the view is disposed', (tester) async {
      arrange();

      await mount(tester);
      await tester.pump(const Duration(seconds: 5));
      expect(count(MagicStarterDeviceCodeController.tokenPath), 1);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 60));

      expect(count(MagicStarterDeviceCodeController.tokenPath), 1);
    });
  });
}
