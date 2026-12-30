import 'dart:convert';
import 'dart:math';
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

const String _code = 'BCDFGHJK';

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

MagicResponse _facts({bool sameNetwork = true}) {
  return Http.response({
    'user_code': 'BCDF-GHJK',
    'device': {
      'agent': {
        'browser': '',
        'platform': 'tvOS',
        'app': 'ExampleTV',
        'is_desktop': false,
        'is_mobile': false,
      },
      'reported_name': 'Living room TV',
    },
    'issued_at': DateTime.now()
        .subtract(const Duration(minutes: 3, seconds: 20))
        .toUtc()
        .toIso8601String(),
    'issue_country': 'Germany',
    'approver_country': 'Turkey',
    'same_network': sameNetwork,
  });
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
/// glyphs, each button's intent and className and each field's className
/// (not the insides of a button or a field, which their components own).
List<String> _drawnClassNames(WidgetTester tester) {
  return [
    for (final Element element
        in find
            .byWidgetPredicate(
              (Widget widget) =>
                  widget is WDiv ||
                  widget is WText ||
                  widget is WIcon ||
                  widget is MSButton ||
                  widget is WFormInput,
            )
            .evaluate())
      if (element.findAncestorWidgetOfExactType<MSButton>() == null &&
          element.findAncestorWidgetOfExactType<WFormInput>() == null)
        switch (element.widget) {
          final WDiv box => 'div ${box.className}',
          final WText text => 'text ${text.className}',
          final WIcon icon => 'icon ${icon.className}',
          final MSButton button =>
            'button ${button.intent.name} '
                '${button.className}',
          final WFormInput field => 'field ${field.className}',
          _ => '',
        },
  ];
}

/// The card, its theme toggle, title and subtitle.
const List<String> _cardLook = [
  'div rounded-2xl bg-white dark:bg-gray-800 border border-gray-200 '
      'dark:border-gray-700 p-4 lg:p-8 flex flex-col items-center',
  'div w-full flex flex-row justify-end mb-2',
  'div p-2 rounded-lg duration-150 bg-transparent hover:bg-gray-100 '
      'dark:hover:bg-gray-800 flex items-center justify-center focus:ring-2 '
      'focus:ring-[#3b82f6] focus:rounded-lg',
  'icon text-2xl text-gray-500 dark:text-gray-400',
  'text text-2xl font-bold text-gray-900 dark:text-white text-center',
  'text text-sm text-gray-600 dark:text-gray-400 text-center',
];

const String _bannerLook =
    'div p-3 rounded-xl bg-red-50 dark:bg-red-900/30 border border-red-200 '
    'dark:border-red-800 text-red-700 dark:text-red-300 text-sm text-center';

const String _fieldLook =
    'field w-full px-3 py-3 rounded-lg bg-white dark:bg-gray-800 border '
    'border-gray-200 dark:border-gray-700 text-gray-900 dark:text-white '
    'focus:border-primary error:border-red-500';

const String _muted = 'text text-sm text-gray-500 dark:text-gray-400';

const List<String> _factsLook = [
  'div w-full flex flex-col gap-3',
  'div w-full flex flex-col gap-1',
  'text text-xs font-medium text-gray-500 dark:text-gray-400',
  'text text-lg font-semibold text-gray-900 dark:text-gray-50',
  _muted,
  'div w-full flex flex-col gap-1',
  _muted,
  _muted,
  _muted,
];

// A centred sentence sits in a `w-full` box so its `text-center` centres it
// (#354): the one change to the pinned look, in this list and the approval.
const List<String> _decisionLook = [
  'div w-full',
  'text text-center font-medium text-gray-900 dark:text-gray-50',
  'div w-full flex flex-col items-stretch gap-3',
  'button secondary w-full',
  'button secondary w-full',
];

/// A route code from another network: both warnings, the facts, the field.
const List<String> _readyLook = [
  ..._cardLook,
  'div w-full flex flex-col items-stretch gap-4',
  _bannerLook,
  'text null',
  _bannerLook,
  'text null',
  ..._factsLook,
  _fieldLook,
  ..._decisionLook,
];

/// A route code on the same network: the facts and the code to match.
const List<String> _matchLook = [
  ..._cardLook,
  'div w-full flex flex-col items-stretch gap-4',
  ..._factsLook,
  'div w-full flex flex-col items-center gap-1',
  _muted,
  'text text-4xl font-mono font-bold tracking-widest text-gray-900 '
      'dark:text-gray-50',
  ..._decisionLook,
];

const List<String> _enteringLook = [
  ..._cardLook,
  'div w-full flex flex-col items-stretch gap-4',
  _fieldLook,
  'button primary w-full bg-primary hover:bg-primary/80 text-white '
      'font-semibold',
];

const List<String> _approvedLook = [
  ..._cardLook,
  'div w-full flex flex-col items-stretch gap-4',
  'div w-full',
  'text text-center text-gray-900 dark:text-gray-50',
  'button primary w-full bg-primary hover:bg-primary/80 text-white '
      'font-semibold',
];

void main() {
  late FakeNetworkDriver server;

  /// Answers the lookup with [lookup] and the writes in order from [writes],
  /// the last one repeating.
  void arrange({MagicResponse? lookup, List<MagicResponse> writes = const []}) {
    int next = 0;
    server = Http.fake((MagicRequest request) {
      if (request.method == 'GET') return lookup ?? _facts();

      return writes.isEmpty
          ? Http.response(null, 204)
          : writes[next < writes.length ? next++ : writes.length - 1];
    });
  }

  List<MagicRequest> posts() => [
    for (final entry in server.recorded)
      if (entry.$1.method == 'POST') entry.$1,
  ];

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Config.set('magic_starter.features.device_code', true);
    setUpMagicStarterForTests();
    Log.fake();
    Auth.fake(
      user: MagicStarter.createUser({
        'id': 'user-ada',
        'name': 'Ada',
        'email': 'ada@example.com',
        'has_password': true,
      }),
    );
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

  /// Opens `/auth/device/approve` with [query] behind a real router.
  Future<void> visit(
    WidgetTester tester, [
    Map<String, String> query = const {},
    WindThemeData? theme,
    bool settle = true,
  ]) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    MagicRoute.page('/', () => const Text('home-page'));
    MagicRoute.page('/auth/device/approve', () {
      return MagicStarterDeviceApproveController.instance.deviceApprove();
    });
    MagicRouter.instance.setInitialLocation(
      Uri(
        path: '/auth/device/approve',
        queryParameters: query.isEmpty ? null : query,
      ).toString(),
    );

    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: MagicRouter.instance.routerConfig,
        builder: (context, child) => WindTheme(
          data: theme ?? WindThemeData(),
          child: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      ),
    );
    if (settle) await tester.pumpAndSettle();
  }

  Finder text(String key, [Map<String, String>? replace]) =>
      find.text(trans(key, replace));

  Finder button(String key) =>
      find.ancestor(of: text(key), matching: find.byType(MSButton));

  group('a code typed on a screen of the host', () {
    testWidgets('opens on its facts, from another network too', (tester) async {
      arrange(lookup: _facts(sameNetwork: false));
      final controller = MagicStarterDeviceApproveController.instance;
      expect(await controller.openTyped(_code), isTrue);

      await visit(tester);

      expect(
        button('magic_starter.device_approve.approve_button'),
        findsOneWidget,
      );
      expect(controller.canApprove, isTrue);
      expect(posts(), isEmpty);
      expect(server.recorded, hasLength(1));
    });

    testWidgets('is on no frame of another account', (tester) async {
      arrange();
      final controller = MagicStarterDeviceApproveController.instance;
      await controller.openTyped(_code);
      Auth.fake(
        user: MagicStarter.createUser({'id': 'user-bob', 'name': 'Bob'}),
      );

      await visit(tester, const {}, null, false);

      // The router needs frames of its own before the first of the screen.
      final Finder screen = find.byType(MagicStarterDeviceApproveView);
      for (int frame = 0; frame < 10 && screen.evaluate().isEmpty; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(screen, findsOneWidget);
      expect(find.byType(MSSpinner), findsOneWidget);
      expect(find.textContaining('Living room TV'), findsNothing);

      await tester.pumpAndSettle();

      expect(find.byType(EditableText), findsOneWidget);
      expect(find.textContaining('Living room TV'), findsNothing);
    });
  });

  group('opening the screen', () {
    testWidgets('with no code shows the code field and sends nothing', (
      tester,
    ) async {
      arrange();

      await visit(tester);

      expect(find.byType(EditableText), findsOneWidget);
      expect(
        button('magic_starter.device_approve.lookup_button'),
        findsOneWidget,
      );
      expect(
        button('magic_starter.device_approve.approve_button'),
        findsNothing,
      );
      expect(server.recorded, isEmpty);
    });

    testWidgets('with a code looks it up and approves nothing', (tester) async {
      arrange();

      await visit(tester, {'code': _code, 'entry': 'link'});

      expect(server.recorded.single.$1.method, 'GET');
      expect(server.recorded.single.$1.url, '/auth/device/$_code');
      expect(posts(), isEmpty);
      expect(
        button('magic_starter.device_approve.approve_button'),
        findsOneWidget,
      );
    });

    testWidgets('marks the agent and the name as reported, beside the server '
        'facts', (tester) async {
      arrange();

      await visit(tester, {'code': _code});

      expect(
        text('magic_starter.device_approve.reported_by_device'),
        findsOneWidget,
      );
      expect(find.text('tvOS - ExampleTV'), findsOneWidget);
      expect(
        text('magic_starter.device_approve.reported_name', {
          'name': 'Living room TV',
        }),
        findsOneWidget,
      );
      expect(
        text('magic_starter.device_approve.network_warning', {
          'issue_country': 'Germany',
          'approver_country': 'Turkey',
        }),
        findsNothing,
      );
      expect(
        text('magic_starter.device_approve.issue_country', {
          'country': 'Germany',
        }),
        findsOneWidget,
      );
      expect(
        text('magic_starter.device_approve.approver_country', {
          'country': 'Turkey',
        }),
        findsOneWidget,
      );
      expect(
        text('magic_starter.device_approve.issued', {'minutes': '3'}),
        findsOneWidget,
      );
      expect(
        text('magic_starter.device_approve.confirm_prompt'),
        findsOneWidget,
      );
      expect(find.text('BCDF-GHJK'), findsOneWidget);
    });

    testWidgets('an expired code says so and offers the field again', (
      tester,
    ) async {
      arrange(lookup: Http.response({'error': 'invalid_code'}, 404));

      await visit(tester, {'code': _code});

      expect(text('magic_starter.device_approve.invalid'), findsOneWidget);
      expect(find.byType(EditableText), findsOneWidget);
      expect(
        button('magic_starter.device_approve.approve_button'),
        findsNothing,
      );
    });
  });

  testWidgets('a lookup with no answer shows the failure and retries', (
    tester,
  ) async {
    int lookups = 0;
    server = Http.fake((MagicRequest request) {
      lookups++;
      if (lookups == 1) throw StateError('offline');

      return _facts();
    });

    await visit(tester, {'code': _code});

    expect(text('magic_starter.device_approve.failed'), findsOneWidget);
    await tester.tap(button('magic_starter.device_approve.lookup_button'));
    await tester.pumpAndSettle();

    expect(
      button('magic_starter.device_approve.approve_button'),
      findsOneWidget,
    );
    expect(find.text('BCDF-GHJK'), findsOneWidget);
  });

  Finder networkWarning() => text(
    'magic_starter.device_approve.network_warning',
    {'issue_country': 'Germany', 'approver_country': 'Turkey'},
  );

  // A code in the route is a link code whatever `entry` claims: a forwarded
  // link can drop the parameter or say `typed`.
  for (final Map<String, String> query in [
    {'code': _code},
    {'code': _code, 'entry': 'typed'},
    {'code': _code, 'entry': 'link'},
  ]) {
    group('a route code ($query) from another network', () {
      testWidgets('empties the field and shows both warnings', (tester) async {
        arrange(lookup: _facts(sameNetwork: false));

        await visit(tester, query);

        expect(find.byType(EditableText), findsOneWidget);
        expect(
          tester
              .widget<EditableText>(find.byType(EditableText))
              .controller
              .text,
          isEmpty,
        );
        expect(networkWarning(), findsOneWidget);
        expect(
          text('magic_starter.device_approve.link_warning'),
          findsOneWidget,
        );
        expect(find.text('BCDF-GHJK'), findsNothing);
      });

      testWidgets(
        'Approve stays inert until the code is typed, then sends typed',
        (tester) async {
          arrange(lookup: _facts(sameNetwork: false));
          await visit(tester, query);

          final Finder approve = button(
            'magic_starter.device_approve.approve_button',
          );
          await tester.tap(approve);
          await tester.pumpAndSettle();
          expect(posts(), isEmpty);

          await tester.enterText(find.byType(EditableText), 'bcdf-ghjk');
          await tester.pumpAndSettle();
          await tester.tap(approve);
          await tester.pumpAndSettle();

          expect(posts().single.url, '/auth/device/$_code/approve');
          expect(posts().single.data, {'entry': 'typed'});
          expect(text('magic_starter.device_approve.approved'), findsOneWidget);
        },
      );
    });

    testWidgets('a route code ($query) on the same network approves as link '
        'without retyping', (tester) async {
      arrange();
      await visit(tester, query);

      await tester.tap(button('magic_starter.device_approve.approve_button'));
      await tester.pumpAndSettle();

      expect(posts().single.url, '/auth/device/$_code/approve');
      expect(posts().single.data, {'entry': 'link'});
    });
  }

  group('a typed code', () {
    testWidgets('from another network shows the warning and keeps the code', (
      tester,
    ) async {
      arrange(lookup: _facts(sameNetwork: false));
      await visit(tester);

      await tester.enterText(find.byType(EditableText), 'bcdf-ghjk');
      await tester.pumpAndSettle();
      await tester.tap(button('magic_starter.device_approve.lookup_button'));
      await tester.pumpAndSettle();

      expect(networkWarning(), findsOneWidget);
      expect(text('magic_starter.device_approve.link_warning'), findsNothing);
      expect(find.text('BCDF-GHJK'), findsOneWidget);

      await tester.tap(button('magic_starter.device_approve.approve_button'));
      await tester.pumpAndSettle();

      expect(posts().single.data, {'entry': 'typed'});
    });

    testWidgets('other than the one on screen is looked up before Approve', (
      tester,
    ) async {
      arrange(lookup: _facts(sameNetwork: false));
      await visit(tester, {'code': _code});

      await tester.enterText(find.byType(EditableText), 'npqr-stvw');
      await tester.pumpAndSettle();

      expect(
        button('magic_starter.device_approve.approve_button'),
        findsNothing,
      );
      await tester.tap(button('magic_starter.device_approve.lookup_button'));
      await tester.pumpAndSettle();

      expect(server.recorded.last.$1.url, '/auth/device/NPQRSTVW');
      expect(posts(), isEmpty);
      expect(find.text('NPQR-STVW'), findsOneWidget);

      await tester.tap(button('magic_starter.device_approve.approve_button'));
      await tester.pumpAndSettle();

      expect(posts().single.url, '/auth/device/NPQRSTVW/approve');
      expect(posts().single.data, {'entry': 'typed'});
    });
  });

  group('Enter in the code field', () {
    Future<void> enter(WidgetTester tester, String code) async {
      await tester.enterText(find.byType(EditableText), code);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }

    testWidgets('looks the typed code up, as the button does', (tester) async {
      arrange();
      await visit(tester);

      await enter(tester, 'bcdf-ghjk');

      expect(server.recorded.single.$1.url, '/auth/device/$_code');
      expect(
        button('magic_starter.device_approve.approve_button'),
        findsOneWidget,
      );
    });

    testWidgets('does nothing on an empty field', (tester) async {
      arrange();
      await visit(tester);

      await enter(tester, ' ');

      expect(server.recorded, isEmpty);
      expect(text('magic_starter.device_approve.invalid'), findsNothing);
    });

    testWidgets('never approves the code whose facts are on screen', (
      tester,
    ) async {
      arrange(lookup: _facts(sameNetwork: false));
      await visit(tester, {'code': _code});
      final int lookups = server.recorded.length;

      await enter(tester, '');
      await enter(tester, 'bcdf');
      await enter(tester, 'bcdf-ghjk');

      expect(server.recorded, hasLength(lookups));
      expect(posts(), isEmpty);
      expect(
        button('magic_starter.device_approve.approve_button'),
        findsOneWidget,
      );
    });

    testWidgets('looks up another code typed over the facts', (tester) async {
      arrange(lookup: _facts(sameNetwork: false));
      await visit(tester, {'code': _code});

      await enter(tester, 'npqr-stvw');

      expect(server.recorded.last.$1.url, '/auth/device/NPQRSTVW');
      expect(posts(), isEmpty);
      expect(find.text('NPQR-STVW'), findsOneWidget);
    });
  });

  group('approving and denying', () {
    testWidgets('a same-network link approves as entry link', (tester) async {
      arrange();
      await visit(tester, {'code': _code, 'entry': 'link'});

      await tester.tap(button('magic_starter.device_approve.approve_button'));
      await tester.pumpAndSettle();

      expect(posts().single.data, {'entry': 'link'});
      expect(text('magic_starter.device_approve.approved'), findsOneWidget);
      expect(
        button('magic_starter.device_approve.close_button'),
        findsOneWidget,
      );
      expect(
        button('magic_starter.device_approve.approve_button'),
        findsNothing,
      );
    });

    testWidgets(
      'a 423 opens the password prompt and resends with the password',
      (tester) async {
        arrange(
          writes: [
            Http.response({'error': 'step_up_required'}, 423),
            Http.response(null, 204),
          ],
        );
        await visit(tester, {'code': _code});

        await tester.tap(button('magic_starter.device_approve.approve_button'));
        await tester.pumpAndSettle();

        expect(find.byType(MagicStarterPasswordConfirmDialog), findsOneWidget);
        expect(posts().single.data, {'entry': 'link'});

        await tester.enterText(
          find.descendant(
            of: find.byType(MagicStarterPasswordConfirmDialog),
            matching: find.byType(EditableText),
          ),
          'secret-pass',
        );
        await tester.tap(find.text(trans('common.confirm')));
        await tester.pumpAndSettle();

        expect(find.byType(MagicStarterPasswordConfirmDialog), findsNothing);
        expect(posts().last.url, '/auth/device/$_code/approve');
        expect(posts().last.data, {'entry': 'link', 'password': 'secret-pass'});
        expect(text('magic_starter.device_approve.approved'), findsOneWidget);
      },
    );

    testWidgets('a wrong password is shown in the prompt, which stays open', (
      tester,
    ) async {
      arrange(
        writes: [
          Http.response({'error': 'step_up_required'}, 423),
          Http.response({
            'message': 'The password is incorrect.',
            'errors': {
              'password': ['The password is incorrect.'],
            },
          }, 422),
        ],
      );
      await visit(tester, {'code': _code});

      await tester.tap(button('magic_starter.device_approve.approve_button'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(MagicStarterPasswordConfirmDialog),
          matching: find.byType(EditableText),
        ),
        'nope',
      );
      await tester.tap(find.text(trans('common.confirm')));
      await tester.pumpAndSettle();

      expect(find.byType(MagicStarterPasswordConfirmDialog), findsOneWidget);
      expect(find.text('The password is incorrect.'), findsOneWidget);
      expect(text('magic_starter.device_approve.approved'), findsNothing);
    });

    testWidgets('Deny posts deny and shows it was denied', (tester) async {
      arrange();
      await visit(tester, {'code': _code});

      await tester.tap(button('magic_starter.device_approve.deny_button'));
      await tester.pumpAndSettle();

      expect(posts().single.url, '/auth/device/$_code/deny');
      expect(text('magic_starter.device_approve.denied'), findsOneWidget);
      expect(
        button('magic_starter.device_approve.close_button'),
        findsOneWidget,
      );
    });

    testWidgets('Approve and Deny share one intent, size and className', (
      tester,
    ) async {
      arrange();
      await visit(tester, {'code': _code});

      final MSButton approve = tester.widget<MSButton>(
        button('magic_starter.device_approve.approve_button'),
      );
      final MSButton deny = tester.widget<MSButton>(
        button('magic_starter.device_approve.deny_button'),
      );

      expect(approve.intent, deny.intent);
      expect(approve.size, deny.size);
      expect(approve.className, deny.className);
      expect(approve.className, 'w-full');
      expect(approve.size, ButtonSize.lg);
    });

    // The painted colour of the text the screen draws itself, not its
    // className: an alias the theme lacks is dropped by Wind without a trace.
    Color? painted(WidgetTester tester, String data) {
      return tester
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
    }

    Future<void> expectForeground(
      WidgetTester tester, {
      required Color? strong,
      required Color? muted,
    }) async {
      expect(painted(tester, 'BCDF-GHJK'), strong);
      expect(painted(tester, 'tvOS - ExampleTV'), strong);
      expect(
        painted(tester, trans('magic_starter.device_approve.confirm_prompt')),
        strong,
      );
      expect(
        painted(
          tester,
          trans('magic_starter.device_approve.issue_country', {
            'country': 'Germany',
          }),
        ),
        muted,
      );
      expect(
        painted(
          tester,
          trans('magic_starter.device_approve.reported_by_device'),
        ),
        muted,
      );
    }

    testWidgets('a theme without the foreground aliases paints the fallback '
        'pair', (tester) async {
      arrange();
      await visit(tester, {'code': _code});

      final WindThemeData stock = WindThemeData();
      await expectForeground(
        tester,
        strong: stock.getColor('gray', 900),
        muted: stock.getColor('gray', 500),
      );
    });

    testWidgets('a host that defines the foreground aliases re-skins the '
        'screen', (tester) async {
      arrange();
      await visit(
        tester,
        {'code': _code},
        WindThemeData(
          aliases: {
            'text-fg': 'text-blue-700',
            'text-fg-muted': 'text-blue-400',
          },
        ),
      );

      final WindThemeData stock = WindThemeData();
      await expectForeground(
        tester,
        strong: stock.getColor('blue', 700),
        muted: stock.getColor('blue', 400),
      );
    });

    testWidgets('Deny is off while the field holds a code not yet looked up', (
      tester,
    ) async {
      arrange(lookup: _facts(sameNetwork: false));
      await visit(tester, {'code': _code});

      MSButton deny() => tester.widget<MSButton>(
        button('magic_starter.device_approve.deny_button'),
      );
      expect(deny().onPressed, isNotNull);

      await tester.enterText(find.byType(EditableText), 'npqr-stvw');
      await tester.pumpAndSettle();
      expect(deny().onPressed, isNull);
      await tester.tap(button('magic_starter.device_approve.deny_button'));
      await tester.pumpAndSettle();
      expect(posts(), isEmpty);

      await tester.tap(button('magic_starter.device_approve.lookup_button'));
      await tester.pumpAndSettle();
      expect(deny().onPressed, isNotNull);
    });

    // An unstacked route keeps its page on a move that only changes the
    // query, so the screen rebuilds rather than remounting.
    testWidgets('visiting again without a code after an approval starts over '
        'at the field', (tester) async {
      arrange();
      await visit(tester, {'code': _code});
      await tester.tap(button('magic_starter.device_approve.approve_button'));
      await tester.pumpAndSettle();
      expect(text('magic_starter.device_approve.approved'), findsOneWidget);

      MagicRoute.to('/auth/device/approve');
      await tester.pumpAndSettle();

      expect(text('magic_starter.device_approve.approved'), findsNothing);
      expect(find.byType(EditableText), findsOneWidget);
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        isEmpty,
      );
      expect(
        MagicStarterDeviceApproveController.instance.status,
        MagicStarterDeviceApproveStatus.entering,
      );
      expect(posts(), hasLength(1));
    });

    testWidgets('visiting again with another code looks it up and approves '
        'nothing', (tester) async {
      arrange();
      await visit(tester, {'code': _code});
      await tester.tap(button('magic_starter.device_approve.approve_button'));
      await tester.pumpAndSettle();

      MagicRoute.to('/auth/device/approve', query: {'code': 'NPQRSTVW'});
      await tester.pumpAndSettle();

      expect(server.recorded.last.$1.url, '/auth/device/NPQRSTVW');
      expect(posts(), hasLength(1));
      expect(find.text('NPQR-STVW'), findsOneWidget);
      expect(text('magic_starter.device_approve.approved'), findsNothing);

      await tester.tap(button('magic_starter.device_approve.approve_button'));
      await tester.pumpAndSettle();

      expect(posts().last.url, '/auth/device/NPQRSTVW/approve');
      expect(posts().last.data, {'entry': 'link'});
    });

    testWidgets('a change of another query parameter keeps the visit', (
      tester,
    ) async {
      arrange();
      await visit(tester, {'code': _code, 'entry': 'link'});
      final int requests = server.recorded.length;

      MagicRoute.to('/auth/device/approve', query: {'code': _code});
      await tester.pumpAndSettle();

      expect(server.recorded, hasLength(requests));
      expect(
        button('magic_starter.device_approve.approve_button'),
        findsOneWidget,
      );
    });

    testWidgets('the page is drawn inside the wrapper of useCodeSurface', (
      tester,
    ) async {
      arrange();
      const Key guard = Key('guard');
      MagicStarter.useCodeSurface(
        (Widget child) => KeyedSubtree(key: guard, child: child),
      );
      await visit(tester);
      Finder inGuard(Finder matching) =>
          find.descendant(of: find.byKey(guard), matching: matching);
      expect(inGuard(find.byType(EditableText)), findsOneWidget);

      MagicRoute.to('/auth/device/approve', query: {'code': 'NPQRSTVW'});
      await tester.pumpAndSettle();
      expect(inGuard(find.text('NPQR-STVW')), findsOneWidget);
    });

    // The prompt was opened to approve one code: a move to another code must
    // not let the proof given in it approve the other device.
    testWidgets('a new code while the step-up prompt is open closes it and '
        'sends no proof', (tester) async {
      arrange(
        writes: [
          Http.response({'error': 'step_up_required'}, 423),
          Http.response(null, 204),
        ],
      );
      await visit(tester, {'code': _code});
      await tester.tap(button('magic_starter.device_approve.approve_button'));
      await tester.pumpAndSettle();
      expect(find.byType(MagicStarterPasswordConfirmDialog), findsOneWidget);

      MagicRoute.to('/auth/device/approve', query: {'code': 'NPQRSTVW'});
      await tester.pumpAndSettle();

      expect(find.byType(MagicStarterPasswordConfirmDialog), findsNothing);
      expect(posts(), hasLength(1));
      expect(posts().single.url, '/auth/device/$_code/approve');
      expect(text('magic_starter.device_approve.approved'), findsNothing);
      expect(find.text('NPQR-STVW'), findsOneWidget);
    });

    testWidgets('a theme change while the facts are up keeps them', (
      tester,
    ) async {
      arrange();
      await visit(tester, {'code': _code});

      final BuildContext context = tester.element(find.text('BCDF-GHJK'));
      WindTheme.of(context).toggleTheme();
      await tester.pumpAndSettle();

      expect(find.text('BCDF-GHJK'), findsOneWidget);
      expect(server.recorded, hasLength(1));
    });

    testWidgets('Approve keeps the secondary intent by default', (
      tester,
    ) async {
      arrange();
      await visit(tester, {'code': _code});

      expect(
        tester
            .widget<MSButton>(
              button('magic_starter.device_approve.approve_button'),
            )
            .intent,
        ButtonIntent.secondary,
      );
    });

    testWidgets('Close leaves for home', (tester) async {
      arrange();
      await visit(tester, {'code': _code});
      await tester.tap(button('magic_starter.device_approve.deny_button'));
      await tester.pumpAndSettle();

      await tester.tap(button('magic_starter.device_approve.close_button'));
      await tester.pumpAndSettle();

      expect(find.text('home-page'), findsOneWidget);
    });
  });

  group('with the layout hooks', () {
    Finder box(String className) => find.byWidgetPredicate(
      (Widget widget) => widget is WDiv && widget.className == className,
    );

    String? classNameOf(WidgetTester tester, String data) => tester
        .widget<WText>(
          find.byWidgetPredicate(
            (Widget widget) => widget is WText && widget.data == data,
          ),
        )
        .className;

    Finder glyph(IconData icon, String className) => find.byWidgetPredicate(
      (Widget widget) =>
          widget is WIcon &&
          widget.icon == icon &&
          widget.className == className,
    );

    testWidgets('says who is approving, with the avatar, when the theme asks', (
      tester,
    ) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          showApproverIdentity: true,
          approverIdentityClassName: 'device-identity',
          identityLabelClassName: 'device-identity-label',
          identityAvatarClassName: 'w-12 h-12 rounded-full bg-gray-200',
          signedInNameClassName: 'device-name',
        ),
      );
      arrange();
      await visit(tester, {'code': _code});

      expect(
        trans('magic_starter.device_approve.signed_in_as'),
        'Signed in as',
      );
      final Finder identity = box('device-identity');
      expect(identity, findsOneWidget);
      expect(
        classNameOf(tester, trans('magic_starter.device_approve.signed_in_as')),
        'device-identity-label',
      );
      expect(classNameOf(tester, 'Ada'), 'device-name');
      expect(
        find.descendant(of: identity, matching: find.text('ada@example.com')),
        findsOneWidget,
      );
      expect(
        tester.widget<MSAvatar>(find.byType(MSAvatar)).className,
        'w-12 h-12 rounded-full bg-gray-200',
      );
      expect(
        tester.getRect(identity).bottom,
        lessThanOrEqualTo(tester.getRect(find.text('tvOS - ExampleTV')).top),
      );
    });

    testWidgets('says who is approving above the code field too', (
      tester,
    ) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(showApproverIdentity: true),
      );
      arrange();
      await visit(tester);

      expect(find.text('Ada'), findsOneWidget);
      expect(find.byType(MSAvatar), findsOneWidget);
    });

    testWidgets('wraps a long approver email beside the avatar', (
      tester,
    ) async {
      const String email =
          'a.very.long.address.for.someone@an-equally-long-domain.example.com';
      Auth.fake(
        user: MagicStarter.createUser({
          'id': 'user-ada',
          'name': 'Ada',
          'email': email,
          'has_password': true,
        }),
      );
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(showApproverIdentity: true),
      );
      arrange();
      await visit(tester);
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.text(email)).right, lessThanOrEqualTo(390));
      expect(
        tester.getRect(find.text('Ada')).left,
        greaterThan(tester.getRect(find.byType(MSAvatar)).right),
      );
    });

    testWidgets('styles the confirm prompt', (tester) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(confirmPromptClassName: 'device-prompt'),
      );
      arrange();
      await visit(tester, {'code': _code});

      expect(
        classNameOf(
          tester,
          trans('magic_starter.device_approve.confirm_prompt'),
        ),
        'device-prompt',
      );
    });

    testWidgets('names nobody by default', (tester) async {
      arrange();
      await visit(tester, {'code': _code});

      expect(find.text('Ada'), findsNothing);
      expect(find.byType(MSAvatar), findsNothing);
    });

    testWidgets('draws the warnings in their own banner, the error in its '
        'own', (tester) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(warningBannerClassName: 'device-warning'),
      );
      arrange(lookup: _facts(sameNetwork: false));
      await visit(tester, {'code': _code});

      expect(box('device-warning'), findsNWidgets(2));
      expect(
        find.descendant(of: box('device-warning'), matching: networkWarning()),
        findsOneWidget,
      );
    });

    testWidgets('puts a glyph before the facts it names and a rule between '
        'the groups', (tester) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          factIcons: {
            MagicStarterDeviceFact.device: Icons.tv,
            MagicStarterDeviceFact.issued: Icons.schedule,
          },
          factIconBoxClassName: 'device-fact-box',
          factIconClassName: 'device-fact-icon',
          factDividerClassName: 'device-fact-rule',
        ),
      );
      arrange();
      await visit(tester, {'code': _code});

      final Finder tv = glyph(Icons.tv, 'device-fact-icon');
      final Finder issued = text('magic_starter.device_approve.issued', {
        'minutes': '3',
      });
      expect(
        find.descendant(of: box('device-fact-box'), matching: tv),
        findsOneWidget,
      );
      expect(
        tester.getRect(tv).right,
        lessThan(tester.getRect(find.text('tvOS - ExampleTV')).left),
      );
      final Finder clock = glyph(Icons.schedule, 'device-fact-icon');
      expect(clock, findsOneWidget);
      expect(
        tester.getRect(clock).right,
        lessThan(tester.getRect(issued).left),
      );
      expect(find.byIcon(Icons.public), findsNothing);
      final Rect rule = tester.getRect(box('device-fact-rule'));
      expect(
        rule.top,
        greaterThanOrEqualTo(
          tester
              .getRect(
                text('magic_starter.device_approve.reported_name', {
                  'name': 'Living room TV',
                }),
              )
              .bottom,
        ),
      );
      expect(
        rule.bottom,
        lessThanOrEqualTo(
          tester
              .getRect(
                text('magic_starter.device_approve.issue_country', {
                  'country': 'Germany',
                }),
              )
              .top,
        ),
      );
    });

    testWidgets('gives Deny its own intent', (tester) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(denyButtonIntent: ButtonIntent.ghost),
      );
      arrange();
      await visit(tester, {'code': _code});

      expect(
        tester
            .widget<MSButton>(
              button('magic_starter.device_approve.deny_button'),
            )
            .intent,
        ButtonIntent.ghost,
      );
    });

    Future<(Rect, Rect)> decisionRects(
      WidgetTester tester,
      MagicStarterDeviceTheme theme,
    ) async {
      MagicStarter.useDeviceTheme(theme);
      arrange();
      await visit(tester, {'code': _code});

      return (
        tester.getRect(button('magic_starter.device_approve.approve_button')),
        tester.getRect(button('magic_starter.device_approve.deny_button')),
      );
    }

    testWidgets('puts Approve and Deny in one row', (tester) async {
      final (Rect approve, Rect deny) = await decisionRects(
        tester,
        const MagicStarterDeviceTheme(
          decisionLayout: MagicStarterDeviceDecisionLayout.row,
        ),
      );

      expect(approve.center.dy, moreOrLessEquals(deny.center.dy));
      expect(approve.right, lessThan(deny.left));
      expect(tester.takeException(), isNull);
    });

    testWidgets('puts them in one row from its breakpoint up', (tester) async {
      final (Rect approve, Rect deny) = await decisionRects(
        tester,
        const MagicStarterDeviceTheme(
          decisionLayout: MagicStarterDeviceDecisionLayout.row,
          decisionRowBreakpoint: 'lg',
        ),
      );

      expect(approve.center.dy, moreOrLessEquals(deny.center.dy));
    });

    testWidgets('keeps them stacked below its breakpoint', (tester) async {
      final (Rect approve, Rect deny) = await decisionRects(
        tester,
        const MagicStarterDeviceTheme(
          decisionLayout: MagicStarterDeviceDecisionLayout.row,
          decisionRowBreakpoint: 'xl',
        ),
      );

      expect(deny.top, greaterThan(approve.bottom));
    });

    testWidgets('styles the code field on its own', (tester) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(codeFieldClassName: 'device-field'),
      );
      arrange(lookup: _facts(sameNetwork: false));
      await visit(tester, {'code': _code});

      expect(
        tester.widget<WFormInput>(find.byType(WFormInput)).className,
        'device-field',
      );
    });

    testWidgets('draws two columns from its breakpoint up, with the aside at '
        'the side', (tester) async {
      MagicStarter.useDeviceTheme(
        MagicStarterDeviceTheme(
          showApproverIdentity: true,
          approveColumnsBreakpoint: 'lg',
          approveSideClassName: 'w-[320px] flex flex-col gap-6',
          approveMainClassName: 'flex-1 flex flex-col items-stretch gap-6',
          approveAside: (BuildContext context) => const Text('device-aside'),
        ),
      );
      arrange(lookup: _facts(sameNetwork: false));
      await visit(tester, {'code': _code});

      final Finder side = box('w-[320px] flex flex-col gap-6');
      final Finder main = box('flex-1 flex flex-col items-stretch gap-6');
      for (final Finder part in [
        text('magic_starter.titles.device_approve'),
        text('magic_starter.device_approve.subtitle'),
        find.text('Ada'),
        networkWarning(),
        find.text('device-aside'),
      ]) {
        expect(find.descendant(of: side, matching: part), findsOneWidget);
      }
      for (final Finder part in [
        find.text('tvOS - ExampleTV'),
        find.byType(WFormInput),
        button('magic_starter.device_approve.approve_button'),
      ]) {
        expect(find.descendant(of: main, matching: part), findsOneWidget);
      }
      expect(tester.getRect(side).right, lessThan(tester.getRect(main).left));
      expect(tester.takeException(), isNull);
    });

    testWidgets('keeps one column below its breakpoint', (tester) async {
      MagicStarter.useDeviceTheme(
        MagicStarterDeviceTheme(
          approveColumnsBreakpoint: 'xl',
          approveSideClassName: 'device-side',
          approveAside: (BuildContext context) => const Text('device-aside'),
        ),
      );
      arrange();
      await visit(tester, {'code': _code});

      expect(box('device-side'), findsNothing);
      expect(find.text('device-aside'), findsNothing);
      expect(
        tester.getRect(text('magic_starter.titles.device_approve')).bottom,
        lessThan(tester.getRect(find.text('tvOS - ExampleTV')).top),
      );
    });

    testWidgets('reads an approval as two lines when the theme asks', (
      tester,
    ) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          showApprovedDetail: true,
          approveDoneTextClassName: 'device-done',
          approveDoneDetailClassName: 'device-done-detail',
        ),
      );
      arrange();
      await visit(tester, {'code': _code});
      await tester.tap(button('magic_starter.device_approve.approve_button'));
      await tester.pumpAndSettle();

      expect(trans('magic_starter.device_approve.approved_title'), 'Approved.');
      expect(
        trans('magic_starter.device_approve.approved_detail'),
        'Your TV will sign in shortly.',
      );
      expect(text('magic_starter.device_approve.approved'), findsNothing);
      expect(
        classNameOf(
          tester,
          trans('magic_starter.device_approve.approved_title'),
        ),
        'device-done',
      );
      expect(
        classNameOf(
          tester,
          trans('magic_starter.device_approve.approved_detail'),
        ),
        'device-done-detail',
      );
    });

    testWidgets('keeps a denial one sentence', (tester) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(showApprovedDetail: true),
      );
      arrange();
      await visit(tester, {'code': _code});
      await tester.tap(button('magic_starter.device_approve.deny_button'));
      await tester.pumpAndSettle();

      expect(text('magic_starter.device_approve.denied'), findsOneWidget);
      expect(
        text('magic_starter.device_approve.approved_detail'),
        findsNothing,
      );
    });
  });

  // A one-line sentence whose className says `text-center` has to paint at
  // the centre of its column, not at its start.
  group('one-line sentences', () {
    testWidgets('the confirm prompt and a denial paint at the centre at 440 '
        'wide', (tester) async {
      Translator.reset();
      Translator.instance.setLoader(
        const _ShippedCatalogueLoader({
          'magic_starter.device_approve.confirm_prompt': 'Approve it.',
          'magic_starter.device_approve.denied': 'Denied.',
        }),
      );
      await Translator.instance.setLocale(const Locale('en'));
      arrange();
      await visit(tester, {'code': _code});
      tester.view.physicalSize = const Size(440, 1800);
      await tester.pumpAndSettle();

      final double prompt = _offCentre(tester, 'Approve it.');
      await tester.tap(button('magic_starter.device_approve.deny_button'));
      await tester.pumpAndSettle();
      final double denied = _offCentre(tester, 'Denied.');

      printOnFailure('confirm_prompt off centre: $prompt, denied: $denied');
      expect(prompt.abs(), lessThan(1));
      expect(denied.abs(), lessThan(1));
    });
  });

  // Pinned from the screen as it stood before the theme grew its layout hooks:
  // a theme that sets none of them has to hand Wind the same classNames.
  group('the default look', () {
    testWidgets('a route code from another network draws the classNames it '
        'always drew', (tester) async {
      arrange(lookup: _facts(sameNetwork: false));
      await visit(tester, {'code': _code});

      expect(_drawnClassNames(tester), _readyLook);
    });

    testWidgets('a code to match draws the classNames it always drew', (
      tester,
    ) async {
      arrange();
      await visit(tester, {'code': _code});

      expect(_drawnClassNames(tester), _matchLook);
    });

    testWidgets('the code field draws the classNames it always drew', (
      tester,
    ) async {
      arrange();
      await visit(tester);

      expect(_drawnClassNames(tester), _enteringLook);
    });

    testWidgets('an approval draws the classNames it always drew', (
      tester,
    ) async {
      arrange();
      await visit(tester, {'code': _code});
      await tester.tap(button('magic_starter.device_approve.approve_button'));
      await tester.pumpAndSettle();

      expect(_drawnClassNames(tester), _approvedLook);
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

    testWidgets('hands its classNames to the code and the facts', (
      tester,
    ) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          approveCodeClassName: 'device-code',
          factsClassName: 'device-facts',
          factLabelClassName: 'device-label',
          factValueClassName: 'device-value',
          factDetailClassName: 'device-detail',
        ),
      );
      arrange();
      await visit(tester, {'code': _code});

      expect(classNameOf(tester, 'BCDF-GHJK'), 'device-code');
      expect(
        classNameOf(
          tester,
          trans('magic_starter.device_approve.reported_by_device'),
        ),
        'device-label',
      );
      expect(classNameOf(tester, 'tvOS - ExampleTV'), 'device-value');
      for (final String detail in [
        trans('magic_starter.device_approve.reported_name', {
          'name': 'Living room TV',
        }),
        trans('magic_starter.device_approve.issue_country', {
          'country': 'Germany',
        }),
        trans('magic_starter.device_approve.approver_country', {
          'country': 'Turkey',
        }),
        trans('magic_starter.device_approve.issued', {'minutes': '3'}),
      ]) {
        expect(classNameOf(tester, detail), 'device-detail', reason: detail);
      }
      expect(
        find.byWidgetPredicate(
          (Widget widget) =>
              widget is WDiv && widget.className == 'device-facts',
        ),
        findsOneWidget,
      );
    });

    testWidgets('gives Approve its own intent and leaves Deny secondary', (
      tester,
    ) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          approveButtonIntent: ButtonIntent.primary,
        ),
      );
      arrange();
      await visit(tester, {'code': _code});

      MSButton widgetOf(String key) => tester.widget<MSButton>(button(key));

      expect(
        widgetOf('magic_starter.device_approve.approve_button').intent,
        ButtonIntent.primary,
      );
      expect(
        widgetOf('magic_starter.device_approve.deny_button').intent,
        ButtonIntent.secondary,
      );
    });

    testWidgets('appends its action className to Approve and Deny', (
      tester,
    ) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(actionButtonClassName: 'device-action'),
      );
      arrange();
      await visit(tester, {'code': _code});

      for (final String key in [
        'magic_starter.device_approve.approve_button',
        'magic_starter.device_approve.deny_button',
      ]) {
        expect(
          tester.widget<MSButton>(button(key)).className,
          'w-full device-action',
          reason: key,
        );
      }
    });

    testWidgets('appends its action className to the lookup that replaces '
        'Approve', (tester) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(actionButtonClassName: 'device-action'),
      );
      arrange(lookup: _facts(sameNetwork: false));
      await visit(tester, {'code': _code});
      await tester.enterText(find.byType(EditableText), 'npqr-stvw');
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<MSButton>(
              button('magic_starter.device_approve.lookup_button'),
            )
            .className,
        'w-full device-action',
      );
    });

    testWidgets('appends its action className to the lookup of the entering '
        'state and to Close', (tester) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(actionButtonClassName: 'device-action'),
      );
      arrange();
      await visit(tester);

      final String primary = MagicStarter.formTheme.primaryButtonClassName;
      expect(
        tester
            .widget<MSButton>(
              button('magic_starter.device_approve.lookup_button'),
            )
            .className,
        '$primary device-action',
      );

      await tester.enterText(find.byType(EditableText), _code);
      await tester.pumpAndSettle();
      await tester.tap(button('magic_starter.device_approve.lookup_button'));
      await tester.pumpAndSettle();
      await tester.tap(button('magic_starter.device_approve.deny_button'));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<MSButton>(
              button('magic_starter.device_approve.close_button'),
            )
            .className,
        '$primary device-action',
      );
    });

    testWidgets('draws the notice icon beside each warning', (tester) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          noticeIcon: Icons.info_outline,
          noticeIconClassName: 'device-notice-icon',
        ),
      );
      arrange(lookup: _facts(sameNetwork: false));
      await visit(tester, {'code': _code});

      final Finder icons = find.byWidgetPredicate(
        (Widget widget) =>
            widget is WIcon &&
            widget.icon == Icons.info_outline &&
            widget.className == 'device-notice-icon',
      );
      expect(icons, findsNWidgets(2));
      expect(networkWarning(), findsOneWidget);
    });

    testWidgets('sizes the notice icon text-xl when the theme names no class', (
      tester,
    ) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(noticeIcon: Icons.info_outline),
      );
      arrange(lookup: _facts(sameNetwork: false));
      await visit(tester, {'code': _code});

      final Finder icons = find.byWidgetPredicate(
        (Widget widget) =>
            widget is WIcon &&
            widget.icon == Icons.info_outline &&
            widget.className == 'text-xl',
      );
      expect(icons, findsNWidgets(2));
    });

    testWidgets('marks an approval above its text, and not a denial', (
      tester,
    ) async {
      MagicStarter.useDeviceTheme(
        const MagicStarterDeviceTheme(
          doneMarkIcon: Icons.check,
          doneMarkClassName: 'device-mark',
          approveDoneTextClassName: 'device-done',
        ),
      );
      arrange();
      await visit(tester, {'code': _code});
      await tester.tap(button('magic_starter.device_approve.approve_button'));
      await tester.pumpAndSettle();

      final Finder approved = text('magic_starter.device_approve.approved');
      final Finder mark = find.byWidgetPredicate(
        (Widget widget) => widget is WDiv && widget.className == 'device-mark',
      );
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(
        find.descendant(of: mark, matching: find.byIcon(Icons.check)),
        findsOneWidget,
      );
      expect(
        tester.getRect(mark).bottom,
        lessThanOrEqualTo(tester.getRect(approved).top),
      );
      expect(
        classNameOf(tester, trans('magic_starter.device_approve.approved')),
        'device-done',
      );

      MagicRoute.to('/auth/device/approve', query: {'code': 'NPQRSTVW'});
      await tester.pumpAndSettle();
      await tester.tap(button('magic_starter.device_approve.deny_button'));
      await tester.pumpAndSettle();

      expect(text('magic_starter.device_approve.denied'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsNothing);
    });
  });
}
