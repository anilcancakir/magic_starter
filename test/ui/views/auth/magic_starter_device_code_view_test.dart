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

    // A rebuilt screen builds a new QR widget; an untouched one keeps the
    // instance, so identity tells whether a tick reached past the countdown.
    testWidgets('a countdown tick repaints the countdown only, never the QR '
        'code', (tester) async {
      arrange();

      await mount(tester);
      final Widget qr = tester.widget(find.byType(PrettyQrView));
      final Widget code = tester.widget(find.text(_userCode));

      await tester.pump(const Duration(seconds: 1));

      expect(find.textContaining('9:59'), findsOneWidget);
      expect(tester.widget(find.byType(PrettyQrView)), same(qr));
      expect(tester.widget(find.text(_userCode)), same(code));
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

  // The tvOS app draws 1280 by 720 logical points, read from a sofa with a
  // remote. The test font draws every glyph a full em wide, so text here runs
  // far wider than on a device: what fits here fits there.
  group('on a 1280 by 720 television', () {
    const Size television = Size(1280, 720);

    /// A TV host's guest layout: overscan around the page, a logo header,
    /// then a 640 wide card that scrolls, as a host draws it.
    Widget tvHostLayout(Widget child) {
      return Scaffold(
        body: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 45, vertical: 26),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 68),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: SingleChildScrollView(
                      primary: false,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 32,
                          vertical: 24,
                        ),
                        child: child,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    Future<void> mountOnTelevision(
      WidgetTester tester,
      Widget Function(Widget child) layout,
    ) async {
      Config.set('magic_starter.features.guest_auth', true);
      tester.view.physicalSize = television;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      MagicStarterDeviceCodeController.instance;
      await tester.pumpWidget(
        MaterialApp(
          home: WindTheme(
            data: WindThemeData(),
            child: layout(MagicStarter.view.make('auth.device_code')),
          ),
        ),
      );
      await tester.pump();
    }

    List<Finder> everything() => [
      find.text(trans('magic_starter.titles.device_code')),
      find.byType(PrettyQrView),
      find.text(_userCode),
      find.text(_uri),
      find.textContaining('10:00'),
      find.text(trans('magic_starter.device_code.email_button')),
      find.text(trans('magic_starter.auth.continue_as_guest')),
    ];

    void expectOnScreen(WidgetTester tester, Finder finder) {
      expect(finder.hitTestable(), findsOneWidget);
      final Rect rect = tester.getRect(finder);
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(television.height));
    }

    testWidgets('a TV host shows every element and action without a scroll', (
      tester,
    ) async {
      arrange();

      await mountOnTelevision(tester, tvHostLayout);

      expect(tester.takeException(), isNull);
      for (final Finder finder in everything()) {
        expectOnScreen(tester, finder);
      }
      expect(
        tester.getRect(find.text(_userCode)).left,
        greaterThan(tester.getRect(find.byType(PrettyQrView)).right),
      );
    });

    testWidgets('the shipped guest layout fits the card width and scrolls to '
        'every action', (tester) async {
      arrange();

      await mountOnTelevision(
        tester,
        (Widget child) =>
            MagicStarter.view.makeLayout('layout.guest', child: child),
      );

      // A 480 wide card on a 1280 wide window: too narrow for the code beside
      // the QR, whatever the window's breakpoint says, so it goes below.
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.text(_userCode)).top,
        greaterThan(tester.getRect(find.byType(PrettyQrView)).bottom),
      );
      for (final Finder finder in everything()) {
        await tester.ensureVisible(finder);
        await tester.pump();
        expectOnScreen(tester, finder);
      }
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
