import 'dart:async';

import 'package:flutter/foundation.dart';

/// The seconds a "send again" button stays held back, one tick a second.
///
/// Its ticks notify the listeners of [seconds] alone, never a controller's.
class ResendCountdown {
  final _Seconds _seconds = _Seconds();
  Timer? _ticker;
  bool _isDisposed = false;

  ValueListenable<int> get seconds => _seconds;

  /// Counts down from [from], or stops at once for 0 and less. Does nothing
  /// once disposed: a page leaves after its controller closed.
  void start(int from) {
    if (_isDisposed) return;

    _ticker?.cancel();
    _seconds.set(from < 0 ? 0 : from);
    if (_seconds.value == 0) return;

    _ticker = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      if (_seconds.value <= 1) timer.cancel();
      _seconds.set(_seconds.value - 1);
    });
  }

  /// Stops as `start(0)` does, but tells the listeners after the current call
  /// returns. A page that leaves stops the countdown while the widget tree is
  /// locked, where a page beneath it on the same countdown cannot rebuild.
  void stop() {
    if (_isDisposed) return;

    _ticker?.cancel();
    if (_seconds.value == 0) return;

    _seconds.set(0, notify: false);
    scheduleMicrotask(() {
      if (!_isDisposed) _seconds.announce();
    });
  }

  void dispose() {
    _isDisposed = true;
    _ticker?.cancel();
    _seconds.dispose();
  }
}

/// A [ValueNotifier] that can also change without telling anyone yet.
class _Seconds extends ChangeNotifier implements ValueListenable<int> {
  int _value = 0;

  @override
  int get value => _value;

  void set(int value, {bool notify = true}) {
    if (value == _value) return;

    _value = value;
    if (notify) notifyListeners();
  }

  void announce() => notifyListeners();
}
