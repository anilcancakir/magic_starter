import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart' hide EventDispatcher;
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

const String _upload = 'photo_upload';
const String _comments = 'comments';

final DateTime _start = DateTime.utc(2026, 12, 24, 12);

Map<String, dynamic> _switch(String key, [String? message]) =>
    <String, dynamic>{'key': key, 'message': message};

Map<String, dynamic> _notice(
  String id, {
  String severity = 'info',
  bool dismissible = true,
  DateTime? endsAt,
}) => <String, dynamic>{
  'id': id,
  'severity': severity,
  'title': 'Maintenance $id',
  'body': 'The app is slow for an hour.',
  'dismissible': dismissible,
  'ends_at': (endsAt ?? _start.add(const Duration(days: 1))).toIso8601String(),
};

/// A cache whose writes are refused, as a full disk does.
class _BrokenCache extends CacheManager {
  @override
  dynamic get(String key, {dynamic defaultValue}) => defaultValue;

  @override
  bool has(String key) => false;

  @override
  Future<void> put(String key, dynamic value, {Duration? ttl}) async =>
      throw StateError('disk full');
}

/// A cache whose writes stay open until the test ends them, as a slow disk
/// does. A value reaches [disk] when its write ends.
class _HeldCache extends CacheManager {
  final Map<String, dynamic> disk = <String, dynamic>{};
  final List<Completer<void>> writes = <Completer<void>>[];

  @override
  dynamic get(String key, {dynamic defaultValue}) => disk[key] ?? defaultValue;

  @override
  bool has(String key) => disk.containsKey(key);

  @override
  Future<void> put(String key, dynamic value, {Duration? ttl}) async {
    final Completer<void> gate = Completer<void>();
    writes.add(gate);
    await gate.future;
    disk[key] = value;
  }
}

