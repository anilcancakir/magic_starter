import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:magic/magic.dart';

import '../configuration/magic_starter_config.dart';
import '../models/magic_starter_announcement.dart';
import '../models/magic_starter_switched_off.dart';
import 'app_build.dart';
import 'refusal_message.dart';

/// What staff turned off for this client and what they announce, read from
/// `GET settings` and `GET announcements` behind
/// `magic_starter.features.remote_config`.
///
/// ```dart
/// final MagicStarterRemoteConfig config = MagicStarterRemoteConfig.instance;
///
/// config.register('photo_upload', failsClosed: true);
///
/// ListenableBuilder(
///   listenable: config,
///   builder: (context, _) => config.isOff('photo_upload')
///       ? WText(config.off('photo_upload')?.message ?? 'Back soon.')
///       : const UploadButton(),
/// );
/// ```
///
/// The app reads at the start and on a resume, at most once per
/// [MagicStarterConfig.remoteConfigIntervalMinutes], and once more when the
/// account changes, since the server chooses the announcements per person. The
/// server refuses a switched-off route whatever this says: it is here to hide
/// an entry point, not to guard one.
///
/// ## Failure mode
///
/// A read that fails is logged and keeps the last good answer, which is also
/// kept in magic's `Cache` for the next start; a host that binds none keeps it
/// for the run. A resume may read again a minute after the failure, or after
/// the interval when that is shorter. Without any answer, a switch follows its
/// [register]ed default. With the feature off every switch is on, as it is on a
/// server without them.
class MagicStarterRemoteConfig extends ChangeNotifier {
  MagicStarterRemoteConfig._();

  static MagicStarterRemoteConfig? _instance;

  /// The one reader of the app. Only [resetForTesting] replaces it.
  static MagicStarterRemoteConfig get instance =>
      _instance ??= MagicStarterRemoteConfig._();

  /// The `Cache` key of the last good answer, a JSON string.
  @visibleForTesting
  static const String answerKey = 'magic_starter.remote_config.answer';

  /// The `Cache` key of the dismissed announcements: each id with the end of its
  /// notice.
  @visibleForTesting
  static const String dismissedKey = 'magic_starter.remote_config.dismissed';

  /// The least time between a read that failed and the next one on a resume.
  static const Duration _retryInterval = Duration(minutes: 1);

  /// A cache write without a lifetime takes the store's own, an hour in the
  /// shipped config.
  static const Duration _lifetime = Duration(days: 3650);

  final Map<String, bool> _failsClosed = <String, bool>{};

  /// The switches of the last good answer by key, `null` before there is one.
  Map<String, MagicStarterSwitchedOff>? _switchedOff;

  /// The switches a refused route named since the last good answer.
  final Map<String, MagicStarterSwitchedOff> _refused =
      <String, MagicStarterSwitchedOff>{};

  /// What the server listed last, dismissed and ended ones included.
  List<MagicStarterAnnouncement> _announcements =
      const <MagicStarterAnnouncement>[];

  /// The end of each dismissed announcement by id. An id is forgotten once that
  /// moment has passed, and not before: an answer may lack the notice only
  /// because it is for somebody else.
  final Map<String, DateTime> _dismissed = <String, DateTime>{};

  /// The last write asked for. Each one starts after it, since magic's file
  /// store rewrites its one file on every write without a queue.
  Future<void> _writes = Future<void>.value();

  AppLifecycleListener? _lifecycle;

  bool? _otpRegistration;

  /// Whether a one-time code may create an account, as `GET settings` last
  /// reported it (`features.otp_registration`); `null` while that is not known,
  /// which includes `remote_config` being off.
  bool? get otpRegistration =>
      MagicStarterConfig.hasRemoteConfigFeatures() ? _otpRegistration : null;

  /// Identifies the read whose answer still counts.
  Object? _currentRead;

  /// When the last read began, or failed when [_hasFailed].
  DateTime? _lastReadAt;

  bool _hasFailed = false;

  /// Says what [off] answers for [key] while no answer of the server is known:
  /// off with [failsClosed], on without it.
  ///
  /// Use the `failClosed` the backend defines the switch with. Call it from a
  /// service provider's `boot()`; a key that is never registered is on.
  void register(String key, {required bool failsClosed}) {
    _failsClosed[key] = failsClosed;
  }

  /// The switch [key] with the reason to show, or `null` while it is on.
  MagicStarterSwitchedOff? off(String key) {
    if (!MagicStarterConfig.hasRemoteConfigFeatures()) return null;

    final MagicStarterSwitchedOff? refused = _refused[key];
    if (refused != null) return refused;

    final Map<String, MagicStarterSwitchedOff>? answer = _switchedOff;
    if (answer != null) return answer[key];

    return (_failsClosed[key] ?? false)
        ? MagicStarterSwitchedOff(key: key)
        : null;
  }

