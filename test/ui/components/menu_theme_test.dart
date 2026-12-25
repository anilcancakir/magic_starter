import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

import 'field_theme_fixture.dart';

/// `MagicStarterMenuTheme` is one look for every list that opens from a control:
/// the panel and rows of `MSDropdownMenu`, and the popup and options of
/// `MSSelect` and `MSCombobox`.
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

  const Color hostPanel = Color(0x80123456);
  const Color callerPanel = Color(0xFF654321);

  const List<SelectOption<String>> options = <SelectOption<String>>[
    SelectOption<String>(value: 'a', label: 'First'),
    SelectOption<String>(value: 'b', label: 'Second'),
  ];

  /// The colours painted by the boxes around [row], the panel's among them.
  Iterable<Color> coloursAround(WidgetTester tester, String row) => tester
      .widgetList<DecoratedBox>(
        find.ancestor(of: find.text(row), matching: find.byType(DecoratedBox)),
      )
      .map((box) => box.decoration)
      .whereType<BoxDecoration>()
      .map((decoration) => decoration.color)
      .nonNulls;

  Widget dropdown({String? className, String? itemClassName}) => MSDropdownMenu(
    className: className,
    items: [
      MSDropdownMenuItem(label: 'First', className: itemClassName),
      const MSDropdownMenuItem(label: 'Second', disabled: true),
    ],
    child: const WText('Open'),
  );

  final Map<String, Widget Function(String? className)> menus =
      <String, Widget Function(String?)>{
        'MSDropdownMenu': (className) => dropdown(className: className),
        'MSSelect': (className) => MSSelect<String>(
          options: options,
          placeholder: 'Open',
          classNames: className == null ? null : {'popup': className},
        ),
        'MSCombobox': (className) => MSCombobox<String>(
          options: options,
          placeholder: 'Open',
          classNames: className == null ? null : {'popup': className},
        ),
      };

  for (final MapEntry(key: name, value: build) in menus.entries) {
    testWidgets('$name paints the panel of the menu theme', (tester) async {
      MagicStarter.useMenuTheme(
        const MagicStarterMenuTheme(panelClassName: 'bg-[#80123456]'),
      );
      await pumpControlAt(tester, kPhone, build(null));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(coloursAround(tester, 'First'), contains(hostPanel));
    });

    testWidgets('$name lets a caller className win over the menu theme', (
      tester,
    ) async {
      MagicStarter.useMenuTheme(
        const MagicStarterMenuTheme(panelClassName: 'bg-[#80123456]'),
      );
      await pumpControlAt(tester, kPhone, build('bg-[#654321]'));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(coloursAround(tester, 'First'), contains(callerPanel));
      expect(coloursAround(tester, 'First'), isNot(contains(hostPanel)));
    });
  }

  testWidgets('a dropdown row takes the item class, disabled or not', (
    tester,
  ) async {
    MagicStarter.useMenuTheme(
      const MagicStarterMenuTheme(itemClassName: 'min-h-[60px]'),
    );
    await pumpControlAt(tester, kPhone, dropdown());
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    double pitch() =>
        tester.getCenter(find.text('Second')).dy -
        tester.getCenter(find.text('First')).dy;
    expect(pitch(), 60);
  });

  testWidgets('a dropdown row lets its own className win over the item class', (
    tester,
  ) async {
    MagicStarter.useMenuTheme(
      const MagicStarterMenuTheme(itemClassName: 'bg-[#80123456]'),
    );
    await pumpControlAt(
      tester,
      kPhone,
      dropdown(itemClassName: 'bg-[#654321]'),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(coloursAround(tester, 'First'), contains(callerPanel));
    expect(coloursAround(tester, 'First'), isNot(contains(hostPanel)));
  });

  for (final String name in <String>['MSSelect', 'MSCombobox']) {
    testWidgets('$name draws its options with the option builder', (
      tester,
    ) async {
      String? picked;
      MagicStarter.useMenuTheme(
        MagicStarterMenuTheme(
          optionBuilder: (context, option, isSelected, isHovered) =>
              Text('${option.label} built $isSelected'),
        ),
      );
      await pumpControlAt(
        tester,
        kPhone,
        name == 'MSSelect'
            ? MSSelect<String>(
                options: options,
                value: 'a',
                onChange: (value) => picked = value,
              )
            : MSCombobox<String>(
                options: options,
                value: 'a',
                onChange: (value) => picked = value,
              ),
      );
      await tester.tap(find.text('First'));
      await tester.pumpAndSettle();

      expect(find.text('First built true'), findsOneWidget);

      await tester.tap(find.text('Second built false'));
      await tester.pumpAndSettle();
      expect(picked, 'b');
    });
  }

  testWidgets('an itemBuilder on a combobox wins over the option builder', (
    tester,
  ) async {
    MagicStarter.useMenuTheme(
      MagicStarterMenuTheme(
        optionBuilder: (_, option, _, _) => Text('${option.label} theme'),
      ),
    );
    await pumpControlAt(
      tester,
      kPhone,
      MSCombobox<String>(
        options: options,
        placeholder: 'Open',
        itemBuilder: (_, option, _, _) => Text('${option.label} own'),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('First own'), findsOneWidget);
    expect(find.text('First theme'), findsNothing);
  });

  test(
    'the setter registers it, useWindTheme keeps it, useTheme resets it',
    () {
      MagicStarter.useMenuTheme(
        const MagicStarterMenuTheme(panelClassName: 'p-1.5'),
      );
      MagicStarter.useWindTheme(WindThemeData());

      expect(MagicStarter.menuTheme.panelClassName, 'p-1.5');
      expect(MagicStarter.theme.menu.panelClassName, 'p-1.5');

      MagicStarter.useTheme(const MagicStarterTheme());

      expect(MagicStarter.menuTheme.panelClassName, '');
    },
  );

  test('copyWith keeps every field it is not given', () {
    Widget row(BuildContext _, SelectOption<Object?> _, bool _, bool _) =>
        const SizedBox.shrink();
    final MagicStarterMenuTheme theme = MagicStarterMenuTheme(
      panelClassName: 'p-1.5',
      itemClassName: 'min-h-11',
      optionBuilder: row,
    ).copyWith();

    expect(theme.panelClassName, 'p-1.5');
    expect(theme.itemClassName, 'min-h-11');
    expect(theme.optionBuilder, row);
  });

  test('the stock theme leaves every popup class as it was', () {
    expect(
      selectRecipe()['popup'],
      'bg-surface border border-color-border rounded-lg shadow-md overflow-hidden',
    );
    expect(comboboxRecipe()['popup'], selectRecipe()['popup']);
  });
}