void main() {
  // Before the tests are declared, as a flutter_test_config.dart would: what
  // the testing reset leaves undisposed fails this file.
  LeakTesting.enable();
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<MagicRequest> requests;
  late List<Map<String, dynamic>>? switches;
  late List<Map<String, dynamic>> notices;
  late bool servesNotices;
  late bool settingsFail;
  late bool noticesFail;
  late FakeLogManager log;

  MagicStarterRemoteConfig config() => MagicStarterRemoteConfig.instance;

  List<String> listed() => <String>[
    for (final MagicStarterAnnouncement notice in config().announcements)
      notice.id,
  ];

  int reads(String path) => requests.where((r) => r.url == path).length;

  MagicResponse answer(MagicRequest request) {
    if (request.url == '/settings') {
      if (settingsFail) {
        return Http.response(<String, dynamic>{'message': 'down'}, 500);
      }

      return Http.response(<String, dynamic>{
        'features': <String, dynamic>{'announcements': servesNotices},
        'switches': ?switches,
      });
    }
    if (noticesFail) {
      return Http.response(<String, dynamic>{'message': 'down'}, 500);
    }

    return Http.response(<String, dynamic>{'data': notices});
  }

  void serve() {
    Http.fake((MagicRequest request) {
      requests.add(request);

      return answer(request);
    });
  }

  /// Serves answers taken when a request arrives and delivered when the test
  /// completes them, in the order asked.
  List<Completer<void>> serveHeld() {
    final List<Completer<void>> held = <Completer<void>>[];
    Http.fake((MagicRequest request) async {
      requests.add(request);
      final MagicResponse response = answer(request);
      final Completer<void> gate = Completer<void>();
      held.add(gate);
      await gate.future;

      return response;
    });

    return held;
  }

  Future<void> settle() => pumpEventQueue();

  Future<void> boot() async {
    EventDispatcher.instance.clear();
    final provider = MagicStarterServiceProvider(MagicApp.instance);
    provider.register();
    await provider.boot();
  }

  /// A new run of the app on the same device.
  Future<void> restart({void Function()? register}) async {
    MagicStarterRemoteConfig.resetForTesting();
    register?.call();
    await boot();
    await settle();
  }

  void resume() {
    for (final AppLifecycleState state in <AppLifecycleState>[
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(state);
    }
  }

  void at(Duration sinceStart) =>
      Carbon.setTestNow(Carbon.fromDateTime(_start.add(sinceStart)));

  Future<void> signIn(int id) => Auth.login(<String, dynamic>{
    'token': 'token-$id',
  }, MagicStarterAuthUser.fromMap(<String, dynamic>{'id': id}));

  setUp(() {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    MagicRouter.instance;
    log = Log.fake();
    Auth.fake();
    Vault.fake();
    Cache.fake();
    at(Duration.zero);
    PackageInfo.setMockInitialValues(
      appName: 'Example',
      packageName: 'com.example.app',
      version: '1.4.0',
      buildNumber: '212',
      buildSignature: '',
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    Config.set('magic_starter.features.remote_config', true);

    requests = <MagicRequest>[];
    switches = <Map<String, dynamic>>[];
    notices = <Map<String, dynamic>>[];
    servesNotices = true;
    settingsFail = false;
    noticesFail = false;
    serve();
  });

  tearDown(() {
    MagicStarterRemoteConfig.resetForTesting();
    MagicStarterAppBuild.resetForTesting();
    debugDefaultTargetPlatformOverride = null;
    Carbon.setTestNow();
    Http.unfake();
    Cache.unfake();
    Vault.unfake();
    Auth.unfake();
    Log.unfake();
    EventDispatcher.instance.clear();
    MagicRouter.reset();
    MagicApp.reset();
    Magic.flush();
  });

  group('reading', () {
    test('the boot reads the switches and the announcements', () async {
      switches = <Map<String, dynamic>>[
        _switch(_upload, 'Back in an hour.'),
        _switch(_comments),
      ];
      notices = <Map<String, dynamic>>[_notice('9', severity: 'warning')];

      await boot();
      await settle();

      expect(config().off(_upload)?.key, _upload);
      expect(config().off(_upload)?.message, 'Back in an hour.');
      expect(config().off(_comments), isNotNull);
      expect(config().off(_comments)?.message, isNull);
      expect(config().isOff('exports'), isFalse);

      final MagicStarterAnnouncement notice = config().announcements.single;
      expect(notice.id, '9');
      expect(notice.severity, MagicStarterAnnouncementSeverity.warning);
      expect(notice.title, 'Maintenance 9');
      expect(notice.body, 'The app is slow for an hour.');
      expect(notice.dismissible, isTrue);
      expect(notice.endsAt, _start.add(const Duration(days: 1)));
    });

    test('the announcements are asked for the platform', () async {
      await boot();
      await settle();

      expect(requests.last.url, '/announcements');
      expect(requests.last.queryParameters, <String, dynamic>{
        'platform': 'ios',
      });
    });

    test('a severity this version does not know reads as info', () async {
      notices = <Map<String, dynamic>>[_notice('9', severity: 'critical')];

      await boot();
      await settle();

      expect(
        config().announcements.single.severity,
        MagicStarterAnnouncementSeverity.info,
      );
    });

    test('a backend that serves no announcements is not asked', () async {
      servesNotices = false;

      await boot();
      await settle();

      expect(reads('/settings'), 1);
      expect(reads('/announcements'), 0);
    });

    test('a backend with its switches off has every switch on', () async {
      switches = null;
      config().register(_upload, failsClosed: true);

      await boot();
      await settle();

      expect(config().isOff(_upload), isFalse);
    });

    test('the boot does not wait for a backend that never answers', () async {
      serveHeld();

      await boot().timeout(const Duration(seconds: 1));
      await signIn(1).timeout(const Duration(seconds: 1));
    });

    test(
      'a resume inside the interval does not read, one after it does',
      () async {
        await boot();
        await settle();

        at(const Duration(minutes: 4, seconds: 59));
        resume();
        await settle();
        expect(reads('/settings'), 1);

        at(const Duration(minutes: 5));
        switches = <Map<String, dynamic>>[_switch(_upload)];
        resume();
        await settle();
        expect(reads('/settings'), 2);
        expect(reads('/announcements'), 2);
        expect(config().isOff(_upload), isTrue);
      },
    );

    test('the interval is configurable', () async {
      Config.set('magic_starter.remote_config.interval_minutes', 30);
      await boot();
      await settle();

      at(const Duration(minutes: 29));
      resume();
      await settle();
      expect(reads('/settings'), 1);

      at(const Duration(minutes: 30));
      resume();
      await settle();
      expect(reads('/settings'), 2);
    });

    test('a device clock that was set back does not stop the reads', () async {
      await boot();
      await settle();

      at(const Duration(days: -2));
      resume();
      await settle();

      expect(reads('/settings'), 2);
    });

    test('two reads at once are one', () async {
      final List<Completer<void>> held = serveHeld();
      await boot();
      await settle();

      resume();
      resume();
      await settle();

      expect(requests, hasLength(1));
      held.single.complete();
      await settle();
      expect(reads('/settings'), 1);
      expect(reads('/announcements'), 1);
    });

    test('an answer a newer read overtook is ignored', () async {
      switches = <Map<String, dynamic>>[_switch(_upload, 'old')];
      final List<Completer<void>> held = serveHeld();
      await boot();
      await settle();

      switches = <Map<String, dynamic>>[];
      at(const Duration(minutes: 5));
      resume();
      await settle();
      held[1].complete();
      await settle();
      held[2].complete();
      await settle();
      held[0].complete();
      await settle();

      expect(config().isOff(_upload), isFalse);
      expect(reads('/announcements'), 1);
    });

    test('with the feature off nothing is read, stored or off', () async {
      Config.set('magic_starter.features.remote_config', false);
      config().register(_upload, failsClosed: true);

      await boot();
      resume();
      await signIn(1);
      await settle();

      expect(requests, isEmpty);
      expect(config().isOff(_upload), isFalse);
      expect(config().announcements, isEmpty);
    });
  });

  group('without a good answer', () {
    test('each key follows its registered default', () async {
      settingsFail = true;
      config()
        ..register(_upload, failsClosed: true)
        ..register(_comments, failsClosed: false);

      await boot();
      await settle();

      expect(config().isOff(_upload), isTrue);
      expect(config().off(_upload)?.message, isNull);
      expect(config().isOff(_comments), isFalse);
      expect(config().isOff('never_registered'), isFalse);
      expect(config().announcements, isEmpty);
    });

    test('an answer that cannot be read is a failed read', () async {
      Http.fake((MagicRequest request) {
        requests.add(request);

        return Http.response(<String, dynamic>{'switches': 'all'});
      });
      config().register(_upload, failsClosed: true);

      await boot();
      await settle();

      expect(config().isOff(_upload), isTrue);
      expect(() => log.assertNothingLogged('warning'), throwsAssertionError);
    });

    test('the first answer turns a fail-closed key on and tells', () async {
      config().register(_upload, failsClosed: true);
      int told = 0;
      config().addListener(() => told++);

      await boot();
      await settle();

      expect(config().isOff(_upload), isFalse);
      expect(told, 1);
    });
  });

  group('the last good answer', () {
    test('outlives a failed read', () async {
      switches = <Map<String, dynamic>>[_switch(_upload)];
      notices = <Map<String, dynamic>>[_notice('9')];
      await boot();
      await settle();

      settingsFail = true;
      at(const Duration(minutes: 5));
      resume();
      await settle();

      expect(reads('/settings'), 2);
      expect(config().isOff(_upload), isTrue);
      expect(listed(), <String>['9']);
    });

    test('of the announcements outlives a failed read of them alone', () async {
      notices = <Map<String, dynamic>>[_notice('9')];
      await boot();
      await settle();

      switches = <Map<String, dynamic>>[_switch(_upload)];
      noticesFail = true;
      at(const Duration(minutes: 5));
      resume();
      await settle();

      expect(config().isOff(_upload), isTrue);
      expect(listed(), <String>['9']);
    });

    test('is there on the next start before any request answers', () async {
      switches = <Map<String, dynamic>>[_switch(_upload, 'Back soon.')];
      notices = <Map<String, dynamic>>[_notice('9')];
      await boot();
      await settle();

      settingsFail = true;
      await restart();

      expect(config().off(_upload)?.message, 'Back soon.');
      expect(listed(), <String>['9']);
    });

    test('wins over a registered default on the next start', () async {
      await boot();
      await settle();

      settingsFail = true;
      await restart(
        register: () => config().register(_upload, failsClosed: true),
      );

      expect(config().isOff(_upload), isFalse);
    });

    test('that this version cannot read counts as none', () async {
      notices = <Map<String, dynamic>>[_notice('9')];
      await boot();
      await settle();
      await config().dismiss('9');

      await Cache.put(MagicStarterRemoteConfig.answerKey, '{"switches": 7}');
      settingsFail = true;
      await restart(
        register: () => config().register(_upload, failsClosed: true),
      );
      expect(config().isOff(_upload), isTrue);

      settingsFail = false;
      at(const Duration(minutes: 5));
      resume();
      await settle();
      expect(listed(), isEmpty, reason: 'the dismissal is kept apart');
    });

    test('is kept for the run when the device refuses the write', () async {
      Magic.app.setInstance('cache', _BrokenCache());
      switches = <Map<String, dynamic>>[_switch(_upload)];
      notices = <Map<String, dynamic>>[_notice('9')];

      await boot();
      await settle();
      await config().dismiss('9');

      expect(config().isOff(_upload), isTrue);
      expect(listed(), isEmpty);
    });

    test('is kept for the run by a host that binds no cache', () async {
      Cache.unfake();
      switches = <Map<String, dynamic>>[_switch(_upload)];

      await boot();
      await settle();

      expect(Magic.bound('cache'), isFalse);
      expect(config().isOff(_upload), isTrue);
    });
  });

  group('after a failed read', () {
    test('a resume tries again after a minute, and a read that worked holds '
        'the interval again', () async {
      settingsFail = true;
      await boot();
      await settle();

      at(const Duration(seconds: 59));
      resume();
      await settle();
      expect(reads('/settings'), 1);

      settingsFail = false;
      at(const Duration(minutes: 1));
      resume();
      await settle();
      expect(reads('/settings'), 2);

      at(const Duration(minutes: 5, seconds: 59));
      resume();
      await settle();
      expect(reads('/settings'), 2);

      at(const Duration(minutes: 6));
      resume();
      await settle();
      expect(reads('/settings'), 3);
    });

    test('of the announcements alone it tries again after a minute', () async {
      noticesFail = true;
      await boot();
      await settle();

      at(const Duration(minutes: 1));
      resume();
      await settle();

      expect(reads('/announcements'), 2);
    });

    test('the minute counts from the failure, not from the start', () async {
      settingsFail = true;
      final List<Completer<void>> held = serveHeld();
      await boot();
      await settle();

      at(const Duration(seconds: 40));
      held.single.complete();
      await settle();

      at(const Duration(seconds: 99));
      resume();
      await settle();
      expect(reads('/settings'), 1);

      at(const Duration(seconds: 100));
      resume();
      await settle();
      expect(reads('/settings'), 2);
    });

    test('a shorter interval wins', () async {
      Config.set('magic_starter.remote_config.interval_minutes', 0);
      settingsFail = true;
      await boot();
      await settle();

      resume();
      await settle();

      expect(reads('/settings'), 2);
    });
  });

  group('the writes to the device', () {
    late _HeldCache cache;

    setUp(() {
      cache = _HeldCache();
      Magic.app.setInstance('cache', cache);
    });

    /// Ends every write that is open or starts because one ended.
    Future<void> endWrites() async {
      await settle();
      while (cache.writes.any((gate) => !gate.isCompleted)) {
        cache.writes.firstWhere((gate) => !gate.isCompleted).complete();
        await settle();
      }
    }

    test('run one at a time, a failed one included', () async {
      notices = <Map<String, dynamic>>[_notice('9'), _notice('10')];
      await boot();
      await endWrites();
      final int before = cache.writes.length;

      final Future<void> first = config().dismiss('9');
      final Future<void> second = config().dismiss('10');
      await settle();
      expect(cache.writes, hasLength(before + 1));

      cache.writes.last.completeError(StateError('disk full'));
      await settle();
      expect(cache.writes, hasLength(before + 2));

      cache.writes.last.complete();
      await first;
      await second;
      expect(
        (cache.disk[MagicStarterRemoteConfig.dismissedKey] as Map).keys,
        <String>['9', '10'],
      );
    });

    test('do not hold the announcements back', () async {
      notices = <Map<String, dynamic>>[_notice('9')];
      await boot();
      await settle();

      expect(cache.writes, hasLength(1), reason: 'the switches, still open');
      expect(listed(), <String>['9']);
    });

    test('still waiting at a testing reset never start', () async {
      notices = <Map<String, dynamic>>[_notice('9'), _notice('10')];
      await boot();
      await endWrites();
      final Future<void> first = config().dismiss('9');
      final Future<void> second = config().dismiss('10');
      await settle();
      final int before = cache.writes.length;

      MagicStarterRemoteConfig.resetForTesting();
      cache.writes.last.complete();
      await first;
      await second;

      expect(cache.writes, hasLength(before));
    });

    test(
      'keep a sign-out waiting until the announcements are off the device',
      () async {
        notices = <Map<String, dynamic>>[_notice('members')];
        await signIn(1);
        await boot();
        await settle();
        cache.writes[0].complete();
        await settle();
        expect(cache.writes, hasLength(2), reason: 'the members answer');

        settingsFail = true;
        bool isSignedOut = false;
        final Future<void> signOut = Auth.logout().then(
          (_) => isSignedOut = true,
        );
        await settle();
        expect(cache.writes, hasLength(2), reason: 'it waits its turn');
        expect(isSignedOut, isFalse);

        cache.writes[1].complete();
        await settle();
        expect(cache.writes, hasLength(3));
        expect(isSignedOut, isFalse);

        cache.writes[2].complete();
        await signOut;

        final Map<String, dynamic> stored = jsonDecode(
          cache.disk[MagicStarterRemoteConfig.answerKey] as String,
        ) as Map<String, dynamic>;
        expect(stored['announcements'], isEmpty);
      },
    );
  });

  group('a refused route', () {
    MagicResponse refusal([String? message]) => MagicResponse(
      statusCode: 503,
      data: <String, dynamic>{
        'code': 'feature_switched_off',
        'switch': _upload,
        'message': message,
      },
    );

    test('marks its key off until the next read', () async {
      await boot();
      await settle();
      MagicStarterRemoteConfig.recordRefusal(refusal('Back soon.'));
      expect(config().off(_upload)?.message, 'Back soon.');

      at(const Duration(minutes: 5));
      resume();
      await settle();

      expect(config().isOff(_upload), isFalse);
    });

    test('stays marked through a failed read', () async {
      await boot();
      await settle();
      MagicStarterRemoteConfig.recordRefusal(refusal());

      settingsFail = true;
      at(const Duration(minutes: 5));
      resume();
      await settle();

      expect(config().isOff(_upload), isTrue);
    });

    test('that answered during a read outlives it', () async {
      final List<Completer<void>> held = serveHeld();
      await boot();
      await settle();

      // The switches of this read may have been judged before the refusal.
      MagicStarterRemoteConfig.recordRefusal(refusal());
      held.single.complete();
      await settle();

      expect(config().isOff(_upload), isTrue);
    });
  });

  group('a dismissed announcement', () {
    test('is not listed again, not after a restart either', () async {
      notices = <Map<String, dynamic>>[_notice('9'), _notice('10')];
      await boot();
      await settle();
      int told = 0;
      config().addListener(() => told++);

      await config().dismiss('9');
      expect(listed(), <String>['10']);
      expect(told, 1);

      await restart();
      expect(listed(), <String>['10']);
    });

    test('that ended meanwhile tells the listeners, which drop it', () async {
      notices = <Map<String, dynamic>>[
        _notice('9', endsAt: _start.add(const Duration(minutes: 1))),
      ];
      await boot();
      await settle();
      int told = 0;
      config().addListener(() => told++);

      at(const Duration(minutes: 2));
      await config().dismiss('9');

      expect(told, 1);
      expect(listed(), isEmpty);
    });

    test('cannot be one the server says to keep', () async {
      notices = <Map<String, dynamic>>[_notice('9', dismissible: false)];
      await boot();
      await settle();

      await config().dismiss('9');

      expect(listed(), <String>['9']);
    });

    test('is listed again when staff made it one to keep', () async {
      notices = <Map<String, dynamic>>[_notice('9')];
      await boot();
      await settle();
      await config().dismiss('9');

      notices = <Map<String, dynamic>>[_notice('9', dismissible: false)];
      await restart();

      expect(listed(), <String>['9']);
    });

    test('stays hidden after a sign-out, a restart and a sign-in', () async {
      notices = <Map<String, dynamic>>[_notice('members')];
      await signIn(1);
      await boot();
      await settle();
      await config().dismiss('members');

      // Signed out, the server does not list it.
      notices = <Map<String, dynamic>>[];
      await Auth.logout();
      await settle();
      await restart();

      notices = <Map<String, dynamic>>[_notice('members')];
      await signIn(1);
      await settle();

      expect(listed(), isEmpty);
    });

    test('is forgotten once its notice ended', () async {
      notices = <Map<String, dynamic>>[
        _notice('9', endsAt: _start.add(const Duration(hours: 1))),
        _notice('10'),
      ];
      await boot();
      await settle();
      await config().dismiss('9');
      await config().dismiss('10');

      notices = <Map<String, dynamic>>[];
      at(const Duration(hours: 1));
      await restart();

      expect(
        (Cache.get(MagicStarterRemoteConfig.dismissedKey) as Map).keys,
        <String>['10'],
      );
    });

    test('outlives a device clock that runs ahead for a while', () async {
      notices = <Map<String, dynamic>>[_notice('9')];
      await boot();
      await settle();
      await config().dismiss('9');

      at(const Duration(days: 2));
      resume();
      await settle();
      at(const Duration(minutes: 10));
      resume();
      await settle();

      expect(listed(), isEmpty);
    });

    test('is kept until the later end the server moved it to', () async {
      notices = <Map<String, dynamic>>[
        _notice('9', endsAt: _start.add(const Duration(hours: 1))),
      ];
      await boot();
      await settle();
      await config().dismiss('9');

      final Map<String, dynamic> moved = _notice(
        '9',
        endsAt: _start.add(const Duration(hours: 3)),
      );
      notices = <Map<String, dynamic>>[moved];
      at(const Duration(hours: 2));
      await restart();
      expect(listed(), isEmpty);

      notices = <Map<String, dynamic>>[];
      at(const Duration(hours: 2, minutes: 30));
      await restart();
      notices = <Map<String, dynamic>>[moved];
      await restart();

      expect(listed(), isEmpty);
    });

    test('that the device kept in another shape counts as not kept', () async {
      notices = <Map<String, dynamic>>[_notice('9'), _notice('10')];

      for (final Object kept in <Object>[
        <String>['9'],
        <String, dynamic>{'9': 'soon', '10': 7},
      ]) {
        await Cache.put(MagicStarterRemoteConfig.dismissedKey, kept);
        await restart();

        expect(listed(), <String>['9', '10']);
      }
    });

    test('is remembered through a failed read', () async {
      notices = <Map<String, dynamic>>[_notice('9')];
      await boot();
      await settle();
      await config().dismiss('9');

      noticesFail = true;
      await restart();
      noticesFail = false;
      await restart();

      expect(listed(), isEmpty);
    });
  });

  test('an announcement that ended is not listed', () async {
    notices = <Map<String, dynamic>>[
      _notice('9', endsAt: _start.add(const Duration(minutes: 1))),
    ];
    await boot();
    await settle();
    expect(listed(), <String>['9']);

    at(const Duration(minutes: 1));

    expect(listed(), isEmpty);
  });

  test(
    'a read after an announcement ended tells a screen still showing it',
    () async {
      notices = <Map<String, dynamic>>[
        _notice('9', endsAt: _start.add(const Duration(minutes: 1))),
      ];
      await boot();
      await settle();
      int told = 0;
      config().addListener(() => told++);

      notices = <Map<String, dynamic>>[];
      at(const Duration(minutes: 5));
      resume();
      await settle();

      expect(told, 1);
    },
  );

  group('a change of account', () {
    test('drops the announcements at once and reads again', () async {
      notices = <Map<String, dynamic>>[_notice('members')];
      await signIn(1);
      await boot();
      await settle();
      expect(listed(), <String>['members']);

      final List<Completer<void>> held = serveHeld();
      await Auth.logout();

      expect(listed(), isEmpty);
      await settle();
      expect(held, hasLength(1), reason: 'the interval does not hold it back');
    });

    test('leaves none of them on the device', () async {
      switches = <Map<String, dynamic>>[_switch(_upload)];
      notices = <Map<String, dynamic>>[_notice('members')];
      await signIn(1);
      await boot();
      await settle();

      settingsFail = true;
      await Auth.logout();
      await restart();

      expect(listed(), isEmpty);
      expect(
        config().isOff(_upload),
        isTrue,
        reason: 'the switches are not judged per person',
      );
    });

    test('before the reader started leaves none of them either', () async {
      notices = <Map<String, dynamic>>[_notice('members')];
      await boot();
      await settle();

      // magic restores the session, and may end it, before the starter boots.
      MagicStarterRemoteConfig.resetForTesting();
      EventDispatcher.instance.clear();
      settingsFail = true;
      final provider = MagicStarterServiceProvider(MagicApp.instance);
      provider.register();
      final int before = requests.length;
      await Auth.logout();
      await settle();
      expect(requests, hasLength(before));
      await provider.boot();
      await settle();

      expect(listed(), isEmpty);
    });

    test('ignores the answer the other account asked for', () async {
      notices = <Map<String, dynamic>>[_notice('members')];
      await signIn(1);
      final List<Completer<void>> held = serveHeld();
      await boot();
      await settle();
      held[0].complete();
      await settle();
      expect(requests.last.url, '/announcements');

      settingsFail = true;
      await Auth.logout();
      await settle();
      for (final Completer<void> gate in held.skip(1)) {
        gate.complete();
      }
      await settle();

      expect(listed(), isEmpty);
    });

    test('reads for the account that signed in', () async {
      await boot();
      await settle();

      notices = <Map<String, dynamic>>[_notice('members')];
      await signIn(1);
      await settle();

      expect(listed(), <String>['members']);
    });
  });

  test('a read that changes nothing tells nobody', () async {
    switches = <Map<String, dynamic>>[_switch(_upload)];
    notices = <Map<String, dynamic>>[_notice('9')];
    await boot();
    await settle();
    int told = 0;
    config().addListener(() => told++);

    at(const Duration(minutes: 5));
    resume();
    await settle();
    expect(told, 0);

    switches = <Map<String, dynamic>>[_switch(_upload, 'A new reason.')];
    at(const Duration(minutes: 10));
    resume();
    await settle();
    expect(told, 1);
  });

  group('the testing reset', () {
    test('ignores an answer that arrives later', () async {
      switches = <Map<String, dynamic>>[_switch(_upload)];
      final List<Completer<void>> held = serveHeld();
      await boot();
      await settle();

      MagicStarterRemoteConfig.resetForTesting();
      held.single.complete();
      await settle();

      expect(config().isOff(_upload), isFalse);
      expect(Cache.has(MagicStarterRemoteConfig.answerKey), isFalse);
      expect(requests, hasLength(1));
    });

    test('stops listening to resumes', () async {
      await boot();
      await settle();
      final int before = requests.length;

      MagicStarterRemoteConfig.resetForTesting();
      at(const Duration(minutes: 5));
      resume();
      await settle();

      expect(requests, hasLength(before));
    });

    testWidgets('leaves nothing behind after a mounted screen', (tester) async {
      switches = <Map<String, dynamic>>[_switch(_upload)];
      await boot();
      await tester.pumpWidget(
        ListenableBuilder(
          listenable: config(),
          builder: (_, _) =>
              SizedBox(key: ValueKey<bool>(config().isOff(_upload))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<bool>(true)), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      MagicStarterRemoteConfig.resetForTesting();
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('while a screen is mounted, unmounts cleanly', (tester) async {
      await boot();
      await tester.pumpWidget(
        ListenableBuilder(
          listenable: config(),
          builder: (_, _) => const SizedBox(),
        ),
      );

      MagicStarterRemoteConfig.resetForTesting();
      await tester.pumpWidget(const Placeholder());

      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });
  });

  test('a second boot listens to one resume', () async {
    await boot();
    await boot();
    await settle();
    final int before = reads('/settings');

    at(const Duration(minutes: 5));
    resume();
    await settle();

    expect(reads('/settings'), before + 1);
  });
}
