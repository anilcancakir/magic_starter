import 'package:flutter/gestures.dart';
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

  for (final String className in <String>['z-10', 'relative z-10', 'md:z-10']) {
    testWidgets('a $className header stays above an absolute sibling', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          MSPageContainer(
            className: 'relative',
            children: <Widget>[
              header(className: className),
              const WDiv(
                className: 'absolute top-0 left-0 right-0 h-40 bg-red-500',
              ),
            ],
          ),
        ),
      );

      await tester.tapAt(tester.getCenter(find.byIcon(Icons.chevron_left)));

      expect(backs, 1);
    });
  }

  for (final (String alias, String className) in <(String, String)>[
    ('md:z-10', 'hdr'),
    ('flex-1 hover:flex-none', 'hdr hover:bg-white'),
    ('hover:flex-1', 'hdr hover:bg-white'),
    // Wind expands `alias/N` too, the opacity going to the colour classes.
    ('md:z-10 bg-white', 'hdr/50'),
  ]) {
    testWidgets('an alias to $alias keeps the header across hover and width', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(700, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: WindTheme(
            data: WindThemeData(aliases: <String, String>{'hdr': alias}),
            child: Scaffold(
              body: WAnchor(
                onTap: () {},
                child: WDiv(
                  className: 'relative flex flex-col h-full',
                  children: <Widget>[
                    header(
                      className: className,
                      actions: const <Widget>[_Counted()],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      final State<_Counted> before = tester.state(find.byType(_Counted));
      final TestGesture mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
      );
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: const Offset(690, 700));

      await mouse.moveTo(tester.getCenter(find.text('Milk')));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(1000, 800);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(tester.state(find.byType(_Counted)), same(before));
    });
  }

  for (final MSPageHeaderSize size in MSPageHeaderSize.values) {
    testWidgets('a ${size.name} back control that is hidden is no button', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final SemanticsHandle handle = tester.ensureSemantics();
      MagicStarter.manager.pageHeaderTheme = const MagicStarterPageHeaderTheme()
          .copyWith(backControlClassName: 'flex size-9 md:hidden');

      await tester.pumpWidget(app(header(size: size)));

      expect(find.semantics.byLabel('Stock'), findsNothing);
      handle.dispose();
    });
  }

  for (final String className in <String>[
    'flex-1 hover:flex-none',
    'hover:flex-1',
    'hover:shrink',
  ]) {
    testWidgets('$className under a hovered anchor keeps the header', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          WAnchor(
            onTap: () {},
            // A column, where the header lays out whether or not the class
            // takes: Wind does not follow a `hover:` flex class.
            child: WDiv(
              className: 'flex flex-col h-full',
              children: <Widget>[
                header(
                  className: className,
                  actions: const <Widget>[_Counted()],
                ),
              ],
            ),
          ),
        ),
      );
      final State<_Counted> before = tester.state(find.byType(_Counted));
      final TestGesture mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
      );
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: const Offset(700, 500));

      await mouse.moveTo(tester.getCenter(find.text('Milk')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(tester.state(find.byType(_Counted)), same(before));
    });
  }
}

/// An action whose state tells whether it was mounted again.
class _Counted extends StatefulWidget {
  const _Counted();

  @override
  State<_Counted> createState() => _CountedState();
}

class _CountedState extends State<_Counted> {
  @override
  Widget build(BuildContext context) => const SizedBox(width: 20, height: 20);
}
