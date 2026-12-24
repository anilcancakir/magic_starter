import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:magic_starter/src/cli/helpers/magic_starter_config_helper.dart';

void main() {
  test('the config that starter:publish copies turns every feature off but '
      'the ones a new app starts with', () {
    // The README, llms.txt and the configuration page say every screen
    // appears only when its toggle is on, so the template an app receives must
    // not switch any of them on. The client headers show nothing.
    final String source = File('lib/config/magic_starter.dart')
        .readAsStringSync();
    final Match? block = RegExp(r"'features':\s*\{([^}]*)\}")
        .firstMatch(source);

    expect(block, isNotNull, reason: 'the template has a features map');

    final Iterable<RegExpMatch> toggles = RegExp(r"'(\w+)':\s*(true|false)")
        .allMatches(block!.group(1)!);
    final List<String> enabled = <String>[
      for (final RegExpMatch toggle in toggles)
        if (toggle.group(2) == 'true') toggle.group(1)!,
    ];

    expect(toggles, isNotEmpty);
    expect(enabled, <String>['client_context_headers']);
    expect(MagicStarterConfigHelper.defaultOnFeatureKeys, <String>{
      'client_context_headers',
    }, reason: 'starter:install writes the same ones on');
  });
}
