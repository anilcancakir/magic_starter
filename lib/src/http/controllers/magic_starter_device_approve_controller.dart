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
/// Every part is the server's own reading except [reportedName], which is
/// whatever the TV said about itself and is shown marked as reported.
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
/// The screen (`/auth/device/approve?code=&entry=`) opens with [open]. A code
/// is only ever looked up (`GET auth/device/{code}`), which changes nothing:
/// opening the page never approves. [approve] and [deny] are what the person
/// presses.
///
/// A code that came in a link (`entry=link`) is the one a stranger can forward,
/// so when the lookup says the approval comes from another network the code is
/// dropped from the field and [mustType] asks for it to be typed from the TV.
/// The approval then carries `entry: typed`; `entry: link` goes up only for a
/// link code left untouched on the network that requested it.
///
/// A 423 answer (the account has two-factor confirmed) is [needsProof]: the
/// screen gathers the proof with `confirmIdentity` and calls [approve] again
/// with it.
///
/// The code never reaches a log line.
class MagicStarterDeviceApproveController extends MagicController
    with NavigatesRoutes {
  static MagicStarterDeviceApproveController get instance =>
      Magic.findOrPut(MagicStarterDeviceApproveController.new);

  /// The code alphabet, without the characters that read alike (vowels, 0, 1).
  static const String _alphabet = 'BCDFGHJKLMNPQRSTVWXZ';

  /// Characters in a code, dash excluded.
  static const int _codeLength = 8;

  /// The code as the server keeps it: upper case, with every character outside
  /// the alphabet (the dash, spaces) dropped.
  static String normaliseCode(String raw) {
    return raw.toUpperCase().split('').where(_alphabet.contains).join();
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

  /// The code the lookup answered for; what Deny acts on.
  String? _lookedUp;

  /// The code a link carried, until the lookup has read it.
  String? _linkPending;

  /// The link code that may still go up as `entry: link`.
  String? _linkCode;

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

  /// Whether the code must be typed from the TV before Approve: it came in a
  /// link and the approval is not on the network that requested it.
  bool get mustType => _mustType;

  /// Whether a request is in flight.
  bool get isBusy => _busy;

  /// Whether Approve can be pressed: the facts are on screen and a whole code
  /// stands in the field.
  bool get canApprove =>
      _status == MagicStarterDeviceApproveStatus.ready &&
      !_busy &&
      normaliseCode(codeController.text).length == _codeLength;

  /// Whole minutes since the code was issued.
  int get issuedMinutesAgo {
    final int minutes = DateTime.now().difference(_facts!.issuedAt).inMinutes;

    return minutes < 0 ? 0 : minutes;
  }

  /// Opens the screen on the route's [code] and [entry] query values.
  ///
  /// Anything an earlier visit left is dropped first. With no code the field
  /// waits for one; with one it is looked up, never approved.
  Future<void> open({String? code, String? entry}) async {
    forget();

    final String normalised = normaliseCode(code ?? '');
    if (normalised.isEmpty) {
      refreshUI();

      return;
    }

    _linkPending = entry == 'link' ? normalised : null;
    codeController.text = _display(normalised);
    await lookup();
  }

  /// Looks up the code in the field and shows its facts.
  Future<void> lookup() async {
    // 1. A code that cannot be one never costs a request.
    final String code = normaliseCode(codeController.text);
    final String? linkPending = _linkPending;
    _linkPending = null;
    if (code.length != _codeLength) {
      _setError('magic_starter.device_approve.invalid');

      return;
    }

    // 2. Look it up; nothing about the code changes on the server.
    _status = MagicStarterDeviceApproveStatus.looking;
    _error = null;
    _facts = null;
    _lookedUp = null;
    _linkCode = null;
    _mustType = false;
    refreshUI();
    final MagicResponse response = await Http.get(lookupPath(code));

    // 3. Read the answer: a wrong code and a broken request are told apart.
    final MagicStarterDeviceApproveFacts? facts = _readFacts(response);
    if (facts == null) {
      _fail(response);

      return;
    }

    _facts = facts;
    _lookedUp = code;
    _status = MagicStarterDeviceApproveStatus.ready;
    if (linkPending == code) {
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
  /// The code is the one in the field, so a typed code is what goes up.
  Future<MagicStarterDeviceApproveOutcome> approve({
    Map<String, String> proof = const <String, String>{},
  }) async {
    if (!canApprove) return MagicStarterDeviceApproveOutcome.stopped;

    // 1. `link` only for the link's own code, untouched, on its own network.
    final String code = normaliseCode(codeController.text);
    final String entry = code == _linkCode ? 'link' : 'typed';
    _busy = true;
    _error = null;
    _proofError = null;
    refreshUI();

    final MagicResponse response = await Http.post(
      approvePath(code),
      data: <String, dynamic>{'entry': entry, ...proof},
    );
    _busy = false;

    // 2. The server's answer, told apart by what a person can do about it.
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
  Future<void> deny() async {
    final String? code = _lookedUp;
    if (code == null || _busy) return;

    _busy = true;
    _error = null;
    refreshUI();
    final MagicResponse response = await Http.post(denyPath(code));
    _busy = false;

    if (response.successful) {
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
    _status = MagicStarterDeviceApproveStatus.entering;
    _facts = null;
    _error = null;
    _proofError = null;
    _mustType = false;
    _busy = false;
    _lookedUp = null;
    _linkPending = null;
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

  /// A link code that must not approve: its field is emptied so the person
  /// types it from the TV, and nothing of it is kept for [approve].
  void _requireTyping() {
    _mustType = true;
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

  /// Ends the step on a refusal. A 404 is the one answer for a code that is
  /// wrong, expired or already decided, and sends the person back to the field;
  /// anything else keeps the screen and says the request failed.
  void _fail(MagicResponse response) {
    if (response.notFound) {
      _setError('magic_starter.device_approve.invalid');

      return;
    }

    if (_status == MagicStarterDeviceApproveStatus.looking) {
      _setError('magic_starter.device_approve.failed');

      return;
    }

    _error = trans('magic_starter.device_approve.failed');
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

  /// [code] as the TV prints it, `XXXX-XXXX`.
  static String _display(String code) {
    if (code.length != _codeLength) return code;

    return '${code.substring(0, 4)}-${code.substring(4)}';
  }
}
