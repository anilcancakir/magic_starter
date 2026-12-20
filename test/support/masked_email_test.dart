import 'package:flutter_test/flutter_test.dart';
import 'package:magic_starter/magic_starter.dart';

void main() {
  group('magicStarterMaskEmail', () {
    test('keeps the first letter and the domain', () {
      expect(magicStarterMaskEmail('alice@example.com'), 'a***@example.com');
    });

    test('hides how long the local part is', () {
      expect(magicStarterMaskEmail('a@example.com'), 'a***@example.com');
      expect(
        magicStarterMaskEmail('alexandra.long@example.com'),
        'a***@example.com',
      );
    });

    test('splits at the last @ of a quoted local part', () {
      expect(magicStarterMaskEmail('"a@b"@example.com'), '"***@example.com');
    });

    test('echoes nothing of a value that is not an address', () {
      expect(magicStarterMaskEmail('alice'), '***');
      expect(magicStarterMaskEmail('@example.com'), '***');
      expect(magicStarterMaskEmail(''), '***');
    });
  });
}
