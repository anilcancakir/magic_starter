import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:magic_starter/src/support/refusal_message.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    MagicApp.reset();
    Magic.flush();
    setUpMagicStarterForTests();
  });

  String read(Object? body, int status) =>
      refusalMessage(Http.response(body, status), fallback: 'Try again.');

  test('a 4xx shows its message', () {
    expect(read({'message': 'It is closed.'}, 409), 'It is closed.');
  });

  test('a sentence that arrives only in errors is shown', () {
    for (final int status in <int>[403, 409, 422]) {
      expect(
        read({
          'errors': {
            'code': ['Wrong code.'],
          },
        }, status),
        'Wrong code.',
      );
    }
  });

  test('a blank field error falls through to the next text', () {
    const Map<String, dynamic> errors = {
      'code': [' '],
      'name': ['Too long.'],
    };

    expect(read({'errors': errors}, 422), 'Too long.');
    expect(
      read({
        'message': 'It is closed.',
        'errors': {
          'code': [''],
        },
      }, 409),
      'It is closed.',
    );
    expect(
      read({
        'errors': {
          'code': [''],
        },
      }, 422),
      'Try again.',
    );
  });

  test("the framework's 429 says to wait", () {
    expect(
      read({'message': 'Too Many Attempts.'}, 429),
      'Too many attempts. Please wait a moment and try again.',
    );
  });

  test('a switched-off feature shows the reason staff wrote', () {
    expect(
      read({'code': 'feature_switched_off', 'message': 'Back at noon.'}, 503),
      'Back at noon.',
    );
  });

  test('a switched-off feature without a reason shows the fallback', () {
    for (final String? reason in <String?>[null, ' ']) {
      expect(
        read({'code': 'feature_switched_off', 'message': reason}, 503),
        'Try again.',
      );
    }
  });

  test('every other 5xx and a missing answer show the fallback', () {
    expect(read({'message': 'Service Unavailable'}, 503), 'Try again.');
    expect(
      read({'code': 'feature_switched_off', 'message': 'Trace'}, 500),
      'Try again.',
    );
    expect(read('<html></html>', 502), 'Try again.');
    expect(
      refusalMessage(
        Http.failure(MagicNetworkFailure.timeout),
        fallback: 'Try again.',
      ),
      'Try again.',
    );
  });
}
