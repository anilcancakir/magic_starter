import 'package:magic/magic.dart';

import 'control_name.dart';

/// A sign-out that ended without clearing this device, because its storage
/// threw: what the person is told, and the reminder the next start reads.
///
/// The reminder lives in the cache, since the vault is what just failed, and in
/// the vault for an app that binds no cache.
abstract final class UnfinishedSignOut {
  static const String _key = 'magic_starter.sign_out_unfinished';

  /// Long enough to outlive any gap between two starts. A cache write without
  /// a lifetime takes the store's own, an hour in the shipped config.
  static const Duration _lifetime = Duration(days: 3650);

  static const Duration _noticeDuration = Duration(seconds: 6);

  /// Logs [error] under [owner] by type only, and leaves the reminder.
  ///
  /// Never throws.
  static Future<void> record(
    String owner,
    Object error,
    StackTrace stackTrace,
  ) async {
    Log.error(
      '[$owner] the sign-out did not finish (${error.runtimeType}).'
      '\n$stackTrace',
    );

    await _guarded('reminder', _write);
  }

  /// Tells the person that the token may still be on this device.
  static void tell() {
    Magic.toast(
      magicStarterControlName(
        'auth.logout_unfinished',
        'The sign-out on this device did not finish. It will be tried again '
            'the next time the app starts.',
      ),
      duration: _noticeDuration,
    );
  }

  /// Finishes the sign-out an earlier run left behind, if there is one.
  ///
  /// The reminder stays when storage refuses again, so the start after this
  /// one tries as well. Never throws.
  static Future<void> finish() async {
    await _guarded('retry', () async {
      if (!await _isPending()) return;

      await Auth.logout();
      await _forget();
    });
  }

  /// Drops the reminder, for a session that began after it was left.
  static Future<void> forget() async {
    await _guarded('clean-up', () async {
      if (await _isPending()) await _forget();
    });
  }

  static bool get _hasCache => Magic.bound('cache');

  /// An app that binds neither store cannot have left a reminder.
  static Future<bool> _isPending() async {
    if (_hasCache) return Cache.has(_key);
    if (!Magic.bound('vault')) return false;

    return await Vault.get(_key) != null;
  }

  static Future<void> _write() =>
      _hasCache ? Cache.put(_key, true, ttl: _lifetime) : Vault.put(_key, '1');

  static Future<void> _forget() =>
      _hasCache ? Cache.forget(_key) : Vault.delete(_key);

  static Future<void> _guarded(String step, Future<void> Function() run) async {
    try {
      await run();
    } catch (error, stackTrace) {
      Log.error(
        '[MagicStarter] the $step of an unfinished sign-out failed '
        '(${error.runtimeType}).\n$stackTrace',
      );
    }
  }
}
