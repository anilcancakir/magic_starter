import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart' hide EventDispatcher;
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
/// and fails here. [overrides] replaces single keys, as a short sentence.
class _ShippedCatalogueLoader implements TranslationLoader {
  const _ShippedCatalogueLoader([this.overrides = const {}]);

  final Map<String, String> overrides;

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

    return {...flat, ...overrides};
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

/// Holds `Auth.login` open until [gate] completes, the way the real guard's
/// user caching does after it bumped `Auth.stateNotifier`.
class _HoldLogin extends MagicListener<AuthLogin> {
  _HoldLogin(this.gate);

  final Completer<void> gate;

  @override
  Future<void> handle(AuthLogin event) => gate.future;
}

/// Counts the sign-outs the app saw.
class _CountLogout extends MagicListener<AuthLogout> {
  _CountLogout(this.onLogout);

  final void Function() onLogout;

  @override
  Future<void> handle(AuthLogout event) async => onLogout();
}

/// How far the painted glyphs of the one [WText] showing [data] sit from the
/// centre of the nearest flex column around it, in logical pixels: the box of
/// a stretched text spans the column whatever its alignment, so only the
/// glyph boxes tell a centred line from one at the start.
double _offCentre(WidgetTester tester, String data) {
  final Finder text = find.byWidgetPredicate(
    (Widget widget) => widget is WText && widget.data == data,
  );
  final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(
    find.descendant(of: text, matching: find.byType(RichText)),
  );
  final List<TextBox> boxes = paragraph.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: data.length),
  );
  final double left = boxes.map((TextBox box) => box.left).reduce(min);
  final double right = boxes.map((TextBox box) => box.right).reduce(max);
  final double painted =
      paragraph.localToGlobal(Offset.zero).dx + (left + right) / 2;
  final Rect column = tester.getRect(
    find
        .ancestor(
          of: text,
          matching: find.byWidgetPredicate(
            (Widget widget) =>
                widget is WDiv && (widget.className ?? '').contains('flex-col'),
          ),
        )
        .first,
  );

  return painted - column.center.dx;
}

/// Every className the screen hands to Wind, in tree order: boxes, texts,
/// glyphs, and each button's intent and className (not the button's own
/// insides, which the button component owns).
List<String> _drawnClassNames(WidgetTester tester) {
  return [
    for (final Element element
        in find
            .byWidgetPredicate(
              (Widget widget) =>
                  widget is WDiv ||
                  widget is WText ||
                  widget is WIcon ||
                  widget is MSButton,
            )
            .evaluate())
      if (element.findAncestorWidgetOfExactType<MSButton>() == null)
        switch (element.widget) {
          final WDiv box => 'div ${box.className}',
          final WText text => 'text ${text.className}',
          final WIcon icon => 'icon ${icon.className}',
          final MSButton button =>
            'button ${button.intent.name} '
                '${button.className}',
          _ => '',
        },
  ];
}

/// The waiting state on the 800 by 600 test window, with guest sign-in on.
const List<String> _waitingLook = [
  'div rounded-2xl bg-white dark:bg-gray-800 border border-gray-200 '
      'dark:border-gray-700 p-4 lg:p-8 flex flex-col items-center',
  'div w-full flex flex-row justify-end mb-2',
  'div p-2 rounded-lg duration-150 bg-transparent hover:bg-gray-100 '
      'dark:hover:bg-gray-800 flex items-center justify-center focus:ring-2 '
      'focus:ring-[#3b82f6] focus:rounded-lg',
  'icon text-2xl text-gray-500 dark:text-gray-400',
  'text text-2xl font-bold text-gray-900 dark:text-white text-center',
  'text text-sm text-gray-600 dark:text-gray-400 text-center',
  'div w-full flex flex-col items-center gap-4',
  'div w-full flex flex-row items-center gap-4',
  'div p-2 bg-white dark:bg-white rounded-xl border border-gray-200 '
      'dark:border-gray-200',
  'div w-32 h-32',
  'div flex-1 flex flex-col items-start gap-2',
  'text text-3xl font-mono font-bold tracking-widest text-gray-900 '
      'dark:text-gray-50',
  'div flex flex-col items-start gap-1',
  'text text-sm text-gray-500 dark:text-gray-400',
  'text text-base font-medium text-gray-900 dark:text-gray-50',
  'text text-sm text-gray-500 dark:text-gray-400',
  'div w-full flex flex-col items-stretch gap-3',
  'button secondary w-full',
  'button secondary w-full bg-transparent text-gray-600 dark:text-gray-400 '
      'hover:bg-gray-50 dark:hover:bg-gray-800 hover:opacity-90',
];

/// The signed-in state on the same window.
const List<String> _signedInLook = [
  'div rounded-2xl bg-white dark:bg-gray-800 border border-gray-200 '
      'dark:border-gray-700 p-4 lg:p-8 flex flex-col items-center',
  'div w-full flex flex-row justify-end mb-2',
  'div p-2 rounded-lg duration-150 bg-transparent hover:bg-gray-100 '
      'dark:hover:bg-gray-800 flex items-center justify-center focus:ring-2 '
      'focus:ring-[#3b82f6] focus:rounded-lg',
  'icon text-2xl text-gray-500 dark:text-gray-400',
  'div w-full flex flex-col items-center gap-4',
  'div w-full flex flex-col items-center gap-4',
  'text text-2xl font-bold text-gray-900 dark:text-white text-center',
  'div flex flex-col items-center gap-1',
  'text text-lg font-semibold text-gray-900 dark:text-gray-50 text-center',
  'text text-sm text-gray-500 dark:text-gray-400 text-center',
  'div w-full flex flex-col items-stretch',
  'button primary w-full bg-primary hover:bg-primary/80 text-white '
      'font-semibold',
];

