import 'package:magic/magic.dart';
import 'package:magic_notifications/magic_notifications.dart';

import '../../../configuration/magic_starter_config.dart';

/// Releases the push identity and stops the poller for a session that is
/// ending, when the notifications feature is on.
///
/// Never throws: each of the two runs whatever the other did, and a failure is
/// logged under [owner] by type only.
Future<void> stopNotificationServices(String owner) async {
  if (!MagicStarterConfig.hasNotificationFeatures()) return;

  try {
    await Notify.logoutPush();
  } catch (error, stackTrace) {
    Log.error(
      '[$owner] the push release failed (${error.runtimeType}).\n$stackTrace',
    );
  }

  try {
    Notify.stopPolling();
  } catch (error, stackTrace) {
    Log.error(
      '[$owner] stopping the poller failed (${error.runtimeType}).\n'
      '$stackTrace',
    );
  }
}
