import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import 'concerns/navigates_routes.dart';
import '../../configuration/magic_starter_config.dart';
import '../../facades/magic_starter.dart';
import '../../support/session_device_title.dart';

/// Where the approval stands, which is what the screen draws.
enum MagicStarterDeviceApproveStatus {
  /// No code is looked up: the field waits for one.
  entering,

  /// The code is being looked up.
  looking,

  /// The code's facts are on screen, waiting for Approve or Deny.
  ready,

  /// The TV was approved. Nothing more is asked.
  approved,

  /// The TV was denied. Nothing more is asked.
  denied,
}

/// What an approve call came to.
enum MagicStarterDeviceApproveOutcome {
  /// The server accepted it: [MagicStarterDeviceApproveStatus.approved].
  approved,

  /// The server wants proof of who is approving, or refused the proof sent
  /// ([MagicStarterDeviceApproveController.proofError] says how).
  needsProof,

  /// The call ended for a reason a new proof does not fix: a code that lapsed,
  /// a failed request, a code that has to be typed.
  stopped,
}

/// What the server knows about a pending code, for the person approving it.
///
/// [device] and [reportedName] are what the TV said about itself (its user
/// agent and the name it sent) and are shown marked as reported. The
/// countries, [sameNetwork] and [issuedAt] are the server's own reading.
@immutable
class MagicStarterDeviceApproveFacts {
  const MagicStarterDeviceApproveFacts({
    required this.device,
    required this.reportedName,
    required this.issueCountry,
    required this.approverCountry,
    required this.issuedAt,
    required this.sameNetwork,
  });

  /// The client the server read off the code request's user agent, as the
  /// sessions screen names a device (`tvOS - Watchools`); empty when unread.
  final String device;

  /// The name the requesting device gave itself, or `null`.
  final String? reportedName;

  /// Where the code was requested from, or `null` when the server cannot say.
  final String? issueCountry;

  /// Where this approval is coming from, or `null` when the server cannot say.
  final String? approverCountry;

  /// When the code was issued.
  final DateTime issuedAt;

  /// Whether the approval comes from the network the code was requested on.
  final bool sameNetwork;
}