  /// Whether [off] names [key].
  bool isOff(String key) => off(key) != null;

  /// The announcements to show now, newest first: without the dismissed ones
  /// and the ones that ended.
  ///
  /// Nothing notifies at the moment one ends, so a screen left open shows it
  /// until it is built again, until the next successful read or until a
  /// [dismiss] call.
  List<MagicStarterAnnouncement> get announcements {
    final DateTime now = Carbon.now().toDateTime;

    return List<MagicStarterAnnouncement>.unmodifiable(
      _announcements.where(
        (notice) =>
            !notice.hasEndedAt(now) &&
            !(notice.dismissible && _dismissed.containsKey(notice.id)),
      ),
    );
  }

  /// Hides the announcement [id] on this device until it ends. Stores nothing
  /// for one that is not listed or not dismissible, but still tells the
  /// listeners when a notice they show has ended meanwhile.
  ///
  /// It is hidden at once; the future ends when the device has stored it. A
  /// refused write is logged, and the notice then returns on the next start.
  Future<void> dismiss(String id) async {
    final MagicStarterAnnouncement? notice = announcements
        .where((notice) => notice.id == id && notice.dismissible)
        .firstOrNull;
    // A screen may still show a notice that ended: tell it, or its close button
    // does nothing.
    if (notice == null) return _change(() {});

    _change(() => _keepDismissed(id, notice.endsAt));
    await _storeDismissed();
  }

  /// Keeps the dismissal of [id] until [endsAt], or a later end already kept.
  void _keepDismissed(String id, DateTime endsAt) {
    final DateTime? kept = _dismissed[id];
    if (kept == null || endsAt.isAfter(kept)) _dismissed[id] = endsAt;
  }

  /// Takes the answer kept on the device, then reads now and on every resume
  /// the interval allows. Called by the service provider at boot; nothing here
  /// is awaited there, so the first page never waits for the backend.
  @internal
  void start() {
    _lifecycle?.dispose();
    _change(_restore);

    _lifecycle = AppLifecycleListener(onResume: _readIfDue);
    _readIfDue();
  }

  /// Drops the announcements, which the server chose for the account that is
  /// gone, from memory and from the device, and reads for the new one. The
  /// switches stay: the server judges them by platform and build alone.
  ///
  /// Called by the service provider on a sign-in and on a sign-out. Before
  /// [start], when magic ends a stored session at boot, it only drops. The
  /// future ends when the device no longer holds them, without waiting for the
  /// read.
  @internal
  Future<void> forgetAccount() {
    final bool isStarted = _lifecycle != null;
    if (!isStarted) _restore();

    _currentRead = null;
    _change(() => _announcements = const <MagicStarterAnnouncement>[]);
    final Future<void> stored = _storeAnswer();

    if (isStarted) unawaited(_read());

    return stored;
  }

  /// Marks the switch a refused [response] names as off until the next read,
  /// so an answer that is minutes old leaves no button that cannot work.
  ///
  /// Does nothing for any other response. Called for every failed request by
  /// the interceptor the service provider adds.
  @internal
  static void recordRefusal(MagicResponse response) {
    final Object? key = response['switch'];
    if (!isSwitchedOffRefusal(response) || key is! String) return;

    final Object? message = response['message'];
    _instance?._change(
      () => _instance?._refused[key] = MagicStarterSwitchedOff(
        key: key,
        message: message is String ? message : null,
      ),
    );
  }

  /// Releases what the reader holds for the life of the app, for a test: the
  /// resume listener, the answer, the registered defaults and the notifier.
  /// The next use creates a new one, listeners are not told, and neither a read
  /// still under way nor a write still waiting stores anything. What the device
  /// keeps stays.
  @visibleForTesting
  static void resetForTesting() {
    final MagicStarterRemoteConfig? config = _instance;
    if (config == null) return;

    config._lifecycle?.dispose();
    config._currentRead = null;
    config.dispose();
    _instance = null;
  }

  /// Reads unless the last read began inside the interval, or failed inside
  /// [_retryInterval] when that is the shorter of the two.
  ///
  /// Read off the clock and not a timer, which stands still while the device
  /// sleeps. A clock that was set back makes the read due.
  void _readIfDue() {
    final DateTime? last = _lastReadAt;
    if (last != null) {
      final Duration elapsed = Carbon.now().toDateTime.difference(last);
      final Duration interval = Duration(
        minutes: MagicStarterConfig.remoteConfigIntervalMinutes(),
      );
      final Duration wait = _hasFailed && _retryInterval < interval
          ? _retryInterval
          : interval;
      if (!elapsed.isNegative && elapsed < wait) return;
    }

    unawaited(_read());
  }