void main() {
  late FakeNetworkDriver server;

  /// The driver a dropped session is revoked on.
  late FakeNetworkDriver revoker;

  /// The poll answers [pollError] (HTTP 400 `{error}`) every time, or
  /// [poll] when one is given.
  void arrange({
    String pollError = 'authorization_pending',
    MagicResponse? poll,
  }) {
    server = Http.fake((MagicRequest request) {
      if (request.url == MagicStarterDeviceCodeController.issuePath) {
        return _issued();
      }

      return poll ?? Http.response({'error': pollError}, 400);
    });

    // A session dropped with the screen is revoked on a driver of the
    // controller's own, which a real one would leave a request timer on.
    revoker = FakeNetworkDriver(
      stubs: (MagicRequest request) => Http.response({}),
    );
    Magic.put<MagicStarterDeviceCodeController>(
      MagicStarterDeviceCodeController(driver: () => revoker),
    );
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
    EventDispatcher.instance.clear();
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

    Finder action(String key) => find.ancestor(
      of: find.text(trans(key)),
      matching: find.byType(MSButton),
    );

    /// The test font draws every glyph as wide as it is high, so the shipped
    /// labels are wider here than on a device: these are short enough for two
    /// buttons, and not for three, to fit the 416 px of the stock card.
    Future<void> shortLabels() async {
      Translator.instance.setLoader(
        const _ShippedCatalogueLoader({
          'magic_starter.device_code.email_button': 'Email',
          'magic_starter.device_code.new_code_button': 'New code',
          'magic_starter.auth.continue_as_guest': 'Guest mode',
        }),
      );
      await Translator.instance.setLocale(const Locale('en'));
    }

    testWidgets('a row of actions at their own width wraps in the shipped '
        'card instead of overflowing', (tester) async {
      await shortLabels();
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          actionLayout: MagicStarterDeviceActionLayout.row,
          actionButtonFill: false,
          showNewCodeWhileWaiting: true,
        ),
      );
      arrange();

      await mountOnTelevision(
        tester,
        (Widget child) =>
            MagicStarter.view.makeLayout('layout.guest', child: child),
      );

      expect(tester.takeException(), isNull);
      final Rect email = tester.getRect(
        action('magic_starter.device_code.email_button'),
      );
      final Rect newCode = tester.getRect(
        action('magic_starter.device_code.new_code_button'),
      );
      final Rect guest = tester.getRect(
        action('magic_starter.auth.continue_as_guest'),
      );
      // The two that fit share the first line; the third starts the next one,
      // the same 12 px gap away in both directions.
      expect(newCode.center.dy, moreOrLessEquals(email.center.dy));
      expect(newCode.left - email.right, moreOrLessEquals(12));
      expect(guest.left, moreOrLessEquals(email.left));
      expect(guest.top - email.bottom, moreOrLessEquals(12));
    });

    testWidgets('two actions that fit stay on one line at their own width', (
      tester,
    ) async {
      await shortLabels();
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          actionLayout: MagicStarterDeviceActionLayout.row,
          actionButtonFill: false,
        ),
      );
      arrange();

      await mountOnTelevision(
        tester,
        (Widget child) =>
            MagicStarter.view.makeLayout('layout.guest', child: child),
      );

      expect(tester.takeException(), isNull);
      expect(
        tester.getCenter(action('magic_starter.auth.continue_as_guest')).dy,
        moreOrLessEquals(
          tester.getCenter(action('magic_starter.device_code.email_button')).dy,
        ),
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

  group('with a device theme', () {
    String? classNameOf(WidgetTester tester, String data) => tester
        .widget<WText>(
          find.byWidgetPredicate(
            (Widget widget) => widget is WText && widget.data == data,
          ),
        )
        .className;

    /// The classNames of the boxes around the QR code, innermost first.
    List<String?> qrBoxes(WidgetTester tester) => tester
        .widgetList<WDiv>(
          find.ancestor(
            of: find.byType(PrettyQrView),
            matching: find.byType(WDiv),
          ),
        )
        .map((WDiv box) => box.className)
        .toList();

    Finder waitingLine() =>
        find.text(trans('magic_starter.device_code.waiting'));

    testWidgets('sets no hook by default: the title is the auth title and no '
        'waiting line shows', (tester) async {
      arrange();

      await mount(tester);

      expect(
        classNameOf(tester, trans('magic_starter.titles.device_code')),
        MagicStarter.authTheme.titleClassName,
      );
      expect(waitingLine(), findsNothing);
      // The test window is 600 high, short enough for the tighter sizes.
      expect(qrBoxes(tester).take(2), ['w-32 h-32', contains('p-2 bg-white')]);
    });

    testWidgets('hands its classNames to the title, code, address, countdown '
        'and QR code', (tester) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          codeTitleClassName: 'device-title',
          codeClassName: 'device-code',
          urlLabelClassName: 'device-url-label',
          urlClassName: 'device-url',
          countdownClassName: 'device-countdown',
          qrSizeClassName: 'w-40 h-40',
          qrFrameClassName: 'p-4 bg-white rounded-2xl',
        ),
      );
      arrange();

      await mount(tester);

      expect(
        classNameOf(tester, trans('magic_starter.titles.device_code')),
        'device-title',
      );
      expect(classNameOf(tester, _userCode), 'device-code');
      expect(
        classNameOf(tester, trans('magic_starter.device_code.url_label')),
        'device-url-label',
      );
      expect(classNameOf(tester, _uri), 'device-url');
      expect(
        classNameOf(
          tester,
          trans('magic_starter.device_code.expires_in', {'time': '10:00'}),
        ),
        'device-countdown',
      );
      expect(qrBoxes(tester).take(2), [
        'w-40 h-40',
        'p-4 bg-white rounded-2xl',
      ]);
    });

    testWidgets('shows the waiting line with its dot while waiting, and drops '
        'it once the code expires', (tester) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          showWaitingLine: true,
          waitingClassName: 'device-waiting',
          waitingDotClassName: 'device-dot',
        ),
      );
      arrange(pollError: 'expired_token');

      await mount(tester);

      expect(waitingLine(), findsOneWidget);
      expect(
        classNameOf(tester, trans('magic_starter.device_code.waiting')),
        'device-waiting',
      );
      expect(
        find.byWidgetPredicate(
          (Widget widget) => widget is WDiv && widget.className == 'device-dot',
        ),
        findsOneWidget,
      );

      await tester.pump(const Duration(seconds: 5));

      expect(waitingLine(), findsNothing);
    });

    testWidgets('puts the QR code after the code on the end side', (
      tester,
    ) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(qrSide: MagicStarterDeviceQrSide.end),
      );
      arrange();

      await mount(tester);

      expect(
        tester.getRect(find.text(_userCode)).right,
        lessThan(tester.getRect(find.byType(PrettyQrView)).left),
      );
    });

    testWidgets('lays the actions out in one row, with a new code while '
        'waiting and no guest button', (tester) async {
      Config.set('magic_starter.features.guest_auth', true);
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          actionLayout: MagicStarterDeviceActionLayout.row,
          showNewCodeWhileWaiting: true,
          hideGuestButton: true,
        ),
      );
      arrange();

      await mount(tester);

      final Finder email = find.text(
        trans('magic_starter.device_code.email_button'),
      );
      final Finder newCode = find.text(
        trans('magic_starter.device_code.new_code_button'),
      );
      expect(newCode, findsOneWidget);
      expect(
        find.text(trans('magic_starter.auth.continue_as_guest')),
        findsNothing,
      );
      expect(
        tester.getCenter(email).dy,
        moreOrLessEquals(tester.getCenter(newCode).dy),
      );
      expect(tester.takeException(), isNull);

      await tester.tap(newCode);
      await tester.pump();

      expect(count(MagicStarterDeviceCodeController.issuePath), 2);
    });

    String? actionOf(WidgetTester tester, String key) => tester
        .widget<MSButton>(
          find.ancestor(
            of: find.text(trans(key)),
            matching: find.byType(MSButton),
          ),
        )
        .className;

    testWidgets('keeps the stock action classNames when it sets none', (
      tester,
    ) async {
      Config.set('magic_starter.features.guest_auth', true);
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(showNewCodeWhileWaiting: true),
      );
      arrange();

      await mount(tester);

      expect(
        actionOf(tester, 'magic_starter.device_code.email_button'),
        'w-full',
      );
      expect(
        actionOf(tester, 'magic_starter.device_code.new_code_button'),
        'w-full',
      );
      expect(
        actionOf(tester, 'magic_starter.auth.continue_as_guest'),
        MagicStarter.authTheme.guestButtonClassName,
      );
    });

    testWidgets('appends its action className to each action of the waiting '
        'screen', (tester) async {
      Config.set('magic_starter.features.guest_auth', true);
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          showNewCodeWhileWaiting: true,
          actionButtonClassName: 'device-action',
        ),
      );
      arrange();

      await mount(tester);

      expect(
        actionOf(tester, 'magic_starter.device_code.email_button'),
        'w-full device-action',
      );
      expect(
        actionOf(tester, 'magic_starter.device_code.new_code_button'),
        'w-full device-action',
      );
      expect(
        actionOf(tester, 'magic_starter.auth.continue_as_guest'),
        '${MagicStarter.authTheme.guestButtonClassName} device-action',
      );
    });

    testWidgets('appends its action className to the new code button of a '
        'retry state', (tester) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(actionButtonClassName: 'device-action'),
      );
      arrange(pollError: 'expired_token');

      await mount(tester);
      await tester.pump(const Duration(seconds: 5));

      expect(
        actionOf(tester, 'magic_starter.device_code.new_code_button'),
        '${MagicStarter.formTheme.primaryButtonClassName} device-action',
      );
    });

    testWidgets('appends its action className to Continue', (tester) async {
      Config.set('magic_starter.features.device_code_signed_in', true);
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(actionButtonClassName: 'device-action'),
      );
      arrange(
        poll: Http.response({
          'data': {
            'token': 'session-token',
            'user': {'id': 'user-ada', 'name': 'Ada'},
          },
        }),
      );

      await mount(tester);
      await tester.pump(const Duration(seconds: 5));

      expect(
        actionOf(tester, 'magic_starter.device_code.continue_button'),
        '${MagicStarter.formTheme.primaryButtonClassName} device-action',
      );
    });

    testWidgets('shows who signed in after approval and continues on '
        'Continue', (tester) async {
      Config.set('magic_starter.features.device_code_signed_in', true);
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          doneMarkIcon: Icons.check,
          signedInNameClassName: 'device-name',
        ),
      );
      arrange(
        poll: Http.response({
          'data': {
            'token': 'session-token',
            'user': {
              'id': 'user-ada',
              'name': 'Ada',
              'email': 'ada@example.com',
            },
          },
        }),
      );

      await mount(tester);
      await tester.pump(const Duration(seconds: 5));

      expect(
        find.text(trans('magic_starter.device_code.signed_in_as')),
        findsOneWidget,
      );
      expect(classNameOf(tester, 'Ada'), 'device-name');
      expect(find.text('ada@example.com'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(find.byType(PrettyQrView), findsNothing);
      expect(
        find.text(trans('magic_starter.device_code.email_button')),
        findsNothing,
      );
      expect(Auth.check(), isFalse);

      await tester.tap(
        find.text(trans('magic_starter.device_code.continue_button')),
      );
      await tester.pump();

      expect(Auth.check(), isTrue);
    });

    // A television has no pointer: the action that held focus is gone once the
    // approval lands, and Continue has to take it or the remote has nothing
    // to press.
    testWidgets('gives Continue the focus the removed actions held', (
      tester,
    ) async {
      Config.set('magic_starter.features.device_code_signed_in', true);
      arrange(
        poll: Http.response({
          'data': {
            'token': 'session-token',
            'user': {'id': 'user-ada', 'name': 'Ada'},
          },
        }),
      );

      await mount(tester);
      final Element email = tester.element(
        find.text(trans('magic_starter.device_code.email_button')),
      );
      Focus.of(email).requestFocus();
      await tester.pump();
      expect(FocusManager.instance.primaryFocus, isNotNull);

      await tester.pump(const Duration(seconds: 5));
      await tester.pump();

      final BuildContext? focused = FocusManager.instance.primaryFocus?.context;
      expect(focused, isNotNull);
      final MSButton? holder = focused!
          .findAncestorWidgetOfExactType<MSButton>();
      expect(holder, isNotNull);
      expect(
        holder!.child,
        isA<WText>().having(
          (WText text) => text.data,
          'label',
          trans('magic_starter.device_code.continue_button'),
        ),
      );
    });
  });

  // The route sits behind `guest`, and the guard bumps the auth state before
  // it finishes caching the user, so the router leaves the screen while
  // `Auth.login` is still awaiting. Pressing Continue is the confirmation: the
  // screen going away mid-login must not undo it.
  group('Continue behind the guest middleware', () {
    testWidgets('keeps the viewer signed in with the confirmed token when the '
        'redirect closes the screen mid-login', (tester) async {
      Config.set('magic_starter.features.device_code_signed_in', true);
      Kernel.registerAll({
        'guest': () => RedirectIfAuthenticated(),
        'auth': () => EnsureAuthenticated(),
      });
      final Completer<void> gate = Completer<void>();
      Event.listen<AuthLogin>(() => _HoldLogin(gate));
      int logouts = 0;
      Event.listen<AuthLogout>(() => _CountLogout(() => logouts++));
      arrange(
        poll: Http.response({
          'data': {
            'token': 'session-token',
            'user': {'id': 'user-ada', 'name': 'Ada'},
          },
        }),
      );
      MagicRoute.page('/', () => const Text('home-page'));
      registerMagicStarterAuthRoutes();
      MagicRouter.instance.setInitialLocation(
        MagicStarterConfig.deviceCodeRoute(),
      );

      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: MagicRouter.instance.routerConfig,
          builder: (context, child) =>
              WindTheme(data: WindThemeData(), child: child!),
        ),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();

      await tester.tap(
        find.text(trans('magic_starter.device_code.continue_button')),
      );
      await tester.pumpAndSettle();

      // The guard redirected the screen away while the login was in flight.
      expect(find.text('home-page'), findsOneWidget);

      gate.complete();
      await tester.pumpAndSettle();

      expect(Auth.check(), isTrue);
      expect(logouts, 0);
      expect(revoker.recorded, isEmpty);
    });

    testWidgets('a sign-in that cancelled a deletion ends on the app\'s page '
        'after the redirect closed the screen mid-login', (tester) async {
      Config.set('magic_starter.features.device_code_signed_in', true);
      Config.set('magic_starter.routes.deletion_cancelled', '/welcome-back');
      Kernel.registerAll({
        'guest': () => RedirectIfAuthenticated(),
        'auth': () => EnsureAuthenticated(),
      });
      final Completer<void> gate = Completer<void>();
      Event.listen<AuthLogin>(() => _HoldLogin(gate));
      arrange(
        poll: Http.response({
          'data': {
            'token': 'session-token',
            'user': {'id': 'user-ada', 'name': 'Ada'},
            'deletion_cancelled': true,
          },
        }),
      );
      MagicRoute.page('/', () => const Text('home-page'));
      MagicRoute.page('/welcome-back', () => const Text('welcome-back-page'));
      registerMagicStarterAuthRoutes();
      MagicRouter.instance.setInitialLocation(
        MagicStarterConfig.deviceCodeRoute(),
      );

      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: MagicRouter.instance.routerConfig,
          builder: (context, child) =>
              WindTheme(data: WindThemeData(), child: child!),
        ),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();

      await tester.tap(
        find.text(trans('magic_starter.device_code.continue_button')),
      );
      await tester.pumpAndSettle();
      expect(find.text('home-page'), findsOneWidget);

      gate.complete();
      await tester.pumpAndSettle();

      expect(Auth.check(), isTrue);
      expect(MagicRouter.instance.currentPath, '/welcome-back');
      expect(find.text('welcome-back-page'), findsOneWidget);
      expect(find.text(trans('social.deletion_cancelled')), findsNothing);
      expect(MagicRouter.instance.routerConfig.canPop(), isFalse);
      expect(revoker.recorded, isEmpty);
    });
  });

  group('with the layout hooks', () {
    Finder box(String className) => find.byWidgetPredicate(
      (Widget widget) => widget is WDiv && widget.className == className,
    );

    Finder labelled(String key) => find.text(trans(key));

    String? classNameOf(WidgetTester tester, String data) => tester
        .widget<WText>(
          find.byWidgetPredicate(
            (Widget widget) => widget is WText && widget.data == data,
          ),
        )
        .className;

    MSButton buttonOf(WidgetTester tester, String key) =>
        tester.widget<MSButton>(
          find.ancestor(of: labelled(key), matching: find.byType(MSButton)),
        );

    // The QR image is protected on the widget; its diagnostics carry it.
    int levelOf(WidgetTester tester) =>
        (tester
                    .widget<PrettyQrView>(find.byType(PrettyQrView))
                    .toDiagnosticsNode()
                    .getProperties()
                    .firstWhere(
                      (DiagnosticsNode node) => node.name == 'qrImage',
                    )
                    .value!
                as QrImage)
            .errorCorrectLevel;

    MagicResponse approval() => Http.response({
      'data': {
        'token': 'session-token',
        'user': {'id': 'user-ada', 'name': 'Ada', 'email': 'ada@example.com'},
      },
    });

    testWidgets('draws the code alone at error correction M by default', (
      tester,
    ) async {
      arrange();

      await mount(tester);

      expect(levelOf(tester), QrErrorCorrectLevel.M);
      expect(find.byType(WIcon), findsOneWidget);
    });

    testWidgets('draws its centre mark over the QR code at error correction '
        'H', (tester) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          qrCenterIcon: Icons.play_arrow,
          qrCenterClassName: 'qr-mark',
          qrCenterIconClassName: 'qr-mark-icon',
        ),
      );
      arrange();

      await mount(tester);

      expect(levelOf(tester), QrErrorCorrectLevel.H);
      final Finder mark = find.descendant(
        of: box('qr-mark'),
        matching: find.byWidgetPredicate(
          (Widget widget) =>
              widget is WIcon &&
              widget.icon == Icons.play_arrow &&
              widget.className == 'qr-mark-icon',
        ),
      );
      expect(mark, findsOneWidget);
      expect(
        tester.getCenter(mark),
        offsetMoreOrLessEquals(tester.getCenter(find.byType(PrettyQrView))),
      );
    });

    const Key logo = ValueKey('qr-logo');

    testWidgets('draws the widget of its centre builder in the mark box, at '
        'error correction H', (tester) async {
      MagicStarter.useDeviceTheme(
        MagicStarterDeviceTheme(
          qrCenterClassName: 'qr-mark',
          qrCenterBuilder: (context) =>
              const SizedBox(key: logo, width: 16, height: 16),
        ),
      );
      arrange();

      await mount(tester);

      expect(levelOf(tester), QrErrorCorrectLevel.H);
      final Finder mark = find.descendant(
        of: box('qr-mark'),
        matching: find.byKey(logo),
      );
      expect(mark, findsOneWidget);
      expect(tester.getSize(mark), const Size(16, 16));
      expect(
        tester.getCenter(mark),
        offsetMoreOrLessEquals(tester.getCenter(find.byType(PrettyQrView))),
      );
    });

    testWidgets('draws the code and the address through the code builder', (
      tester,
    ) async {
      MagicStarterDeviceCodeParts? drawn;
      MagicStarter.useDeviceTheme(
        MagicStarterDeviceTheme(
          codeBuilder: (context, parts) {
            drawn = parts;

            return const SizedBox(key: logo, width: 16, height: 16);
          },
        ),
      );
      arrange();

      await mount(tester);

      final controller = MagicStarterDeviceCodeController.instance;
      expect(find.byKey(logo), findsOneWidget);
      expect(drawn!.userCode, controller.userCode);
      expect(drawn!.verificationUri, controller.verificationUri);
      expect(find.text(controller.userCode!), findsNothing);
      expect(find.text(controller.verificationUri!), findsNothing);
      expect(
        find.text(trans('magic_starter.device_code.url_label')),
        findsNothing,
      );
      expect(find.byType(PrettyQrView), findsOneWidget);
    });

    testWidgets('keeps the QR code when the code builder throws', (
      tester,
    ) async {
      MagicStarter.useDeviceTheme(
        MagicStarterDeviceTheme(
          codeBuilder: (context, parts) => throw StateError('host'),
        ),
      );
      arrange();

      await mount(tester);

      expect(tester.takeException(), isStateError);
      expect(find.byType(PrettyQrView), findsOneWidget);
    });

    testWidgets('draws the centre builder instead of the glyph', (
      tester,
    ) async {
      MagicStarter.useDeviceTheme(
        MagicStarterDeviceTheme(
          qrCenterIcon: Icons.play_arrow,
          qrCenterBuilder: (context) =>
              const SizedBox(key: logo, width: 16, height: 16),
        ),
      );
      arrange();

      await mount(tester);

      expect(find.byKey(logo), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (Widget widget) => widget is WIcon && widget.icon == Icons.play_arrow,
        ),
        findsNothing,
      );
    });

    // Through the transforms above it, unlike `getSize`.
    Rect painted(WidgetTester tester, Finder finder) => Rect.fromPoints(
      tester.getTopLeft(finder),
      tester.getBottomRight(finder),
    );

    const Widget largeLogo = SizedBox(key: logo, width: 200, height: 200);

    for (final (double window, double code, double cap)
        in <(double, double, double)>[(600, 128, 24), (900, 176, 33)]) {
      testWidgets('holds a large centre widget to $cap of a $code code', (
        tester,
      ) async {
        tester.view.physicalSize = Size(800, window);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        MagicStarter.useDeviceTheme(
          MagicStarterDeviceTheme(qrCenterBuilder: (context) => largeLogo),
        );
        arrange();

        await mount(tester);

        expect(tester.getSize(find.byType(PrettyQrView)), Size.square(code));
        expect(painted(tester, find.byKey(logo)).size, Size.square(cap));
      });
    }

    for (final String boxClassName in <String>[
      'w-14 h-14 bg-white',
      'w-14 h-14 flex items-center justify-center bg-white',
    ]) {
      testWidgets('caps the centre widget at its share of a 288 code in a '
          '"$boxClassName" box', (tester) async {
        MagicStarter.useDeviceTheme(
          MagicStarterDeviceTheme(
            qrSizeClassName: 'w-72 h-72',
            qrCenterClassName: boxClassName,
            qrCenterBuilder: (context) => largeLogo,
          ),
        );
        arrange();

        await mount(tester);

        expect(tester.getSize(find.byType(PrettyQrView)), const Size(288, 288));
        final Rect mark = painted(tester, find.byKey(logo));
        expect(mark.size, const Size(54, 54));
        expect(
          mark.center,
          offsetMoreOrLessEquals(tester.getCenter(find.byType(PrettyQrView))),
        );
      });

      testWidgets('leaves a small centre widget its own size in a '
          '"$boxClassName" box', (tester) async {
        MagicStarter.useDeviceTheme(
          MagicStarterDeviceTheme(
            qrSizeClassName: 'w-72 h-72',
            qrCenterClassName: boxClassName,
            qrCenterBuilder: (context) =>
                const SizedBox(key: logo, width: 16, height: 16),
          ),
        );
        arrange();

        await mount(tester);

        expect(painted(tester, find.byKey(logo)).size, const Size(16, 16));
      });
    }

    testWidgets('paints an oversized glyph widget inside the cap', (
      tester,
    ) async {
      MagicStarter.useDeviceTheme(
        MagicStarterDeviceTheme(
          qrCenterBuilder: (context) =>
              const Icon(Icons.play_arrow, key: logo, size: 64),
        ),
      );
      arrange();

      await mount(tester);

      // An `Icon` paints its glyph at `size` however small its box is, so it
      // is laid out whole and scaled, not squeezed.
      expect(tester.getSize(find.byKey(logo)), const Size(64, 64));
      expect(painted(tester, find.byKey(logo)).size, const Size(24, 24));
    });

    testWidgets('scales a tall column down into the cap instead of letting it '
        'overflow', (tester) async {
      MagicStarter.useDeviceTheme(
        MagicStarterDeviceTheme(
          qrCenterBuilder: (context) => const Column(
            key: logo,
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(width: 50, height: 100),
              SizedBox(width: 50, height: 100),
            ],
          ),
        ),
      );
      arrange();

      await mount(tester);

      expect(tester.takeException(), isNull);
      expect(painted(tester, find.byKey(logo)).size, const Size(6, 24));
    });

    testWidgets('keeps the centre mark out of the screen reader\'s tree', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      MagicStarter.useDeviceTheme(
        MagicStarterDeviceTheme(
          qrCenterBuilder: (context) => Semantics(
            label: 'Brand mark',
            child: const SizedBox(key: logo, width: 16, height: 16),
          ),
        ),
      );
      arrange();

      await mount(tester);

      expect(find.byKey(logo), findsOneWidget);
      expect(find.bySemanticsLabel('Brand mark'), findsNothing);
      semantics.dispose();
    });

    testWidgets('stacks the countdown under the waiting line by default', (
      tester,
    ) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(showWaitingLine: true),
      );
      arrange();

      await mount(tester);

      expect(
        tester.getRect(find.textContaining('10:00')).top,
        greaterThanOrEqualTo(
          tester.getRect(labelled('magic_starter.device_code.waiting')).bottom,
        ),
      );
    });

    testWidgets('puts the waiting line and the countdown on one row', (
      tester,
    ) async {
      // Small type, so both fit beside the QR in the wide test font.
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          showWaitingLine: true,
          statusLayout: MagicStarterDeviceStatusLayout.row,
          waitingClassName: 'text-[5px]',
          countdownClassName: 'text-[5px]',
        ),
      );
      arrange();

      await mount(tester);

      final Rect waiting = tester.getRect(
        labelled('magic_starter.device_code.waiting'),
      );
      final Rect countdown = tester.getRect(find.textContaining('10:00'));
      expect(countdown.center.dy, moreOrLessEquals(waiting.center.dy));
      expect(countdown.left, greaterThan(waiting.right));
      expect(tester.takeException(), isNull);
    });

    testWidgets('drops the countdown under the waiting line where the row is '
        'too narrow for both', (tester) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          showWaitingLine: true,
          statusLayout: MagicStarterDeviceStatusLayout.row,
        ),
      );
      arrange();

      await mount(tester);

      final Rect waiting = tester.getRect(
        labelled('magic_starter.device_code.waiting'),
      );
      final Rect countdown = tester.getRect(find.textContaining('10:00'));
      expect(countdown.top, greaterThanOrEqualTo(waiting.bottom));
      expect(tester.takeException(), isNull);
    });

    testWidgets('gives the actions its intent', (tester) async {
      Config.set('magic_starter.features.guest_auth', true);
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          showNewCodeWhileWaiting: true,
          actionButtonIntent: ButtonIntent.ghost,
        ),
      );
      arrange();

      await mount(tester);

      for (final String key in [
        'magic_starter.device_code.email_button',
        'magic_starter.device_code.new_code_button',
        'magic_starter.auth.continue_as_guest',
      ]) {
        expect(buttonOf(tester, key).intent, ButtonIntent.ghost, reason: key);
      }
    });

    double widthOf(WidgetTester tester, String key) => tester
        .getSize(
          find.ancestor(of: labelled(key), matching: find.byType(MSButton)),
        )
        .width;

    /// The nearest box with [className] around the button labelled [key].
    double columnOf(WidgetTester tester, String key, String className) => tester
        .getSize(
          find.ancestor(of: labelled(key), matching: box(className)).first,
        )
        .width;

    testWidgets('leaves each action at its own width in a row', (tester) async {
      Config.set('magic_starter.features.guest_auth', true);
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          actionLayout: MagicStarterDeviceActionLayout.row,
          actionButtonFill: false,
        ),
      );
      arrange();

      await mount(tester);

      final Finder email = labelled('magic_starter.device_code.email_button');
      expect(
        buttonOf(tester, 'magic_starter.device_code.email_button').className,
        '',
      );
      expect(find.ancestor(of: email, matching: box('flex-1')), findsNothing);
      const String row = 'w-full wrap items-center gap-3';
      for (final String key in [
        'magic_starter.device_code.email_button',
        'magic_starter.auth.continue_as_guest',
      ]) {
        expect(
          widthOf(tester, key),
          lessThan(columnOf(tester, key, row) / 2),
          reason: key,
        );
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('lines stacked actions at their own width up at the start', (
      tester,
    ) async {
      Config.set('magic_starter.features.guest_auth', true);
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          actionButtonFill: false,
          actionButtonClassName: 'device-action',
        ),
      );
      arrange();

      await mount(tester);

      expect(
        buttonOf(tester, 'magic_starter.device_code.email_button').className,
        'device-action',
      );
      const String column = 'w-full flex flex-col items-start gap-3';
      expect(box(column), findsOneWidget);
      final String guest = buttonOf(
        tester,
        'magic_starter.auth.continue_as_guest',
      ).className!;
      expect(guest.split(RegExp(r'\s+')), isNot(contains('w-full')));
      expect(guest, endsWith('device-action'));
      for (final String key in [
        'magic_starter.device_code.email_button',
        'magic_starter.auth.continue_as_guest',
      ]) {
        expect(
          widthOf(tester, key),
          lessThan(columnOf(tester, key, column) / 2),
          reason: key,
        );
      }
    });

    testWidgets('lets Continue fill its column by default', (tester) async {
      Config.set('magic_starter.features.device_code_signed_in', true);
      arrange(poll: approval());

      await mount(tester);
      await tester.pump(const Duration(seconds: 5));

      const String key = 'magic_starter.device_code.continue_button';
      expect(
        widthOf(tester, key),
        columnOf(tester, key, 'w-full flex flex-col items-center gap-4'),
      );
    });

    testWidgets('leaves Continue at its own width, which a host width sets', (
      tester,
    ) async {
      Config.set('magic_starter.features.device_code_signed_in', true);
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(actionButtonFill: false),
      );
      arrange(poll: approval());

      await mount(tester);
      await tester.pump(const Duration(seconds: 5));

      const String key = 'magic_starter.device_code.continue_button';
      expect(
        find.ancestor(
          of: labelled(key),
          matching: box('w-full flex flex-col items-stretch'),
        ),
        findsNothing,
      );
      expect(
        widthOf(tester, key),
        lessThan(
          columnOf(tester, key, 'w-full flex flex-col items-center gap-4') / 2,
        ),
      );

      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          actionButtonFill: false,
          actionButtonClassName: 'w-[300px]',
        ),
      );
      await tester.pumpWidget(const SizedBox());
      arrange(poll: approval());
      await mount(tester);
      await tester.pump(const Duration(seconds: 5));

      expect(widthOf(tester, key), 300);
    });

    testWidgets('sets the gap beside the QR code and the width of the text '
        'column', (tester) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          codeRowGapClassName: 'gap-12',
          codeColumnClassName: 'w-[240px]',
        ),
      );
      arrange();

      await mount(tester);

      expect(box('w-full flex flex-row items-center gap-12'), findsOneWidget);
      expect(box('w-[240px] flex flex-col items-start gap-2'), findsOneWidget);
      expect(
        tester.getRect(find.text(_userCode)).left -
            tester.getRect(find.byType(PrettyQrView)).right,
        greaterThanOrEqualTo(48),
      );
    });

    for (final double textScale in <double>[1, 2]) {
      testWidgets('scales a code wider than its column down to it, at text '
          'size x$textScale', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        MagicStarter.useDeviceTheme(
          const MagicStarterDeviceTheme(
            codeClassName: 'text-4xl whitespace-nowrap',
            codeColumnClassName: 'w-[200px]',
          ),
        );
        arrange();

        await mount(tester);

        final Finder code = find.descendant(
          of: find.byWidgetPredicate(
            (Widget widget) => widget is WText && widget.data == _userCode,
          ),
          matching: find.byType(RichText),
        );
        final RenderParagraph paragraph = tester.renderObject(code);
        expect(
          paragraph.size.width,
          greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity)),
          reason: 'the whole code is laid out on one line',
        );
        expect(tester.getRect(code).width, lessThanOrEqualTo(200.1));
      });
    }

    testWidgets('keeps the heading across the top of the card by default', (
      tester,
    ) async {
      arrange();

      await mount(tester);

      expect(
        tester.getRect(labelled('magic_starter.titles.device_code')).bottom,
        lessThan(tester.getRect(find.byType(PrettyQrView)).top),
      );
    });

    testWidgets('moves the heading and subtitle into the text column beside '
        'the QR code', (tester) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          headingInCodeColumn: true,
          codeTitleClassName: 'device-title',
        ),
      );
      arrange();

      await mount(tester);

      final Finder title = labelled('magic_starter.titles.device_code');
      final Finder subtitle = labelled('magic_starter.device_code.subtitle');
      final Rect qr = tester.getRect(find.byType(PrettyQrView));
      expect(title, findsOneWidget);
      expect(subtitle, findsOneWidget);
      expect(
        classNameOf(tester, trans('magic_starter.titles.device_code')),
        'device-title',
      );
      expect(tester.getRect(title).left, greaterThan(qr.right));
      expect(tester.getRect(subtitle).left, greaterThan(qr.right));
      expect(
        tester.getRect(title).bottom,
        lessThanOrEqualTo(tester.getRect(find.text(_userCode)).top),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('keeps the heading on the card once the code expires', (
      tester,
    ) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(headingInCodeColumn: true),
      );
      arrange(pollError: 'expired_token');

      await mount(tester);
      await tester.pump(const Duration(seconds: 5));

      expect(labelled('magic_starter.titles.device_code'), findsOneWidget);
    });

    testWidgets('draws no avatar in the signed-in state by default', (
      tester,
    ) async {
      Config.set('magic_starter.features.device_code_signed_in', true);
      arrange(poll: approval());

      await mount(tester);
      await tester.pump(const Duration(seconds: 5));

      expect(find.byType(MSAvatar), findsNothing);
    });

    testWidgets('draws the account photo in the signed-in avatar, the '
        'initial behind it', (tester) async {
      Config.set('magic_starter.features.device_code_signed_in', true);
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(showSignedInAvatar: true),
      );
      arrange(
        poll: Http.response({
          'data': {
            'token': 'session-token',
            'user': {
              'id': 'user-ada',
              'name': 'Ada',
              'profile_photo_url': 'https://example.com/ada.jpg',
            },
          },
        }),
      );

      await mount(tester);
      await tester.pump(const Duration(seconds: 5));

      final MSAvatar avatar = tester.widget<MSAvatar>(find.byType(MSAvatar));
      expect(avatar.photoUrl, 'https://example.com/ada.jpg');
      expect(
        avatar.fallback,
        isA<WText>().having((WText text) => text.data, 'initial', 'A'),
      );
    });

    testWidgets('wraps a long email beside the avatar on a phone, and keeps a '
        'short name next to it', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Config.set('magic_starter.features.device_code_signed_in', true);
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          showSignedInAvatar: true,
          signedInClassName: 'w-full flex flex-col items-start gap-4',
        ),
      );
      const String email =
          'a.very.long.address.for.someone@an-equally-long-domain.example.com';
      arrange(
        poll: Http.response({
          'data': {
            'token': 'session-token',
            'user': {'id': 'user-ada', 'name': 'Ada', 'email': email},
          },
        }),
      );

      await mount(tester);
      await tester.pump(const Duration(seconds: 5));

      expect(tester.takeException(), isNull);
      final Rect avatar = tester.getRect(find.byType(MSAvatar));
      final Rect name = tester.getRect(find.text('Ada'));
      expect(tester.getRect(find.text(email)).right, lessThanOrEqualTo(390));
      expect(name.left - avatar.right, moreOrLessEquals(16));
      expect(name.top, lessThan(avatar.bottom));
    });

    testWidgets('aligns the signed-in state and draws the avatar beside the '
        'account', (tester) async {
      Config.set('magic_starter.features.device_code_signed_in', true);
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          signedInClassName: 'w-full flex flex-col items-start gap-4',
          showSignedInAvatar: true,
          identityAvatarClassName: 'w-16 h-16 rounded-full bg-gray-200',
          identityAvatarTextClassName: 'device-initial',
        ),
      );
      arrange(poll: approval());

      await mount(tester);
      await tester.pump(const Duration(seconds: 5));

      expect(box('w-full flex flex-col items-start gap-4'), findsOneWidget);
      final MSAvatar avatar = tester.widget<MSAvatar>(find.byType(MSAvatar));
      expect(avatar.className, 'w-16 h-16 rounded-full bg-gray-200');
      expect(avatar.photoUrl, isNull);
      expect(classNameOf(tester, 'A'), 'device-initial');
      expect(
        tester.getRect(find.byType(MSAvatar)).right,
        lessThan(tester.getRect(find.text('Ada')).left),
      );
    });
  });

  // A one-line sentence whose className says `text-center` has to paint at
  // the centre of its column, not at its start.
  group('one-line sentences', () {
    for (final (String error, String key) in const [
      ('expired_token', 'magic_starter.device_code.expired'),
      ('access_denied', 'magic_starter.device_code.denied'),
    ]) {
      testWidgets('$key paints at the centre at 440 wide', (tester) async {
        tester.view.physicalSize = const Size(440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        Translator.reset();
        Translator.instance.setLoader(_ShippedCatalogueLoader({key: 'Gone.'}));
        await Translator.instance.setLocale(const Locale('en'));
        arrange(pollError: error);

        await mount(tester);
        await tester.pump(const Duration(seconds: 5));

        final double off = _offCentre(tester, 'Gone.');
        printOnFailure('$key off centre: $off');
        expect(off.abs(), lessThan(1));
      });
    }
  });

  // Pinned from the screen as it stood before the theme grew its layout hooks:
  // a theme that sets none of them has to hand Wind the same classNames.
  group('the default look', () {
    testWidgets('the waiting state draws the classNames it always drew', (
      tester,
    ) async {
      Config.set('magic_starter.features.guest_auth', true);
      arrange();

      await mount(tester);

      expect(_drawnClassNames(tester), _waitingLook);
    });

    testWidgets('the signed-in state draws the classNames it always drew', (
      tester,
    ) async {
      Config.set('magic_starter.features.device_code_signed_in', true);
      arrange(
        poll: Http.response({
          'data': {
            'token': 'session-token',
            'user': {
              'id': 'user-ada',
              'name': 'Ada',
              'email': 'ada@example.com',
            },
          },
        }),
      );

      await mount(tester);
      await tester.pump(const Duration(seconds: 5));

      expect(_drawnClassNames(tester), _signedInLook);
    });
  });

  testWidgets('a Continue that fails offers a new code, which works', (
    tester,
  ) async {
    Config.set('magic_starter.features.device_code_signed_in', true);
    MagicStarter.useUserModel(
      (Map<String, dynamic> data) => throw const FormatException('bad user'),
    );
    arrange(
      poll: Http.response({
        'data': {
          'token': 'session-token',
          'user': {'id': 'user-ada', 'name': 'Ada'},
        },
      }),
    );

    await mount(tester);
    await tester.pump(const Duration(seconds: 5));
    await tester.tap(
      find.text(trans('magic_starter.device_code.continue_button')),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(Auth.check(), isFalse);
    expect(
      find.text(trans('magic_starter.device_code.continue_button')),
      findsNothing,
    );

    await tester.tap(
      find.text(trans('magic_starter.device_code.new_code_button')),
    );
    await tester.pump();

    expect(find.text(_userCode), findsOneWidget);
    expect(count(MagicStarterDeviceCodeController.issuePath), 2);
  });

  group('leaving the screen', () {
    testWidgets('signs nobody in when the approval lands afterwards, and '
        'revokes its token', (tester) async {
      arrange();
      final Completer<MagicResponse> held = Completer<MagicResponse>();
      int polls = 0;
      server = Http.fake((MagicRequest request) async {
        if (request.url == MagicStarterDeviceCodeController.issuePath) {
          return _issued();
        }
        polls++;

        return held.future;
      });

      await mount(tester);
      await tester.pump(const Duration(seconds: 5));
      expect(polls, 1);

      await tester.pumpWidget(const SizedBox());
      held.complete(
        Http.response({
          'data': {
            'token': 'late-token',
            'user': {'id': 'user-ada', 'name': 'Ada'},
          },
        }),
      );
      await tester.pump(const Duration(seconds: 1));

      expect(Auth.check(), isFalse);
      expect(
        revoker.recorded.single.$1.headers['Authorization'],
        'Bearer late-token',
      );
    });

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
