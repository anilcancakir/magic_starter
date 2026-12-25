import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

import 'field_theme_fixture.dart';

/// `MagicStarterFieldTheme.fillClassName` is one fill for every control a person
/// types or picks in, so a host with a page of its own can make them
/// translucent without touching `bg-surface-container-high`, which the tooltip
/// and other surfaces that have to stay opaque paint too.
void main() {
  setUp(() {
    MagicApp.reset();
    Magic.flush();
    WindParser.clearCache();
  });

  tearDown(() {
    MagicApp.reset();
    Magic.flush();
  });

  const Color hostFill = Color(0x80123456);
  const Color callerFill = Color(0xFF654321);

  /// The fills painted by the boxes under [control].
  List<Color> fillsOf(WidgetTester tester, Finder control) => <Color>[
    for (final DecoratedBox box in tester.widgetList<DecoratedBox>(
      find.descendant(of: control, matching: find.byType(DecoratedBox)),
    ))
      if (box.decoration case BoxDecoration(:final Color color)) color,
  ];

  const List<SelectOption<String>> options = <SelectOption<String>>[
    SelectOption<String>(value: 'a', label: 'A'),
  ];

  final Map<String, Widget Function(String? className)> controls =
      <String, Widget Function(String?)>{
        'MSInput': (className) => MSInput(className: className),
        'MSInput in error': (className) =>
            MSInput(state: InputState.error, className: className),
        'MSTextarea': (className) => MSTextarea(className: className),
        'MSTextarea in error': (className) =>
            MSTextarea(state: TextareaState.error, className: className),
        'MSSelect': (className) => MSSelect<String>(
          options: options,
          classNames: className == null ? null : {'trigger': className},
        ),
        'MSCombobox': (className) => MSCombobox<String>(
          options: options,
          classNames: className == null ? null : {'trigger': className},
        ),
      };

  for (final MapEntry(key: name, value: build) in controls.entries) {
    testWidgets('$name paints the fill of the field theme', (tester) async {
      MagicStarter.useFieldTheme(
        const MagicStarterFieldTheme(fillClassName: 'bg-[#80123456]'),
      );
      await pumpControlAt(tester, kPhone, build(null));

      expect(fillsOf(tester, find.byType(build(null).runtimeType)), [hostFill]);
    });

    testWidgets('$name lets a caller className win over the theme fill', (
      tester,
    ) async {
      MagicStarter.useFieldTheme(
        const MagicStarterFieldTheme(fillClassName: 'bg-[#80123456]'),
      );
      await pumpControlAt(tester, kPhone, build('bg-[#654321]'));

      expect(fillsOf(tester, find.byType(build(null).runtimeType)), [
        callerFill,
      ]);
    });
  }

  for (final MapEntry(key: name, value: build) in controls.entries) {
    testWidgets('$name paints no fill when the theme names none', (
      tester,
    ) async {
      MagicStarter.useFieldTheme(
        const MagicStarterFieldTheme(fillClassName: ''),
      );
      // With the aliases a host installs, so a stock fill left in place paints.
      await pumpControlAt(
        tester,
        kPhone,
        WindTheme(
          data: WindThemeData(
            aliases: MagicStarterTokens.defaultAliases,
            syncWithSystem: false,
          ),
          child: build(null),
        ),
      );

      expect(
        fillsOf(
          tester,
          find.byType(build(null).runtimeType),
        ).where((color) => color.a > 0),
        isEmpty,
      );
    });
  }

  test('the stock fill is the one the recipes wrote', () {
    expect(
      const MagicStarterFieldTheme().fillClassName,
      'bg-surface-container-high',
    );
    expect(
      selectRecipe()['trigger'],
      contains('rounded-lg bg-surface-container-high border'),
    );
    expect(
      comboboxRecipe()['trigger'],
      contains('rounded-lg bg-surface-container-high border'),
    );
  });
}
