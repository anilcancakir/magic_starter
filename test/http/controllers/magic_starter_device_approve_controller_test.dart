import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

/// The normalised code the TV shows as `BCDF-GHJK`.
const String _code = 'BCDFGHJK';

/// Another valid code, for the viewer who types a different one.
const String _otherCode = 'NPQRSTVW';

String _path(String code, [String action = '']) =>
    '/auth/device/$code${action.isEmpty ? '' : '/$action'}';

/// `GET /auth/device/{code}`'s answer, in the backend's shape.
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
    'issue_country': 'DE',
    'approver_country': 'TR',
    'same_network': sameNetwork,
  });
}

MagicResponse _noContent() => Http.response(null, 204);

MagicResponse _invalid() => Http.response({'error': 'invalid_code'}, 404);

MagicResponse _stepUp() => Http.response({'error': 'step_up_required'}, 423);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeNetworkDriver server;
  late MagicStarterDeviceApproveController controller;

  /// Answers the lookup with [lookup]; the approve and deny calls answer in
  /// order from [writes], the last one repeating.
  void arrange({MagicResponse? lookup, List<MagicResponse> writes = const []}) {
    int next = 0;
    server = Http.fake((MagicRequest request) {
      if (request.method == 'GET') return lookup ?? _facts();

      return writes.isEmpty
          ? _noContent()
          : writes[next < writes.length ? next++ : writes.length - 1];
    });
  }

  List<MagicRequest> sent() => [for (final entry in server.recorded) entry.$1];

  List<MagicRequest> posts() =>
      sent().where((MagicRequest request) => request.method == 'POST').toList();

  setUp(() {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    Config.set('magic_starter.features.device_code', true);
    setUpMagicStarterForTests();
    Log.fake();
    Auth.fake();
    controller = MagicStarterDeviceApproveController();
  });

  tearDown(() {
    controller.dispose();
    Http.unfake();
    Auth.unfake();
    Log.unfake();
    MagicRouter.reset();
    MagicApp.reset();
    Magic.flush();
  });

  group('opening the screen', () {
    test('with no code asks for one and sends nothing', () async {
      arrange();

      await controller.open();

      expect(controller.status, MagicStarterDeviceApproveStatus.entering);
      expect(server.recorded, isEmpty);
    });

    test('with a code only looks it up: no POST ever leaves', () async {
      arrange();

      await controller.open(code: _code, entry: 'link');

      expect(controller.status, MagicStarterDeviceApproveStatus.ready);
      expect(sent().map((request) => request.method), ['GET']);
      expect(sent().single.url, _path(_code));
      expect(posts(), isEmpty);
    });

    test('normalises dashes, spaces and lowercase before the lookup', () async {
      arrange();

      await controller.open(code: ' bcdf-ghjk ');

      expect(sent().single.url, _path(_code));
    });

    test('reads the facts the server answers with', () async {
      arrange();

      await controller.open(code: _code);

      final MagicStarterDeviceApproveFacts facts = controller.facts!;
      expect(facts.device, 'tvOS - Watchools');
      expect(facts.reportedName, 'Living room TV');
      expect(facts.issueCountry, 'DE');
      expect(facts.approverCountry, 'TR');
      expect(facts.sameNetwork, isTrue);
      expect(controller.issuedMinutesAgo, 3);
    });

    test('an unknown code is expired or wrong, and keeps the field', () async {
      arrange(lookup: _invalid());

      await controller.open(code: _code);

      expect(controller.status, MagicStarterDeviceApproveStatus.entering);
      expect(controller.facts, isNull);
      expect(controller.error, trans('magic_starter.device_approve.invalid'));
      expect(controller.codeController.text, 'BCDF-GHJK');
    });

    test('a code that is too short is refused without a request', () async {
      arrange();
      controller.codeController.text = 'BCDF';

      await controller.lookup();

      expect(controller.status, MagicStarterDeviceApproveStatus.entering);
      expect(controller.error, isNotNull);
      expect(server.recorded, isEmpty);
    });

    test('a server failure is not read as a wrong code', () async {
      arrange(lookup: Http.response({'message': 'down'}, 500));

      await controller.open(code: _code);

      expect(controller.status, MagicStarterDeviceApproveStatus.entering);
      expect(controller.error, trans('magic_starter.device_approve.failed'));
    });
  });

  group('a link from another network', () {
    test('empties the field and requires the code to be typed', () async {
      arrange(lookup: _facts(sameNetwork: false));

      await controller.open(code: _code, entry: 'link');

      expect(controller.status, MagicStarterDeviceApproveStatus.ready);
      expect(controller.mustType, isTrue);
      expect(controller.codeController.text, isEmpty);
      expect(controller.facts!.sameNetwork, isFalse);
    });

    test('is not cleared when the code was not in a link', () async {
      arrange(lookup: _facts(sameNetwork: false));

      await controller.open(code: _code);

      expect(controller.mustType, isFalse);
      expect(controller.codeController.text, 'BCDF-GHJK');
    });

    test('cannot approve until a whole code is typed', () async {
      arrange(lookup: _facts(sameNetwork: false));
      await controller.open(code: _code, entry: 'link');

      expect(controller.canApprove, isFalse);

      controller.codeController.text = 'bcdf-ghj';
      expect(controller.canApprove, isFalse);

      controller.codeController.text = 'bcdf-ghjk';
      expect(controller.canApprove, isTrue);
    });

    test('approves with the typed code and entry typed', () async {
      arrange(lookup: _facts(sameNetwork: false));
      await controller.open(code: _code, entry: 'link');
      controller.codeController.text = 'bcdf ghjk';

      final MagicStarterDeviceApproveOutcome outcome = await controller
          .approve();

      expect(outcome, MagicStarterDeviceApproveOutcome.approved);
      expect(posts().single.url, _path(_code, 'approve'));
      expect(posts().single.data, {'entry': 'typed'});
    });

    test(
      'a different typed code is approved as typed, not as the link',
      () async {
        arrange(lookup: _facts(sameNetwork: false), writes: [_invalid()]);
        await controller.open(code: _code, entry: 'link');
        controller.codeController.text = _otherCode;

        final MagicStarterDeviceApproveOutcome outcome = await controller
            .approve();

        expect(outcome, MagicStarterDeviceApproveOutcome.stopped);
        expect(posts().single.url, _path(_otherCode, 'approve'));
        expect(posts().single.data, {'entry': 'typed'});
      },
    );
  });

  group('approving', () {
    test('a link on the same network goes up as entry link', () async {
      arrange();
      await controller.open(code: _code, entry: 'link');

      final MagicStarterDeviceApproveOutcome outcome = await controller
          .approve();

      expect(outcome, MagicStarterDeviceApproveOutcome.approved);
      expect(controller.status, MagicStarterDeviceApproveStatus.approved);
      expect(posts().single.url, _path(_code, 'approve'));
      expect(posts().single.data, {'entry': 'link'});
    });

    test(
      'a link whose code the viewer retyped the same stays a link',
      () async {
        arrange();
        await controller.open(code: _code, entry: 'link');
        controller.codeController.text = 'bcdf ghjk';

        await controller.approve();

        expect(posts().single.url, _path(_code, 'approve'));
        expect(posts().single.data, {'entry': 'link'});
      },
    );

    test(
      'a link whose code the viewer changed goes up as entry typed',
      () async {
        arrange();
        await controller.open(code: _code, entry: 'link');
        controller.codeController.text = _otherCode;

        await controller.approve();

        expect(posts().single.url, _path(_otherCode, 'approve'));
        expect(posts().single.data, {'entry': 'typed'});
      },
    );

    test('a code from the entry step goes up as entry typed', () async {
      arrange();
      await controller.open();
      controller.codeController.text = 'bcdf-ghjk';
      await controller.lookup();

      await controller.approve();

      expect(posts().single.url, _path(_code, 'approve'));
      expect(posts().single.data, {'entry': 'typed'});
    });

    test('a 423 asks for proof and resends with it', () async {
      arrange(writes: [_stepUp(), _noContent()]);
      await controller.open(code: _code);

      final MagicStarterDeviceApproveOutcome first = await controller.approve();

      expect(first, MagicStarterDeviceApproveOutcome.needsProof);
      expect(controller.status, MagicStarterDeviceApproveStatus.ready);
      expect(posts().single.data, {'entry': 'typed'});

      final MagicStarterDeviceApproveOutcome second = await controller.approve(
        proof: {'password': 'secret-pass'},
      );

      expect(second, MagicStarterDeviceApproveOutcome.approved);
      expect(controller.status, MagicStarterDeviceApproveStatus.approved);
      expect(posts().last.url, _path(_code, 'approve'));
      expect(posts().last.data, {'entry': 'typed', 'password': 'secret-pass'});
    });

    test('a refused proof comes back as the server\'s sentence', () async {
      arrange(
        writes: [
          Http.response({
            'message': 'The password is incorrect.',
            'errors': {
              'password': ['The password is incorrect.'],
            },
          }, 422),
        ],
      );
      await controller.open(code: _code);

      final MagicStarterDeviceApproveOutcome outcome = await controller.approve(
        proof: {'password': 'nope'},
      );

      expect(outcome, MagicStarterDeviceApproveOutcome.needsProof);
      expect(controller.proofError, 'The password is incorrect.');
      expect(controller.status, MagicStarterDeviceApproveStatus.ready);
    });

    test('a code that lapsed meanwhile ends the approval', () async {
      arrange(writes: [_invalid()]);
      await controller.open(code: _code);

      final MagicStarterDeviceApproveOutcome outcome = await controller
          .approve();

      expect(outcome, MagicStarterDeviceApproveOutcome.stopped);
      expect(controller.status, MagicStarterDeviceApproveStatus.entering);
      expect(controller.facts, isNull);
      expect(controller.error, trans('magic_starter.device_approve.invalid'));
    });

    test('a failure keeps the screen and says so', () async {
      arrange(
        writes: [
          Http.response({'message': 'down'}, 500),
        ],
      );
      await controller.open(code: _code);

      final MagicStarterDeviceApproveOutcome outcome = await controller
          .approve();

      expect(outcome, MagicStarterDeviceApproveOutcome.stopped);
      expect(controller.status, MagicStarterDeviceApproveStatus.ready);
      expect(controller.error, trans('magic_starter.device_approve.failed'));
    });
  });

  group('denying', () {
    test('posts deny for the looked-up code and shows it was denied', () async {
      arrange();
      await controller.open(code: _code, entry: 'link');

      await controller.deny();

      expect(controller.status, MagicStarterDeviceApproveStatus.denied);
      expect(posts().single.url, _path(_code, 'deny'));
    });

    test(
      'a link from another network is denied with the code it held',
      () async {
        arrange(lookup: _facts(sameNetwork: false));
        await controller.open(code: _code, entry: 'link');

        await controller.deny();

        expect(controller.status, MagicStarterDeviceApproveStatus.denied);
        expect(posts().single.url, _path(_code, 'deny'));
      },
    );

    test('a code that lapsed meanwhile ends in the entry step', () async {
      arrange(writes: [_invalid()]);
      await controller.open(code: _code);

      await controller.deny();

      expect(controller.status, MagicStarterDeviceApproveStatus.entering);
      expect(controller.error, trans('magic_starter.device_approve.invalid'));
    });
  });

  group('the approve route', () {
    RouteDefinition? approveRoute() {
      MagicRouter.reset();
      registerMagicStarterAuthRoutes();

      final List<RouteDefinition> routes = [
        ...MagicRouter.instance.routes,
        for (final layout in MagicRouter.instance.mergedLayouts)
          ...layout.children,
      ];

      return routes
          .where((route) => route.fullPath == '/auth/device/approve')
          .firstOrNull;
    }

    test('sits behind the auth middleware, in the auth prefix', () {
      final RouteDefinition route = approveRoute()!;

      expect(route.routeTitle, 'magic_starter.titles.device_approve');
      expect(route.middlewares, contains('auth'));
      expect(route.middlewares, isNot(contains('guest')));
      expect(MagicStarter.view.has('auth.device_approve'), isTrue);
    });

    test('is not registered while the feature is off', () {
      MagicApp.reset();
      Magic.flush();
      Config.set('magic_starter.features.device_code', false);
      setUpMagicStarterForTests();

      expect(approveRoute(), isNull);
      expect(MagicStarter.view.has('auth.device_approve'), isFalse);
    });
  });
}