  /// Makes the next read due [_retryInterval] from now.
  void _markFailed() {
    _lastReadAt = Carbon.now().toDateTime;
    _hasFailed = true;
  }

  /// Reads both endpoints. A read that began later, a change of account and a
  /// reset each make this one's answers count for nothing.
  Future<void> _read() async {
    final Object read = _currentRead = Object();
    _lastReadAt = Carbon.now().toDateTime;
    _hasFailed = false;

    // The server may have judged the switches before a refusal that arrives
    // while this read is under way, so only the ones known now are settled.
    final Map<String, MagicStarterSwitchedOff> settled = Map.of(_refused);

    // 1. The server judges the switches by the build, so the read waits for it.
    if (MagicStarterConfig.hasClientContextHeadersFeatures()) {
      await MagicStarterAppBuild.prime();
      if (!identical(read, _currentRead)) return;
    }

    // 2. The switches, and whether the backend serves announcements at all.
    final _Settings? settings = await _fetch('/settings', _Settings.fromMap);
    if (!identical(read, _currentRead)) return;
    if (settings == null) {
      _markFailed();
      return;
    }

    _change(() {
      _refused.removeWhere((key, off) => identical(settled[key], off));
      _switchedOff = settings.switchedOff;
      _otpRegistration = settings.otpRegistration;
      if (!settings.servesAnnouncements) {
        _announcements = const <MagicStarterAnnouncement>[];
      }
    });
    unawaited(_storeAnswer());
    if (!settings.servesAnnouncements) return;

    // 3. A notice limited to a platform is only answered to one that names it.
    final String? platform = MagicStarterAppBuild.clientPlatform;
    final List<MagicStarterAnnouncement>? notices = await _fetch(
      '/announcements',
      (payload) => _decodeAnnouncements(payload['data']),
      query: <String, dynamic>{'platform': ?platform},
    );
    if (!identical(read, _currentRead)) return;
    if (notices == null) {
      _markFailed();
      return;
    }

    // 4. A dismissal lasts as long as its notice: this answer may have moved an
    // end later, and only then are the ended ones forgotten. The server lists
    // live notices alone, so one it lists has not ended whatever this clock
    // says.
    final Map<String, DateTime> before = Map.of(_dismissed);
    _change(() {
      _announcements = notices;
      for (final MagicStarterAnnouncement notice in notices) {
        if (_dismissed.containsKey(notice.id)) {
          _keepDismissed(notice.id, notice.endsAt);
        }
      }
      final DateTime now = Carbon.now().toDateTime;
      _dismissed.removeWhere(
        (id, endsAt) =>
            !endsAt.isAfter(now) && !notices.any((notice) => notice.id == id),
      );
    });
    final bool hasChanged = !mapEquals(before, _dismissed);

    await _storeAnswer();
    if (hasChanged) await _storeDismissed();
  }

  /// Answers what [decode] makes of the body of [url], or `null` when the
  /// request failed or the body has another shape. Never throws.
  static Future<T?> _fetch<T extends Object>(
    String url,
    T Function(Map<String, dynamic> payload) decode, {
    Map<String, dynamic>? query,
  }) async {
    try {
      final MagicResponse response = await Http.get(url, query: query);
      final Object? payload = response.data;

      if (!response.successful || payload is! Map<String, dynamic>) {
        Log.warning(
          '[MagicStarterRemoteConfig] $url status ${response.statusCode}',
        );

        return null;
      }

      return decode(payload);
    } catch (error, stackTrace) {
      Log.warning('[MagicStarterRemoteConfig] $url $error\n$stackTrace');

      return null;
    }
  }

  static Map<String, MagicStarterSwitchedOff> _decodeSwitches(Object? list) {
    final Iterable<MagicStarterSwitchedOff> switches = (list! as List<dynamic>)
        .map(
          (entry) =>
              MagicStarterSwitchedOff.fromMap(entry as Map<String, dynamic>),
        );

    return <String, MagicStarterSwitchedOff>{
      for (final MagicStarterSwitchedOff off in switches) off.key: off,
    };
  }

  static List<MagicStarterAnnouncement> _decodeAnnouncements(Object? list) {
    return <MagicStarterAnnouncement>[
      for (final dynamic entry in list! as List<dynamic>)
        MagicStarterAnnouncement.fromMap(entry as Map<String, dynamic>),
    ];
  }