/// The signed-in side of the device-code sign-in: shows who is asking for a
/// session on a TV and approves or denies it.
///
/// The screen (`MagicStarterConfig.deviceApproveRoute()`, `?code=`) opens with
/// [open]. A code is only ever looked up (`GET auth/device/{code}`), which
/// changes nothing: opening the page never approves. [approve] and [deny] are
/// what the person presses, and [approve] acts only on the code whose facts are
/// on screen; a different code in the field is looked up first ([needsLookup]).
///
/// Every code that arrives through [open] came from a URL, which a stranger
/// can forward and edit, so it is a link code whatever the URL's `entry`
/// says. When the lookup says the approval comes from another network the code
/// is dropped from the field and [mustType] asks for it to be typed from the
/// TV. `entry: typed` goes up only for a code the person typed, into the field
/// in this visit or on a screen of the host that handed it to [openTyped];
/// `entry: link` for a route code left in place on the network that requested
/// it.
///
/// A 423 answer (the account has two-factor confirmed) is [needsProof]: the
/// screen gathers the proof with `confirmIdentity` and calls [approve] again
/// with it.
///
/// An answer that lands after [forget] or a newer lookup is dropped. The code
/// never reaches a log line.
class MagicStarterDeviceApproveController extends MagicController
    with NavigatesRoutes {
  static MagicStarterDeviceApproveController get instance =>
      Magic.findOrPut(MagicStarterDeviceApproveController.new);

  /// The code as the server keeps it: each letter in the case of
  /// [MagicStarterConfig.deviceCodeAlphabet], with every character outside the
  /// alphabet (the dash, spaces) dropped.
  static String normaliseCode(String raw) {
    final Map<String, String> kept = {
      for (final String character
          in MagicStarterConfig.deviceCodeAlphabet().split(''))
        character.toLowerCase(): character,
    };

    return raw
        .toLowerCase()
        .split('')
        .map((String character) => kept[character] ?? '')
        .join();
  }

  /// `GET` path that reads what [code] (normalised) stands for.
  static String lookupPath(String code) => '/auth/device/$code';

  /// `POST` path that approves [code] (normalised).
  static String approvePath(String code) => '/auth/device/$code/approve';

  /// `POST` path that denies [code] (normalised).
  static String denyPath(String code) => '/auth/device/$code/deny';

  /// The code field. Held here so the controller can empty it.
  final TextEditingController codeController = TextEditingController();

  MagicStarterDeviceApproveStatus _status =
      MagicStarterDeviceApproveStatus.entering;
  MagicStarterDeviceApproveFacts? _facts;
  String? _error;
  String? _proofError;
  bool _mustType = false;
  bool _busy = false;

  /// The code the lookup answered for: the facts on screen are its, and it is
  /// what Approve and Deny act on.
  String? _lookedUp;

  /// The code the route carried. It stays a link code, through a failed lookup
  /// and its retry, until the field is emptied for typing.
  String? _routeCode;

  /// The route code that may still go up as `entry: link`.
  String? _linkCode;

  /// How long a code [openTyped] looked up waits for its screen: the way there
  /// takes a moment, and facts older than that are no longer the TV's.
  static const Duration _typedAheadFor = Duration(minutes: 1);

  /// Set while the facts are of a code [openTyped] looked up and no screen has
  /// opened on yet: whose it is and since when it waits.
  ({Object? account, DateTime since})? _typedAhead;

  /// Moves on every [forget] and lookup, so an answer to a request made before
  /// it is dropped.
  int _epoch = 0;

  /// Render the device-approve view via registry key.
  Widget deviceApprove() => MagicStarter.view.make('auth.device_approve');

  /// Where the approval stands.
  MagicStarterDeviceApproveStatus get status => _status;

  /// What the server said about the looked-up code, or `null`.
  MagicStarterDeviceApproveFacts? get facts => _facts;

  /// A sentence for the screen when the last step did not go through.
  String? get error => _error;

  /// The server's sentence for a refused proof, or `null` (a 423 has none).
  String? get proofError => _proofError;

  /// The code whose facts are on screen, as the TV prints it (`XXXX-XXXX` as
  /// shipped), or `null` before a lookup has answered.
  String? get lookedUpCode => _lookedUp == null ? null : _display(_lookedUp!);

  /// Whether the code must be typed from the TV before Approve: it came in the
  /// route and the approval is not on the network that requested it.
  bool get mustType => _mustType;

  /// Whether a request is in flight.
  bool get isBusy => _busy;

  /// Whether Approve can be pressed: the field holds the code whose facts are
  /// on screen.
  bool get canApprove =>
      _status == MagicStarterDeviceApproveStatus.ready &&
      !_busy &&
      _lookedUp != null &&
      normaliseCode(codeController.text) == _lookedUp;

  /// Whether Deny can be pressed: the code is still undecided, nothing is in
  /// flight and the facts on screen still belong to the field (an empty field,
  /// as after a must-type clear, counts).
  bool get canDeny =>
      _status == MagicStarterDeviceApproveStatus.ready &&
      !_busy &&
      factsMatchField;

  /// Whether the field holds a whole code other than the one whose facts are
  /// on screen: the primary action looks it up instead of approving.
  bool get needsLookup {
    final String typed = normaliseCode(codeController.text);

    return _status == MagicStarterDeviceApproveStatus.ready &&
        !_busy &&
        typed.length == MagicStarterConfig.deviceCodeLength() &&
        typed != _lookedUp;
  }

  /// Whether the facts on screen belong to what the field holds so far: an
  /// empty field, or the start of the looked-up code. A field that has moved
  /// to another code hides them.
  bool get factsMatchField =>
      _lookedUp != null &&
      _lookedUp!.startsWith(normaliseCode(codeController.text));

  /// Whole minutes since the code was issued.
  int get issuedMinutesAgo {
    final int minutes = DateTime.now().difference(_facts!.issuedAt).inMinutes;

    return minutes < 0 ? 0 : minutes;
  }

  /// Opens the screen on the route's [code] query value, a link code.
  ///
  /// Anything an earlier visit left is dropped first. With no code the field
  /// waits for one, unless [openTyped] has just looked one up for this account,
  /// which is then on screen; with one it is looked up, never approved.
  Future<void> open({String? code}) async {
    final String normalised = normaliseCode(code ?? '');
    final typedAhead = _typedAhead;
    if (normalised.isEmpty &&
        typedAhead != null &&
        typedAhead.account == Auth.id() &&
        _isFresh(typedAhead.since)) {
      _typedAhead = null;
      refreshUI();

      return;
    }

    forget();
    if (normalised.isEmpty) {
      refreshUI();

      return;
    }

    _routeCode = normalised;
    codeController.text = _display(normalised);
    await lookup();
  }

  /// Looks up [code], which the person typed on a screen of the host, and
  /// answers whether it is a pending one.
  ///
  /// On true go to [MagicStarterConfig.deviceApproveRoute] without a `code`:
  /// the screen opens on its facts, and Approve is still the person's to press.
  /// Only that next opening shows it, within a minute and to the account that
  /// typed it. On false [error] says why; it is null when a newer call,
  /// [forget] or a change of account overtook this one. The person has to be
  /// signed in, as for the screen.
  ///
  /// Hand over a code read from the person's own typing and nothing else. It is
  /// approved as typed, from any network, so a code out of a link, a QR code or
  /// a notification goes into the route as `code`, where it stays a link code.
  Future<bool> openTyped(String code) async {
    forget();
    codeController.text = _display(normaliseCode(code));

    final Object? account = Auth.id();
    final int epoch = _epoch + 1;
    await lookup();

    // Only the call that still owns the controller may touch it: a newer one
    // may already wait for its screen.
    if (epoch != _epoch || _status != MagicStarterDeviceApproveStatus.ready) {
      return false;
    }

    if (Auth.id() != account) {
      forget();
      refreshUI();

      return false;
    }

    _typedAhead = (account: account, since: Carbon.now().toDateTime);

    return true;
  }

  /// Whether a code that waits [since] then may still open its screen. A clock
  /// set back must not lengthen the wait.
  bool _isFresh(DateTime since) {
    final Duration waited = Carbon.now().toDateTime.difference(since);

    return !waited.isNegative && waited < _typedAheadFor;
  }

  /// Looks up the code in the field and shows its facts.
  ///
  /// Refused while an approval or denial is in flight: that decision owns the
  /// busy state until its answer lands.
  Future<void> lookup() async {
    if (_busy) return;

    // 1. A code that cannot be one never costs a request.
    final String code = normaliseCode(codeController.text);
    if (code.length != MagicStarterConfig.deviceCodeLength()) {
      _setError('magic_starter.device_approve.invalid');

      return;
    }

    // 2. Look it up; nothing about the code changes on the server.
    final int epoch = ++_epoch;
    _status = MagicStarterDeviceApproveStatus.looking;
    _error = null;
    _facts = null;
    _lookedUp = null;
    _linkCode = null;
    _mustType = false;
    refreshUI();
    final MagicResponse? response = await _send(
      'lookup',
      () => Http.get(lookupPath(code)),
    );
    if (epoch != _epoch) return;

    // 3. Read the answer: a wrong code and a broken request are told apart.
    final MagicStarterDeviceApproveFacts? facts = response == null
        ? null
        : _readFacts(response);
    if (facts == null) {
      _fail(response);

      return;
    }

    _facts = facts;
    _lookedUp = code;
    _status = MagicStarterDeviceApproveStatus.ready;
    if (code == _routeCode) {
      if (facts.sameNetwork) {
        _linkCode = code;
      } else {
        _requireTyping();
      }
    }
    refreshUI();
  }

  /// Approves the TV, with [proof] when the server asked for one.
  ///
  /// Acts on the code whose facts are on screen, and only while the field
  /// holds it ([canApprove]); otherwise it stops without a request.
  Future<MagicStarterDeviceApproveOutcome> approve({
    Map<String, String> proof = const <String, String>{},
  }) async {
    if (!canApprove) return MagicStarterDeviceApproveOutcome.stopped;

    // 1. `link` only for the route's code, untouched, on its own network.
    final String code = _lookedUp!;
    final String entry = code == _linkCode ? 'link' : 'typed';
    final int epoch = _epoch;
    _busy = true;
    _error = null;
    _proofError = null;
    refreshUI();

    final MagicResponse? response = await _send(
      'approve',
      () => Http.post(
        approvePath(code),
        data: <String, dynamic>{'entry': entry, ...proof},
      ),
    );
    if (epoch != _epoch) return MagicStarterDeviceApproveOutcome.stopped;
    _busy = false;

    // 2. The server's answer, told apart by what a person can do about it.
    if (response == null) {
      _fail(null);

      return MagicStarterDeviceApproveOutcome.stopped;
    }

    if (response.successful) {
      _status = MagicStarterDeviceApproveStatus.approved;
      refreshUI();

      return MagicStarterDeviceApproveOutcome.approved;
    }

    if (response.statusCode == 423 || _refusedProof(response)) {
      _proofError = response.errorsList.firstOrNull;
      refreshUI();

      return MagicStarterDeviceApproveOutcome.needsProof;
    }

    if (_mustBeTyped(response)) {
      _requireTyping();
      refreshUI();

      return MagicStarterDeviceApproveOutcome.stopped;
    }

    _fail(response);

    return MagicStarterDeviceApproveOutcome.stopped;
  }

  /// Denies the TV: the code is spent and the TV is told no.
  ///
  /// Acts on the code whose facts are on screen, so it does nothing while the
  /// field holds another code ([canDeny]).
  Future<void> deny() async {
    final String? code = _lookedUp;
    if (code == null || !canDeny) return;

    final int epoch = _epoch;
    _busy = true;
    _error = null;
    refreshUI();
    final MagicResponse? response = await _send(
      'deny',
      () => Http.post(denyPath(code)),
    );
    if (epoch != _epoch) return;
    _busy = false;

    if (response != null && response.successful) {
      _status = MagicStarterDeviceApproveStatus.denied;
      refreshUI();

      return;
    }

    _fail(response);
  }

  /// Leaves for home once the approval is done.
  void close() => navigateTo(MagicStarterConfig.homeRoute());

  /// Drops the code, its facts and any error without notifying: the screen
  /// calls it as it opens and as it leaves, when nobody listens.
  void forget() {
    _epoch++;
    _status = MagicStarterDeviceApproveStatus.entering;
    _facts = null;
    _error = null;
    _proofError = null;
    _mustType = false;
    _busy = false;
    _typedAhead = null;
    _lookedUp = null;
    _routeCode = null;
    _linkCode = null;
    codeController.clear();
  }

  @override
  void onClose() {
    codeController.dispose();
    super.onClose();
  }

  // -------------------------------------------------------------------------
  // Internals
  // -------------------------------------------------------------------------

  /// A route code that must not approve: its field is emptied so the person
  /// types it from the TV, and what is typed from here on is the person's.
  void _requireTyping() {
    _mustType = true;
    _routeCode = null;
    _linkCode = null;
    codeController.clear();
  }

  /// Returns to the entry step with [key]'s sentence.
  void _setError(String key) {
    _status = MagicStarterDeviceApproveStatus.entering;
    _facts = null;
    _lookedUp = null;
    _linkCode = null;
    _mustType = false;
    _error = trans(key);
    refreshUI();
  }

  /// Sends one request; `null` when it never got an answer (offline, a
  /// timeout, DNS). Only [what] and the error's type reach the log: the path
  /// carries the code.
  Future<MagicResponse?> _send(
    String what,
    Future<MagicResponse> Function() request,
  ) async {
    try {
      return await request();
    } catch (error) {
      Log.warning(
        '[MagicStarterDeviceApproveController] the $what request failed '
        '(${error.runtimeType}).',
      );

      return null;
    }
  }

  /// Ends the step on a refusal, or on no answer at all ([response] `null`).
  /// A 404 is the one answer for a code that is wrong, expired or already
  /// decided, and sends the person back to the field; anything else keeps the
  /// screen, which can be retried, and says the request failed, or, on a 429,
  /// that the person has to wait before trying again.
  void _fail(MagicResponse? response) {
    if (response != null && response.notFound) {
      _setError('magic_starter.device_approve.invalid');

      return;
    }

    final String key = response?.statusCode == 429
        ? 'magic_starter.device_approve.throttled'
        : 'magic_starter.device_approve.failed';

    if (_status == MagicStarterDeviceApproveStatus.looking) {
      _setError(key);

      return;
    }

    _error = trans(key);
    refreshUI();
  }

  /// A 422 that carries field errors: the proof sent was wrong.
  bool _refusedProof(MagicResponse response) =>
      response.isValidationError && response.errorsList.isNotEmpty;

  /// The 422 the server gives a link code approved from another network.
  bool _mustBeTyped(MagicResponse response) =>
      response.isValidationError && response['error'] == 'code_must_be_typed';

  MagicStarterDeviceApproveFacts? _readFacts(MagicResponse response) {
    final Object? body = response.data;
    if (!response.successful || body is! Map<String, dynamic>) return null;

    final Object? device = body['device'];
    final DateTime? issuedAt = DateTime.tryParse('${body['issued_at']}');
    final Object? sameNetwork = body['same_network'];
    if (device is! Map<String, dynamic> ||
        issuedAt == null ||
        sameNetwork is! bool) {
      return null;
    }

    final Object? agent = device['agent'];
    final Map<String, dynamic> read = agent is Map<String, dynamic>
        ? agent
        : const <String, dynamic>{};

    return MagicStarterDeviceApproveFacts(
      device: sessionDeviceTitle(
        platform: '${read['platform'] ?? ''}',
        browser: '${read['browser'] ?? ''}',
        app: '${read['app'] ?? ''}',
      ),
      reportedName: _text(device['reported_name']),
      issueCountry: _text(body['issue_country']),
      approverCountry: _text(body['approver_country']),
      issuedAt: issuedAt,
      sameNetwork: sameNetwork,
    );
  }

  static String? _text(Object? value) {
    final String text = '${value ?? ''}'.trim();

    return text.isEmpty ? null : text;
  }

  /// [code] as the TV prints it: a dash after every
  /// [MagicStarterConfig.deviceCodeGroup] characters.
  static String _display(String code) {
    final int group = MagicStarterConfig.deviceCodeGroup();
    if (group == 0 || code.length != MagicStarterConfig.deviceCodeLength()) {
      return code;
    }

    return [
      for (int start = 0; start < code.length; start += group)
        code.substring(start, math.min(start + group, code.length)),
    ].join('-');
  }
}
