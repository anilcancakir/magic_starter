import 'package:magic_notifications/magic_notifications.dart';

/// A push driver that keeps the external id it was logged in as, and releases
/// it only when [onLogout] completes: a future that never does is a stuck SDK,
/// one that throws is a failing one.
class StubPushDriver extends PushDriver {
  StubPushDriver(this.onLogout);

  final Future<void> Function() onLogout;

  String? externalId;

  /// How many times the release was asked for.
  int releases = 0;

  @override
  String get name => 'stub';

  @override
  bool get isSupported => true;

  @override
  bool get isOptedIn => true;

  @override
  Future<PushPermissionState> permissionState() async =>
      PushPermissionState.authorized;

  @override
  Future<void> initialize(Map<String, dynamic> config) async {}

  @override
  Future<void> login(String externalId) async => this.externalId = externalId;

  @override
  Future<void> logout() async {
    releases++;
    await onLogout();
    externalId = null;
  }

  @override
  Future<String?> currentExternalId() async => externalId;

  @override
  Future<String?> currentSubscriptionId() async => 'subscription';

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> optIn() async {}

  @override
  Future<void> optOut() async {}

  @override
  Future<void> setTags(Map<String, String> tags) async {}

  @override
  Future<void> removeTag(String key) async {}

  @override
  Stream<PushNotificationEvent> get onNotificationReceived =>
      const Stream.empty();

  @override
  Stream<PushNotificationEvent> get onNotificationClicked =>
      const Stream.empty();

  @override
  Stream<PushPermissionState> get onPermissionChanged => const Stream.empty();

  @override
  Stream<PushIdentityChange> get onIdentityChanged => const Stream.empty();
}