  /// What [_shown] answered at the last change.
  String? _lastShown;

  /// Runs [apply] and tells the listeners when it changed what a screen shows.
  ///
  /// Compared with the last change and not with the moment before [apply], so
  /// the first one after an announcement ended takes it off an open screen.
  void _change(void Function() apply) {
    final String before = _lastShown ?? _shown();
    apply();
    final String after = _lastShown = _shown();
    if (after != before) notifyListeners();
  }

  /// Every switch that is off and every listed announcement, to compare.
  String _shown() {
    final Set<String> keys = <String>{
      ..._failsClosed.keys,
      ..._refused.keys,
      ...?_switchedOff?.keys,
    };

    return jsonEncode(<Object?>[
      for (final String key in keys.toList()..sort()) off(key)?.toMap(),
      for (final MagicStarterAnnouncement notice in announcements)
        notice.toMap(),
    ]);
  }

  /// Reads what the device kept. What cannot be read, or was written in
  /// another shape by another version, counts as nothing kept.
  void _restore() {
    if (!Magic.bound('cache')) return;

    try {
      final Object? dismissed = Cache.get(dismissedKey);
      if (dismissed is Map<dynamic, dynamic>) {
        for (final MapEntry<dynamic, dynamic> entry in dismissed.entries) {
          final Object? id = entry.key;
          final Object? end = entry.value;
          final DateTime? endsAt = end is String
              ? DateTime.tryParse(end)
              : null;
          if (id is String && endsAt != null) _keepDismissed(id, endsAt);
        }
      }

      final Object? stored = Cache.get(answerKey);
      if (stored is String) {
        final Map<String, dynamic> answer =
            jsonDecode(stored) as Map<String, dynamic>;
        final Map<String, MagicStarterSwitchedOff> switches = _decodeSwitches(
          answer['switches'],
        );
        final List<MagicStarterAnnouncement> notices = _decodeAnnouncements(
          answer['announcements'],
        );
        _switchedOff = switches;
        _announcements = notices;
      }
    } catch (error, stackTrace) {
      Log.warning(
        '[MagicStarterRemoteConfig] kept answer: $error\n$stackTrace',
      );
    }
  }

  Future<void> _storeAnswer() async {
    final Map<String, MagicStarterSwitchedOff>? switches = _switchedOff;
    if (switches == null) return;

    await _store(
      answerKey,
      jsonEncode(<String, dynamic>{
        'switches': <Object>[for (final off in switches.values) off.toMap()],
        'announcements': <Object>[
          for (final notice in _announcements) notice.toMap(),
        ],
      }),
    );
  }

  Future<void> _storeDismissed() => _store(dismissedKey, <String, String>{
    for (final MapEntry<String, DateTime> entry in _dismissed.entries)
      entry.key: entry.value.toIso8601String(),
  });

  /// Writes [value] once every write asked for before it has ended. One still
  /// waiting at [resetForTesting] is dropped, or it would reach the next test.
  Future<void> _store(String key, Object value) => _writes = _writes.then((_) {
    if (!identical(this, _instance)) return null;

    return _write(key, value);
  });

  /// Logged rather than rethrown: the answer still holds for this run, and the
  /// writes that follow still run.
  static Future<void> _write(String key, Object value) async {
    if (!Magic.bound('cache')) return;

    try {
      await Cache.put(key, value, ttl: _lifetime);
    } catch (error, stackTrace) {
      Log.warning('[MagicStarterRemoteConfig] $key: $error\n$stackTrace');
    }
  }
}

/// The part of `GET settings` the reader takes.
class _Settings {
  const _Settings({
    required this.switchedOff,
    required this.servesAnnouncements,
    required this.otpRegistration,
  });

  /// A backend without the switches sends no list, and every switch of it is
  /// on. A list of another shape throws.
  factory _Settings.fromMap(Map<String, dynamic> map) {
    final Object? features = map['features'];

    final Object? otp = features is Map<String, dynamic>
        ? features['otp_registration']
        : null;

    return _Settings(
      otpRegistration: otp is bool ? otp : null,
      switchedOff: MagicStarterRemoteConfig._decodeSwitches(
        map['switches'] ?? const <dynamic>[],
      ),
      servesAnnouncements:
          features is Map<String, dynamic> && features['announcements'] == true,
    );
  }

  final Map<String, MagicStarterSwitchedOff> switchedOff;

  final bool servesAnnouncements;

  final bool? otpRegistration;
}
