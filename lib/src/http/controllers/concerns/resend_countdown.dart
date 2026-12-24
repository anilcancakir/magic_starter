import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:magic/magic.dart';

/// The seconds a "send again" button stays held back, one tick a second.
///
/// The seconds left are the smaller of the count the ticks reached and the time
/// until the end fixed at [start], so the ticks a suspended app never got are
/// not added to the wait, and a clock moved back does not lengthen it.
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
    _seconds.set(max(0, from));
    if (_seconds.value == 0) return;

    final DateTime end = Carbon.now().toDateTime.add(Duration(seconds: from));
    _ticker = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      final Duration left = end.difference(Carbon.now().toDateTime);
      final int byClock = (left.inMicroseconds / Duration.microsecondsPerSecond)
          .ceil();
      final int next = max(0, min(_seconds.value - 1, byClock));
      if (next == 0) timer.cancel();
      _seconds.set(next);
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
