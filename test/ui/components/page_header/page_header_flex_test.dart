import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

/// A header whose own container flexes has to hand its `Flexible` straight to
/// the row or column around it.
void main() {
  late int backs;

  setUp(() {
    MagicApp.reset();
    Magic.flush();
    Magic.singleton('magic_starter', () => MagicStarterManager());
    backs = 0;
  });

  tearDown(() {
    MagicApp.reset();
    Magic.flush();
  });

  Widget app(Widget body) => MaterialApp(
    home: WindTheme(
      data: WindThemeData(),
      child: Scaffold(body: body),
    ),
  );

  MSPageHeader header({
    String? className,
    bool back = true,
    bool? inlineActions,
    MSPageHeaderSize size = MSPageHeaderSize.regular,
    List<Widget>? actions,
  }) => MSPageHeader(
    title: 'Milk',
    className: className,
    inlineActions: inlineActions,
    size: size,
    actions: actions,
    backLabel: back ? 'Stock' : null,
    backFallback: back ? '/stock' : null,
    onBack: () => backs++,
  );

  Finder control() => find.byWidgetPredicate(
    (Widget w) => w is WAnchor && w.semanticLabel == 'Stock',
  );

  Widget row(Widget child) =>
      Row(children: <Widget>[child, const SizedBox(width: 40)]);

  Widget windRow(Widget child) => WDiv(
    className: 'flex flex-row',
    children: <Widget>[child, const SizedBox(width: 40)],
  );

  for (final String className in <String>[
    'flex-1',
    'flex-1 min-w-0',
    'grow',
    'flex-initial',
    'shrink',
    'md:flex-1',
  ]) {
    for (final bool back in <bool>[true, false]) {
      final String name =
          '$className ${back ? 'with' : 'without'} a back control';

      testWidgets('$name lays out in a Row', (tester) async {
        await tester.pumpWidget(
          app(row(header(className: className, back: back))),
        );

        expect(tester.takeException(), isNull);
      });

      testWidgets('$name lays out in a WDiv row', (tester) async {
        await tester.pumpWidget(
          app(windRow(header(className: className, back: back))),
        );

        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final bool inline in <bool>[false, true]) {
    final String field = inline
        ? 'containerInlineClassName'
        : 'containerClassName';

    testWidgets('a flex class in the theme $field lays out', (tester) async {
      const String flexing = 'flex-1 flex flex-row items-center gap-4 p-2';
      MagicStarter.manager.pageHeaderTheme = inline
          ? const MagicStarterPageHeaderTheme().copyWith(
              containerInlineClassName: flexing,
            )
          : const MagicStarterPageHeaderTheme().copyWith(
              containerClassName: flexing,
            );

      await tester.pumpWidget(app(row(header(inlineActions: inline))));

      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a flex class through MSPageScaffold.headerClassName lays out', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        const MSPageScaffold(
          title: 'Milk',
          scrollable: false,
          headerClassName: 'flex-1',
          backLabel: 'Stock',
          backFallback: '/stock',
          children: <Widget>[SizedBox(height: 40)],
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('a flexing compact bar without a blur lays out', (tester) async {
    MagicStarter.manager.pageHeaderTheme = const MagicStarterPageHeaderTheme()
        .copyWith(
          compactBarClassName: 'flex-1 px-2 bg-white',
          compactBarBlurSigma: 0,
        );

    await tester.pumpWidget(app(row(header(size: MSPageHeaderSize.compact))));

    expect(tester.takeException(), isNull);
  });

  testWidgets('the control of a flexed header keeps its own box as its area', (
    tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(app(row(header(className: 'flex-1'))));
    final Rect box = tester.getRect(control());

    expect(box.size, const Size(36, 36));
    expect(tester.getSemantics(control()).rect.size, const Size(36, 36));
    await tester.tapAt(box.center);
    await tester.tapAt(box.centerLeft - const Offset(3, 0));
    await tester.tapAt(box.topCenter - const Offset(0, 3));
    expect(backs, 1);
    handle.dispose();
  });
}
