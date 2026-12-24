import 'dart:async';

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

Authenticatable _viewer(int id) =>
    MagicStarter.createUser({'id': id, 'name': 'Viewer $id'});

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

      await controller.open(code: _code);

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

  group('a code typed on a screen of the host', () {
    test(
      'is looked up, never approved, and says whether it is known',
      () async {
        arrange();

        expect(await controller.openTyped('bcdf-ghjk'), isTrue);

        expect(controller.status, MagicStarterDeviceApproveStatus.ready);
        expect(sent().single.url, _path(_code));
        expect(posts(), isEmpty);
      },
    );

    test('is on screen when the approve screen opens without a code', () async {
      arrange();
      await controller.openTyped(_code);

      await controller.open();

      expect(controller.status, MagicStarterDeviceApproveStatus.ready);
      expect(controller.canApprove, isTrue);
      expect(sent(), hasLength(1));
    });

    test('is approved as typed, from another network too', () async {
      arrange(lookup: _facts(sameNetwork: false));
      await controller.openTyped(_code);
      await controller.open();

      expect(controller.mustType, isFalse);
      await controller.approve();

      expect((posts().single.data as Map)['entry'], 'typed');
    });

    test('is kept for one opening alone', () async {
      arrange();
      await controller.openTyped(_code);
      await controller.open();

      await controller.open();

      expect(controller.status, MagicStarterDeviceApproveStatus.entering);
      expect(controller.codeController.text, isEmpty);
    });

    test('gives way to the code of a link, which stays a link code', () async {
      arrange(lookup: _facts(sameNetwork: false));
      await controller.openTyped(_code);

      await controller.open(code: _code);

      expect(controller.mustType, isTrue);
      expect(controller.canApprove, isFalse);
    });

    test('that is unknown answers false and is not kept', () async {
      arrange(lookup: _invalid());

      expect(await controller.openTyped(_code), isFalse);
      expect(controller.error, trans('magic_starter.device_approve.invalid'));

      await controller.open();

      expect(controller.error, isNull);
      expect(controller.codeController.text, isEmpty);
    });

    test('is not shown to another account that signs in after', () async {
      Auth.fake(user: _viewer(1));
      arrange(lookup: _facts(sameNetwork: false));
      expect(await controller.openTyped(_code), isTrue);

      Auth.fake(user: _viewer(2));
      await controller.open();

      expect(controller.status, MagicStarterDeviceApproveStatus.entering);
      expect(controller.facts, isNull);
      expect(controller.canApprove, isFalse);
    });

    test('is dropped when the account changes during the lookup', () async {
      Auth.fake(user: _viewer(1));
      arrange();
      final Future<bool> asked = controller.openTyped(_code);
      Auth.fake(user: _viewer(2));

      expect(await asked, isFalse);
      expect(controller.error, isNull);
      expect(controller.facts, isNull);

      await controller.open();

      expect(controller.status, MagicStarterDeviceApproveStatus.entering);
    });

    test('waits for its screen for a minute and no longer', () async {
      final Carbon typedAt = Carbon.now();
      Carbon.setTestNow(typedAt);
      addTearDown(() => Carbon.setTestNow());
      arrange();
      await controller.openTyped(_code);

      Carbon.setTestNow(typedAt.add(const Duration(minutes: 1)));
      await controller.open();

      expect(controller.status, MagicStarterDeviceApproveStatus.entering);
      expect(controller.codeController.text, isEmpty);
    });

    test('does not wait longer when the clock is set back', () async {
      final Carbon typedAt = Carbon.now();
      Carbon.setTestNow(typedAt);
      addTearDown(() => Carbon.setTestNow());
      arrange();
      await controller.openTyped(_code);

      Carbon.setTestNow(typedAt.subtract(const Duration(minutes: 30)));
      await controller.open();

      expect(controller.status, MagicStarterDeviceApproveStatus.entering);
    });

    test('typed twice at once is still on screen', () async {
      arrange();
      final Future<bool> first = controller.openTyped(_code);
      final Future<bool> second = controller.openTyped(_code);

      expect(await first, isFalse);
      expect(controller.error, isNull);
      expect(await second, isTrue);

      await controller.open();

      expect(controller.canApprove, isTrue);
    });

    test('that was forgotten meanwhile is not kept', () async {
      arrange();
      await controller.openTyped(_code);

      controller.forget();
      await controller.open();

      expect(controller.status, MagicStarterDeviceApproveStatus.entering);
    });
  });

  group('a code from the route on another network', () {
    test('empties the field and requires the code to be typed', () async {
      arrange(lookup: _facts(sameNetwork: false));

      await controller.open(code: _code);

      expect(controller.status, MagicStarterDeviceApproveStatus.ready);
      expect(controller.mustType, isTrue);
      expect(controller.codeController.text, isEmpty);
      expect(controller.facts!.sameNetwork, isFalse);
    });

    test('cannot approve until the looked-up code is typed', () async {
      arrange(lookup: _facts(sameNetwork: false));
      await controller.open(code: _code);

      expect(controller.canApprove, isFalse);

      controller.codeController.text = 'bcdf-ghj';
      expect(controller.canApprove, isFalse);

      controller.codeController.text = 'bcdf-ghjk';
      expect(controller.canApprove, isTrue);
    });

    test('approves the retyped code with entry typed', () async {
      arrange(lookup: _facts(sameNetwork: false));
      await controller.open(code: _code);
      controller.codeController.text = 'bcdf ghjk';

      final MagicStarterDeviceApproveOutcome outcome = await controller
          .approve();

      expect(outcome, MagicStarterDeviceApproveOutcome.approved);
      expect(posts().single.url, _path(_code, 'approve'));
      expect(posts().single.data, {'entry': 'typed'});
    });

    test('stays a link code when its lookup failed and is retried', () async {
      int lookups = 0;
      server = Http.fake((MagicRequest request) {
        if (request.method != 'GET') return _noContent();
        lookups++;

        return lookups == 1
            ? Http.response({'message': 'down'}, 500)
            : _facts(sameNetwork: false);
      });
      await controller.open(code: _code);
      expect(controller.codeController.text, 'BCDF-GHJK');

      await controller.lookup();

      expect(controller.mustType, isTrue);
      expect(controller.codeController.text, isEmpty);
    });

    test(
      'a different typed code is looked up before it can be approved',
      () async {
        int lookups = 0;
        server = Http.fake((MagicRequest request) {
          if (request.method != 'GET') return _noContent();
          lookups++;

          return _facts(sameNetwork: lookups > 1);
        });
        await controller.open(code: _code);
        controller.codeController.text = _otherCode;

        expect(controller.canApprove, isFalse);
        expect(controller.needsLookup, isTrue);
        expect(
          await controller.approve(),
          MagicStarterDeviceApproveOutcome.stopped,
        );
        expect(posts(), isEmpty);

        await controller.lookup();

        expect(sent().last.url, _path(_otherCode));
        expect(controller.needsLookup, isFalse);
        expect(controller.mustType, isFalse);
        expect(controller.canApprove, isTrue);

        await controller.approve();

        expect(posts().single.url, _path(_otherCode, 'approve'));
        expect(posts().single.data, {'entry': 'typed'});
      },
    );
  });

  group('approving', () {
    test('a route code on the same network goes up as entry link', () async {
      arrange();
      await controller.open(code: _code);

      final MagicStarterDeviceApproveOutcome outcome = await controller
          .approve();

      expect(outcome, MagicStarterDeviceApproveOutcome.approved);
      expect(controller.status, MagicStarterDeviceApproveStatus.approved);
      expect(posts().single.url, _path(_code, 'approve'));
      expect(posts().single.data, {'entry': 'link'});
    });

    test(
      'a route code the viewer retyped the same stays a link code',
      () async {
        arrange();
        await controller.open(code: _code);
        controller.codeController.text = 'bcdf ghjk';

        await controller.approve();

        expect(posts().single.url, _path(_code, 'approve'));
        expect(posts().single.data, {'entry': 'link'});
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
      expect(posts().single.data, {'entry': 'link'});

      final MagicStarterDeviceApproveOutcome second = await controller.approve(
        proof: {'password': 'secret-pass'},
      );

      expect(second, MagicStarterDeviceApproveOutcome.approved);
      expect(controller.status, MagicStarterDeviceApproveStatus.approved);
      expect(posts().last.url, _path(_code, 'approve'));
      expect(posts().last.data, {'entry': 'link', 'password': 'secret-pass'});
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
      await controller.open(code: _code);

      await controller.deny();

      expect(controller.status, MagicStarterDeviceApproveStatus.denied);
      expect(posts().single.url, _path(_code, 'deny'));
    });

    test('a decided code cannot be denied again', () async {
      arrange();
      await controller.open(code: _code);
      await controller.deny();

      expect(controller.canDeny, isFalse);
      await controller.deny();

      expect(controller.status, MagicStarterDeviceApproveStatus.denied);
      expect(posts(), hasLength(1));
    });

    test(
      'a route code from another network is denied with the code it held',
      () async {
        arrange(lookup: _facts(sameNetwork: false));
        await controller.open(code: _code);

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

  group('an answer that outlives its visit', () {
    test('a slow lookup never replaces a newer visit\'s facts', () async {
      final Completer<MagicResponse> slow = Completer<MagicResponse>();
      server = Http.fake((MagicRequest request) async {
        if (request.method != 'GET') return _noContent();
        if (request.url == _path(_code)) return slow.future;

        return _facts();
      });

      final Future<void> first = controller.open(code: _code);
      await controller.open(code: _otherCode);
      slow.complete(_facts(sameNetwork: false));
      await first;

      expect(controller.status, MagicStarterDeviceApproveStatus.ready);
      expect(controller.facts!.sameNetwork, isTrue);
      expect(controller.codeController.text, 'NPQR-STVW');

      await controller.deny();

      expect(posts().single.url, _path(_otherCode, 'deny'));
    });

    test('a lookup answered after forget leaves the screen empty', () async {
      final Completer<MagicResponse> slow = Completer<MagicResponse>();
      server = Http.fake((MagicRequest request) => slow.future);

      final Future<void> pending = controller.open(code: _code);
      controller.forget();
      slow.complete(_facts());
      await pending;

      expect(controller.status, MagicStarterDeviceApproveStatus.entering);
      expect(controller.facts, isNull);
    });

    test('an approval answered after forget changes nothing', () async {
      final Completer<MagicResponse> slow = Completer<MagicResponse>();
      server = Http.fake((MagicRequest request) async {
        if (request.method == 'GET') return _facts();

        return slow.future;
      });
      await controller.open(code: _code);

      final Future<MagicStarterDeviceApproveOutcome> pending = controller
          .approve();
      controller.forget();
      slow.complete(_noContent());

      expect(await pending, MagicStarterDeviceApproveOutcome.stopped);
      expect(controller.status, MagicStarterDeviceApproveStatus.entering);
      expect(controller.isBusy, isFalse);
    });

    test('a denial answered after forget changes nothing', () async {
      final Completer<MagicResponse> slow = Completer<MagicResponse>();
      server = Http.fake((MagicRequest request) async {
        if (request.method == 'GET') return _facts();

        return slow.future;
      });
      await controller.open(code: _code);

      final Future<void> pending = controller.deny();
      controller.forget();
      slow.complete(_noContent());
      await pending;

      expect(controller.status, MagicStarterDeviceApproveStatus.entering);
      expect(controller.isBusy, isFalse);
    });
  });

  group('a lookup while a decision is pending', () {
    for (final String action in ['approve', 'deny']) {
      test('is refused, and the $action keeps and then frees busy', () async {
        final Completer<MagicResponse> slow = Completer<MagicResponse>();
        server = Http.fake((MagicRequest request) async {
          if (request.method == 'GET') return _facts();

          return slow.future;
        });
        await controller.open(code: _code);

        final Future<void> pending = action == 'approve'
            ? controller.approve()
            : controller.deny();
        expect(controller.isBusy, isTrue);

        controller.codeController.text = _otherCode;
        await controller.lookup();

        expect(sent().where((r) => r.method == 'GET'), hasLength(1));
        expect(controller.isBusy, isTrue);

        slow.complete(_noContent());
        await pending;

        expect(controller.isBusy, isFalse);
        expect(
          controller.status,
          action == 'approve'
              ? MagicStarterDeviceApproveStatus.approved
              : MagicStarterDeviceApproveStatus.denied,
        );
      });
    }
  });

  group('denying a code whose facts are hidden', () {
    test('sends nothing while the field holds another code', () async {
      arrange(lookup: _facts(sameNetwork: false));
      await controller.open(code: _code);
      controller.codeController.text = _otherCode;

      expect(controller.factsMatchField, isFalse);
      await controller.deny();

      expect(posts(), isEmpty);
      expect(controller.status, MagicStarterDeviceApproveStatus.ready);
    });

    test('still denies with the field cleared for typing', () async {
      arrange(lookup: _facts(sameNetwork: false));
      await controller.open(code: _code);

      await controller.deny();

      expect(posts().single.url, _path(_code, 'deny'));
    });
  });

  group('a request that never answers', () {
    late FakeLogManager log;

    /// Throws like a dropped connection for [method]; answers the rest.
    void failTransport(String method) {
      log = Log.fake();
      server = Http.fake((MagicRequest request) {
        if (request.method == method) throw StateError('connection reset');

        return request.method == 'GET' ? _facts() : _noContent();
      });
    }

    void expectNoCodeLogged() {
      expect(log.entries, isNotEmpty);
      for (final FakeLogEntry entry in log.entries) {
        final String line = '${entry.message} ${entry.context}';
        expect(line, isNot(contains(_code)));
        expect(line, isNot(contains('BCDF-GHJK')));
      }
    }

    test('a lookup ends in the field with the failure, retryable', () async {
      failTransport('GET');

      await controller.open(code: _code);

      expect(controller.status, MagicStarterDeviceApproveStatus.entering);
      expect(controller.error, trans('magic_starter.device_approve.failed'));
      expect(controller.codeController.text, 'BCDF-GHJK');
      expectNoCodeLogged();
    });

    test(
      'an approval keeps the facts, says so and is no longer busy',
      () async {
        failTransport('POST');
        await controller.open(code: _code);

        final MagicStarterDeviceApproveOutcome outcome = await controller
            .approve();

        expect(outcome, MagicStarterDeviceApproveOutcome.stopped);
        expect(controller.status, MagicStarterDeviceApproveStatus.ready);
        expect(controller.isBusy, isFalse);
        expect(controller.canApprove, isTrue);
        expect(controller.error, trans('magic_starter.device_approve.failed'));
        expectNoCodeLogged();
      },
    );

    test('a denial keeps the facts, says so and is no longer busy', () async {
      failTransport('POST');
      await controller.open(code: _code);

      await controller.deny();

      expect(controller.status, MagicStarterDeviceApproveStatus.ready);
      expect(controller.isBusy, isFalse);
      expect(controller.error, trans('magic_starter.device_approve.failed'));
      expectNoCodeLogged();
    });
  });

  // The backend throttles the lookup and the decisions per account: a 429 is
  // the person going too fast, not a broken connection, and says so.
  group('a throttled request', () {
    MagicResponse throttled() =>
        Http.response({'message': 'Too Many Attempts.'}, 429);

    test('a lookup ends in the field, retryable, saying to wait', () async {
      arrange(lookup: throttled());

      await controller.open(code: _code);

      expect(controller.status, MagicStarterDeviceApproveStatus.entering);
      expect(controller.error, trans('magic_starter.device_approve.throttled'));
      expect(controller.codeController.text, 'BCDF-GHJK');
    });

    test('an approval keeps the facts and says to wait', () async {
      arrange(writes: [throttled()]);
      await controller.open(code: _code);

      final MagicStarterDeviceApproveOutcome outcome = await controller
          .approve();

      expect(outcome, MagicStarterDeviceApproveOutcome.stopped);
      expect(controller.status, MagicStarterDeviceApproveStatus.ready);
      expect(controller.canApprove, isTrue);
      expect(controller.error, trans('magic_starter.device_approve.throttled'));
    });

    test('a denial keeps the facts and says to wait', () async {
      arrange(writes: [throttled()]);
      await controller.open(code: _code);

      await controller.deny();

      expect(controller.status, MagicStarterDeviceApproveStatus.ready);
      expect(controller.canDeny, isTrue);
      expect(controller.error, trans('magic_starter.device_approve.throttled'));
    });
  });

  group('a code shape of the host', () {
    void shape(Map<String, Object?> shape) =>
        Config.set('magic_starter.device_code', shape);

    test('is read, looked up and shown in that shape', () async {
      shape({
        'alphabet': '23456789abcdefghjkmnpqrstuvwxyz',
        'length': 6,
        'group': 0,
      });
      arrange();

      await controller.open(code: 'K7M2XP');

      expect(controller.codeController.text, 'k7m2xp');
      expect(sent().single.url, endsWith(_path('k7m2xp')));
      expect(controller.lookedUpCode, 'k7m2xp');
      expect(controller.canApprove, isTrue);
      expect(
        MagicStarterDeviceApproveController.normaliseCode(' k7M-2xp 01lo'),
        'k7m2xp',
      );
    });

    test('costs no request while the code is not that long', () async {
      shape({
        'alphabet': '23456789abcdefghjkmnpqrstuvwxyz',
        'length': 6,
        'group': 0,
      });
      arrange();
      controller.codeController.text = 'k7m2x';

      await controller.lookup();

      expect(sent(), isEmpty);
      expect(controller.error, trans('magic_starter.device_approve.invalid'));
    });

    test('puts the dashes where the group says', () async {
      shape({'group': 3});
      arrange();

      await controller.open(code: _code);

      expect(controller.lookedUpCode, 'BCD-FGH-JK');
    });

    test('left out, blank or out of range is the shipped one', () async {
      shape({'alphabet': ' ', 'length': 0, 'group': -1});
      arrange();

      await controller.open(code: 'bcdf-ghjk');

      expect(controller.lookedUpCode, 'BCDF-GHJK');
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
          .where(
            (route) =>
                route.fullPath == MagicStarterConfig.deviceApproveRoute(),
          )
          .firstOrNull;
    }

    test('sits behind the auth middleware, in the auth prefix', () {
      final RouteDefinition route = approveRoute()!;

      expect(MagicStarterConfig.deviceApproveRoute(), '/auth/device/approve');
      expect(route.routeTitle, 'magic_starter.titles.device_approve');
      expect(route.middlewares, contains('auth'));
      expect(route.middlewares, isNot(contains('guest')));
      expect(MagicStarter.view.has('auth.device_approve'), isTrue);
    });

    test('follows a configured auth prefix', () {
      Config.set('magic_starter.routes.auth_prefix', '/account');

      expect(
        MagicStarterConfig.deviceApproveRoute(),
        '/account/device/approve',
      );
      expect(approveRoute(), isNotNull);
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
