import 'package:magic/magic.dart';

import 'control_name.dart';

/// A sign-out that ended without clearing this device, because its storage
/// threw: what the person is told, and the reminder the next start reads.
///
/// The reminder lives in the cache, since the vault is what just failed, and in
/// the vault for an app that binds no cache.
abstract final class UnfinishedSignOut {
  static const String _key = 'magic_starter.sign_out_unfinished';

  static const String _left = '1';
  static const String _done = '0';

  /// Long enough to outlive any gap between two starts. A cache write without
  /// a lifetime takes the store's own, an hour in the shipped config.
  static const Duration _lifetime = Duration(days: 3650);

  static const Duration _noticeDuration = Duration(seconds: 6);

  /// Whether a sign-out of this run did not finish, known even when the
  /// reminder could not be saved.
  static bool _isUnfinished = false;

  /// Whether [finish] is ending a session right now.
  static bool get isFinishing => _isFinishing;
  static bool _isFinishing = false;

  /// Logs [error] under [owner] by type only, and leaves the reminder. Answers
  /// what [remember] does.
  ///
  /// Never throws.
  static Future<bool> record(
    String owner,
    Object error,
    StackTrace stackTrace,
  ) async {
    Log.error(
      '[$owner] the sign-out did not finish (${error.runtimeType}).'
      '\n$stackTrace',
    );

    return remember();
  }

  /// Leaves the reminder, and answers whether it was saved: only then does the
  /// next start try again. Never throws.
  static Future<bool> remember() {
    _isUnfinished = true;

    return _guarded('reminder', _write);
  }

  /// Whether a sign-out did not finish and nobody signed in since.
  static Future<bool> isPending() async => _isUnfinished || await _isSaved();

  /// Tells the person that the sign-out did not finish, and with [willRetry]
  /// that the next start tries again.
  static void tell({required bool willRetry}) {
    Magic.toast(
      willRetry
          ? magicStarterControlName(
              'auth.logout_unfinished',
              'The sign-out on this device did not finish. It will be tried '
                  'again the next time the app starts.',
            )
          : magicStarterControlName(
              'auth.logout_unfinished_no_retry',
              'The sign-out on this device did not finish. Sign in and sign '
                  'out again to finish it.',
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
      if (!await _isSaved()) return;

      _isFinishing = true;
      try {
        await Auth.logout();
      } finally {
        _isFinishing = false;
      }
      _isUnfinished = false;
      await _forget();
    });
  }

  /// Drops the reminder, for a session that began after it was left.
  static Future<void> forget() async {
    _isUnfinished = false;
    await _guarded('clean-up', () async {
      if (await _isSaved()) await _forget();
    });
  }

  static bool get _hasCache => Magic.bound('cache');

  /// An app that binds neither store cannot have left a reminder.
  static Future<bool> _isSaved() async {
    if (_hasCache) return Cache.has(_key);
    if (!Magic.bound('vault')) return false;

    return await Vault.get(_key) == _left;
  }

  static Future<void> _write() => _hasCache
      ? Cache.put(_key, true, ttl: _lifetime)
      : Vault.put(_key, _left);

  /// Overwrites the reminder in the vault instead of deleting it: a delete the
  /// vault refuses is what left it there, and a reminder that stays signs the
  /// person out at every start.
  static Future<void> _forget() =>
      _hasCache ? Cache.forget(_key) : Vault.put(_key, _done);

  /// Runs [step], and answers whether it did not throw.
  static Future<bool> _guarded(String step, Future<void> Function() run) async {
    try {
      await run();
      return true;
    } catch (error, stackTrace) {
      Log.error(
        '[MagicStarter] the $step of an unfinished sign-out failed '
        '(${error.runtimeType}).\n$stackTrace',
      );
      return false;
    }
  }
}
