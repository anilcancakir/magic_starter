import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

const String _code = 'BCDFGHJK';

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

MagicResponse _facts({bool sameNetwork = true}) {
  return Http.response({
    'user_code': 'BCDF-GHJK',
    'device': {
      'agent': {
        'browser': '',
        'platform': 'tvOS',
        'app': 'Watchools',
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
    await tester.pumpAndSettle();
  }

  Finder text(String key, [Map<String, String>? replace]) =>
      find.text(trans(key, replace));

  Finder button(String key) =>
      find.ancestor(of: text(key), matching: find.byType(MSButton));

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
      expect(find.text('tvOS - Watchools'), findsOneWidget);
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
      expect(painted(tester, 'tvOS - Watchools'), strong);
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
      expect(classNameOf(tester, 'tvOS - Watchools'), 'device-value');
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
