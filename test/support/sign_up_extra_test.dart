import 'package:flutter_test/flutter_test.dart';
import 'package:magic_starter/src/support/sign_up_extra.dart';

void main() {
  // A release build has no assert, so this filter is what keeps the starter's
  // own values in place there.
  test('signUpExtra drops nulls and the keys the starter sends', () {
    expect(
      signUpExtra(
        {'email': 'other@example.com', 'referral_code': 'ABC', 'source': null},
        const {'email'},
      ),
      {'referral_code': 'ABC'},
    );
  });
}
