import 'package:flutter_test/flutter_test.dart';
import 'package:magic_starter/magic_starter.dart';

void main() {
  group('magicStarterWaitClock', () {
    test('reads as minutes and seconds under an hour', () {
      expect(magicStarterWaitClock(0), '0:00');
      expect(magicStarterWaitClock(29), '0:29');
      expect(magicStarterWaitClock(3599), '59:59');
    });

    test('names the hours from an hour up', () {
      expect(magicStarterWaitClock(3600), '1:00:00');
      expect(magicStarterWaitClock(5400), '1:30:00');
      expect(magicStarterWaitClock(86399), '23:59:59');
    });
  });
}
