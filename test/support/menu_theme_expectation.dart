import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

/// Pumps a page of the starter through [pump] under a host's menu theme and
/// expects every select on it to wear that theme.
Future<void> expectSelectsWearMenuTheme(
  WidgetTester tester,
  Future<void> Function() pump, {
  int selects = 1,
}) async {
  WText row(_, SelectOption<Object?> option, _, _) => WText(option.label);
  MagicStarter.useMenuTheme(
    MagicStarterMenuTheme(panelClassName: 'bg-[#123456]', optionBuilder: row),
  );
  await pump();

  final Iterable<WFormSelect<String>> found = tester.widgetList(
    find.byType(WFormSelect<String>, skipOffstage: false),
  );
  expect(found, hasLength(selects));
  for (final WFormSelect<String> select in found) {
    expect(select.itemBuilder, same(row));
    expect(select.menuClassName, endsWith('bg-[#123456]'));
  }
}
