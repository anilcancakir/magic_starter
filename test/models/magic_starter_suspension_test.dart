import 'package:flutter_test/flutter_test.dart';
import 'package:magic_starter/magic_starter.dart';

void main() {
  group('MagicStarterSuspension.fromMap', () {
    test('reads the answer of the API', () {
      final suspension = MagicStarterSuspension.fromMap(<String, dynamic>{
        'code': 'account_suspended',
        'reason': 'spam',
        'message': 'Your account is suspended for sending spam.',
        'until': '2030-02-01T08:30:00Z',
        'appeal_url': 'https://example.com/appeal',
      });

      expect(suspension.reason, 'spam');
      expect(suspension.message, 'Your account is suspended for sending spam.');
      expect(suspension.until, DateTime.utc(2030, 2, 1, 8, 30));
      expect(suspension.until!.isUtc, isTrue);
      expect(suspension.appealUrl, 'https://example.com/appeal');
    });

    test('keeps the instant of an end written with an offset', () {
      final suspension = MagicStarterSuspension.fromMap(<String, dynamic>{
        'until': '2030-02-01T11:30:00+03:00',
      });

      expect(suspension.until, DateTime.utc(2030, 2, 1, 8, 30));
    });

    test('reads an end without an offset as UTC', () {
      final suspension = MagicStarterSuspension.fromMap(<String, dynamic>{
        'until': '2030-02-01T08:30:00',
      });

      expect(suspension.until, DateTime.utc(2030, 2, 1, 8, 30));
    });

    for (final MapEntry<String, Map<String, dynamic>> body
        in <String, Map<String, dynamic>>{
          'nothing': <String, dynamic>{},
          'nulls': <String, dynamic>{
            'reason': null,
            'message': null,
            'until': null,
            'appeal_url': null,
          },
          'other types': <String, dynamic>{
            'reason': 7,
            'message': <String>['no'],
            'until': 1893456000,
            'appeal_url': false,
          },
          'blanks': <String, dynamic>{
            'reason': '',
            'message': ' ',
            'until': 'tomorrow',
            'appeal_url': ' ',
          },
        }.entries) {
      test('survives ${body.key}', () {
        final suspension = MagicStarterSuspension.fromMap(body.value);

        expect(suspension.reason, isEmpty);
        expect(suspension.message, isEmpty);
        expect(suspension.until, isNull);
        expect(suspension.appealUrl, isNull);
      });
    }
  });

  test('two suspensions that say the same are equal', () {
    MagicStarterSuspension read(String message) =>
        MagicStarterSuspension.fromMap(<String, dynamic>{
          'reason': 'spam',
          'message': message,
          'until': '2030-02-01T08:30:00Z',
        });

    expect(read('a'), read('a'));
    expect(read('a').hashCode, read('a').hashCode);
    expect(read('a'), isNot(read('b')));
  });

  test('ends at its end, and never without one', () {
    final DateTime end = DateTime.utc(2030, 2);
    final ending = MagicStarterSuspension(
      reason: 'spam',
      message: '',
      until: end,
    );

    expect(
      ending.hasEndedAt(end.subtract(const Duration(seconds: 1))),
      isFalse,
    );
    expect(ending.hasEndedAt(end), isTrue);
    expect(
      const MagicStarterSuspension(
        reason: 'spam',
        message: '',
      ).hasEndedAt(DateTime.utc(9999)),
      isFalse,
    );
  });
}
