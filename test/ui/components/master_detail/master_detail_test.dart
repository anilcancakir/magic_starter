import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:magic_starter/src/ui/components/master_detail/master_detail.preview.dart';

void main() {
  setUp(() {
    MagicApp.reset();
    Magic.flush();
    Magic.singleton('magic_starter', () => MagicStarterManager());
  });

  tearDown(() {
    MagicApp.reset();
    Magic.flush();
  });

  void setWidth(WidgetTester tester, double width) {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Widget wrap(Widget widget) {
    return MaterialApp(
      home: WindTheme(
        data: WindThemeData(),
        child: Scaffold(body: SingleChildScrollView(child: widget)),
      ),
    );
  }

  const Widget list = Text('list');
  const Widget item = Text('item');
  const Widget empty = Text('pick one');

  group('MasterDetailRecipe', () {
    test('the split row is a top-aligned row with the section gap', () {
      final String cls = masterDetailSplitRecipe();

      expect(cls, contains('flex-row'));
      expect(cls, contains('items-start'));
      expect(cls, contains('gap-6'));
    });

    test('the list column is fixed and never shrinks', () {
      final String cls = masterDetailMasterColumnRecipe();

      expect(cls, contains('w-96'));
      expect(cls, contains('flex-shrink-0'));
    });

    test('the detail column takes the rest and may shrink', () {
      final String cls = masterDetailDetailColumnRecipe();

      expect(cls, contains('flex-1'));
      expect(cls, contains('min-w-0'));
    });

    test('scrolling panes stretch the row and scroll each column', () {
      expect(
        masterDetailSplitRecipe(panesScroll: true),
        allOf(contains('items-stretch'), isNot(contains('items-start'))),
      );
      expect(
        masterDetailMasterColumnRecipe(panesScroll: true),
        contains('overflow-y-auto'),
      );
      expect(
        masterDetailDetailColumnRecipe(panesScroll: true),
        contains('overflow-y-auto'),
      );
      expect(masterDetailMasterColumnRecipe(), isNot(contains('overflow')));
    });

    test('a caller className is appended last', () {
      expect(
        masterDetailMasterColumnRecipe(className: 'w-80'),
        endsWith('w-80'),
      );
    });
  });

  group('below the breakpoint', () {
    testWidgets('shows the list alone when nothing is selected', (
      tester,
    ) async {
      setWidth(tester, 390);

      await tester.pumpWidget(
        wrap(const MSMasterDetail(master: list, placeholder: empty)),
      );

      expect(find.text('list'), findsOneWidget);
      expect(find.text('pick one'), findsNothing);
    });

    testWidgets('shows the selected item alone, as a pushed page', (
      tester,
    ) async {
      setWidth(tester, 1023);

      await tester.pumpWidget(
        wrap(const MSMasterDetail(master: list, detail: item)),
      );

      expect(find.text('item'), findsOneWidget);
      expect(find.text('list'), findsNothing);
    });
  });

  group('from the breakpoint', () {
    testWidgets('shows the list and the item side by side', (tester) async {
      setWidth(tester, 1024);

      await tester.pumpWidget(
        wrap(const MSMasterDetail(master: list, detail: item)),
      );

      expect(find.text('list'), findsOneWidget);
      expect(find.text('item'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('item')).dx,
        greaterThan(tester.getTopLeft(find.text('list')).dx),
      );
    });

    testWidgets('the list column is 384 px and the detail takes the rest', (
      tester,
    ) async {
      setWidth(tester, 1440);

      await tester.pumpWidget(
        wrap(
          const MSMasterDetail(
            master: SizedBox(key: Key('list'), height: 10),
            detail: SizedBox(key: Key('item'), height: 10),
          ),
        ),
      );

      expect(tester.getSize(find.byKey(const Key('list'))).width, 384);
      // 1440 less the list column and the 24 px gap.
      expect(tester.getSize(find.byKey(const Key('item'))).width, 1032);
    });

    testWidgets('shows the placeholder while nothing is selected', (
      tester,
    ) async {
      setWidth(tester, 1440);

      await tester.pumpWidget(
        wrap(const MSMasterDetail(master: list, placeholder: empty)),
      );

      expect(find.text('list'), findsOneWidget);
      expect(find.text('pick one'), findsOneWidget);
    });

    testWidgets('a column override reaches the list column', (tester) async {
      setWidth(tester, 1440);

      await tester.pumpWidget(
        wrap(
          const MSMasterDetail(
            master: SizedBox(key: Key('list'), height: 10),
            masterClassName: 'w-80',
          ),
        ),
      );

      expect(tester.getSize(find.byKey(const Key('list'))).width, 320);
    });

    testWidgets('a lower breakpoint splits a narrower window', (tester) async {
      setWidth(tester, 800);

      await tester.pumpWidget(
        wrap(
          const MSMasterDetail(master: list, detail: item, breakpoint: 'md'),
        ),
      );

      expect(find.text('list'), findsOneWidget);
      expect(find.text('item'), findsOneWidget);
    });
  });

  group('side by side, focus', () {
    Widget column(String name, List<FocusNode> nodes) {
      return Column(
        children: [
          for (final FocusNode node in nodes)
            Focus(
              focusNode: node,
              child: SizedBox(width: 100, height: 40, child: Text(name)),
            ),
        ],
      );
    }

    testWidgets('Tab walks the whole list before the detail', (tester) async {
      setWidth(tester, 1440);
      final List<FocusNode> rows = [
        for (final String name in ['l1', 'l2', 'l3', 'd1', 'd2', 'd3'])
          FocusNode(debugLabel: name),
      ];
      addTearDown(() {
        for (final FocusNode node in rows) {
          node.dispose();
        }
      });

      await tester.pumpWidget(
        wrap(
          MSMasterDetail(
            master: column('list', rows.sublist(0, 3)),
            detail: column('item', rows.sublist(3)),
          ),
        ),
      );

      final List<String?> order = [];
      for (int i = 0; i < rows.length; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        order.add(FocusManager.instance.primaryFocus?.debugLabel);
      }

      expect(order, ['l1', 'l2', 'l3', 'd1', 'd2', 'd3']);

      // The arrows still cross from one column to the other.
      rows[1].requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(rows[4].hasPrimaryFocus, isTrue);
    });

    testWidgets('the columns keep the traversal policy around them', (
      tester,
    ) async {
      setWidth(tester, 1440);
      final FocusTraversalPolicy policy = WidgetOrderTraversalPolicy();

      await tester.pumpWidget(
        wrap(
          FocusTraversalGroup(
            policy: policy,
            child: const MSMasterDetail(master: list, detail: item),
          ),
        ),
      );

      for (final String text in ['list', 'item']) {
        expect(
          FocusTraversalGroup.of(tester.element(find.text(text))),
          same(policy),
        );
      }
    });
  });

  group('isSplit', () {
    testWidgets('answers what the widget does at each width', (tester) async {
      final List<bool> answers = <bool>[];

      for (final double width in const <double>[390, 1024]) {
        setWidth(tester, width);
        await tester.pumpWidget(
          wrap(
            Builder(
              builder: (BuildContext context) {
                answers.add(MSMasterDetail.isSplit(context));

                return const SizedBox.shrink();
              },
            ),
          ),
        );
      }

      expect(answers, <bool>[false, true]);
    });

    testWidgets('an unknown breakpoint fails loudly rather than never splits', (
      tester,
    ) async {
      setWidth(tester, 1440);

      await tester.pumpWidget(
        wrap(const MSMasterDetail(master: list, breakpoint: 'desktop')),
      );

      final Object? error = tester.takeException();
      expect(error, isA<StateError>());
      expect(
        (error as StateError).message,
        allOf(contains('MSMasterDetail.breakpoint'), contains('"desktop"')),
      );
    });
  });

  // A host may scroll a pane itself, or size the pair by its content: the
  // widget adds no scroll and no layout builder unless `scrollPanes` asks.
  group('by default', () {
    testWidgets(
      'a keyed detail sits in its column with no storage of its own',
      (tester) async {
        setWidth(tester, 1200);
        final PageStorageBucket outer = PageStorageBucket();

        await tester.pumpWidget(
          wrap(
            PageStorage(
              bucket: outer,
              child: const MSMasterDetail(
                master: list,
                detail: Text('item', key: Key('item')),
              ),
            ),
          ),
        );

        expect(PageStorage.of(tester.element(find.text('item'))), same(outer));
      },
    );

    for (final double width in const <double>[390, 1200]) {
      testWidgets('a scroll view as the list renders in a bounded height at '
          '$width', (tester) async {
        setWidth(tester, width);

        await tester.pumpWidget(
          MaterialApp(
            home: WindTheme(
              data: WindThemeData(),
              child: Scaffold(
                body: Column(
                  children: <Widget>[
                    Expanded(
                      child: MSMasterDetail(
                        master: ListView(
                          children: const <Widget>[Text('row 0')],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.text('row 0'), findsOneWidget);
        expect(find.byType(Scrollable), findsOneWidget);
      });

      testWidgets('renders under IntrinsicHeight at $width', (tester) async {
        setWidth(tester, width);

        await tester.pumpWidget(
          wrap(
            const IntrinsicHeight(
              child: MSMasterDetail(master: list, detail: item),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.text('item'), findsOneWidget);
      });
    }
  });

  group('given a bounded height', () {
    const Key masterKey = Key('master');
    const Key detailKey = Key('detail');

    // A bounded page, as `MSPageScaffold(scrollable: false)` hands one over.
    Widget bounded(Widget widget) {
      return MaterialApp(
        home: WindTheme(
          data: WindThemeData(),
          child: Scaffold(body: widget),
        ),
      );
    }

    // A column of rows far taller than the 900 px window, each focusable
    // unless [focusable] is false.
    Widget rows(Key key, String label, {bool focusable = true}) {
      return Column(
        key: key,
        children: <Widget>[
          for (int i = 0; i < 30; i++)
            Focus(
              canRequestFocus: focusable,
              skipTraversal: !focusable,
              child: SizedBox(height: 80, child: Text('$label $i')),
            ),
        ],
      );
    }

    ScrollPosition positionOf(WidgetTester tester, Key key) {
      return Scrollable.of(tester.element(find.byKey(key))).position;
    }

    testWidgets('each column scrolls on its own, side by side', (tester) async {
      setWidth(tester, 1440);

      await tester.pumpWidget(
        bounded(
          MSMasterDetail(
            scrollPanes: true,
            master: rows(masterKey, 'row'),
            detail: rows(detailKey, 'field'),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(
        positionOf(tester, masterKey),
        isNot(same(positionOf(tester, detailKey))),
      );

      await tester.drag(find.text('row 2'), const Offset(0, -400));
      await tester.pumpAndSettle();

      expect(positionOf(tester, masterKey).pixels, greaterThan(0));
      expect(positionOf(tester, detailKey).pixels, 0);

      await tester.drag(find.text('field 2'), const Offset(0, -300));
      await tester.pumpAndSettle();

      final double masterOffset = positionOf(tester, masterKey).pixels;
      expect(positionOf(tester, detailKey).pixels, greaterThan(0));

      await tester.drag(find.text('row 8'), const Offset(0, 200));
      await tester.pumpAndSettle();

      expect(positionOf(tester, masterKey).pixels, lessThan(masterOffset));
      expect(positionOf(tester, detailKey).pixels, greaterThan(0));
    });

    testWidgets('both columns fill the height they are given', (tester) async {
      setWidth(tester, 1440);

      await tester.pumpWidget(
        bounded(
          MSMasterDetail(
            scrollPanes: true,
            master: rows(masterKey, 'row'),
            detail: const SizedBox(key: detailKey, height: 10),
          ),
        ),
      );

      final double height = tester.getSize(find.byType(MSMasterDetail)).height;
      expect(height, 900);
      expect(
        tester
            .getSize(
              find.ancestor(
                of: find.byKey(masterKey),
                matching: find.byType(Scrollable),
              ),
            )
            .height,
        900,
      );
      expect(
        tester
            .getSize(
              find.ancestor(
                of: find.byKey(detailKey),
                matching: find.byType(Scrollable),
              ),
            )
            .height,
        900,
      );
    });

    testWidgets('a new selection keeps the list where it was', (tester) async {
      setWidth(tester, 1440);

      Widget page(String selected) {
        return bounded(
          MSMasterDetail(
            scrollPanes: true,
            master: rows(masterKey, 'row'),
            detail: Text(selected, key: detailKey),
          ),
        );
      }

      await tester.pumpWidget(page('first'));
      await tester.drag(find.text('row 2'), const Offset(0, -600));
      await tester.pumpAndSettle();
      final double offset = positionOf(tester, masterKey).pixels;
      expect(offset, greaterThan(0));

      await tester.pumpWidget(page('second'));

      expect(find.text('second'), findsOneWidget);
      expect(positionOf(tester, masterKey).pixels, offset);
    });

    group('a new selection side by side', () {
      Widget page(Widget detail, {Key? key}) {
        return bounded(
          MSMasterDetail(
            key: key,
            scrollPanes: true,
            master: rows(masterKey, 'row'),
            detail: detail,
          ),
        );
      }

      // Scrolls the list and then the detail, returning the list's offset.
      Future<double> scrollBoth(
        WidgetTester tester,
        Key detail,
        String label,
      ) async {
        await tester.drag(find.text('row 2'), const Offset(0, -600));
        await tester.pumpAndSettle();
        await tester.drag(find.text('$label 2'), const Offset(0, -400));
        await tester.pumpAndSettle();
        expect(positionOf(tester, detail).pixels, greaterThan(0));

        return positionOf(tester, masterKey).pixels;
      }

      testWidgets('opens a differently keyed detail at its top', (
        tester,
      ) async {
        setWidth(tester, 1440);
        const Key itemA = Key('item-a');
        const Key itemB = Key('item-b');

        await tester.pumpWidget(page(rows(itemA, 'a')));
        final double masterOffset = await scrollBoth(tester, itemA, 'a');
        expect(masterOffset, greaterThan(0));

        await tester.pumpWidget(page(rows(itemB, 'b')));

        expect(find.text('b 0'), findsOneWidget);
        expect(positionOf(tester, itemB).pixels, 0);
        expect(positionOf(tester, masterKey).pixels, masterOffset);
      });

      testWidgets('opens at its top under a PageStorageKey ancestor', (
        tester,
      ) async {
        setWidth(tester, 1440);
        const Key itemA = Key('item-a');
        const Key itemB = Key('item-b');
        const Key stored = PageStorageKey<String>('pane');

        await tester.pumpWidget(page(rows(itemA, 'a'), key: stored));
        final double masterOffset = await scrollBoth(tester, itemA, 'a');
        expect(positionOf(tester, itemA).pixels, 400);

        await tester.pumpWidget(page(rows(itemB, 'b'), key: stored));
        await tester.pumpAndSettle();

        expect(positionOf(tester, itemB).pixels, 0);
        expect(positionOf(tester, masterKey).pixels, masterOffset);
      });

      testWidgets('keeps the offset when the same item rebuilds', (
        tester,
      ) async {
        setWidth(tester, 1440);
        const Key itemA = Key('item-a');

        await tester.pumpWidget(page(rows(itemA, 'a')));
        await scrollBoth(tester, itemA, 'a');
        final double detailOffset = positionOf(tester, itemA).pixels;

        await tester.pumpWidget(page(rows(itemA, 'a')));

        expect(positionOf(tester, itemA).pixels, detailOffset);
      });

      testWidgets('keeps the offset for a detail that carries no key', (
        tester,
      ) async {
        setWidth(tester, 1440);

        Widget unkeyed(String label) {
          return page(
            Column(
              children: <Widget>[
                for (int i = 0; i < 30; i++)
                  SizedBox(height: 80, child: Text('$label $i')),
              ],
            ),
          );
        }

        await tester.pumpWidget(unkeyed('a'));
        await tester.drag(find.text('a 2'), const Offset(0, -400));
        await tester.pumpAndSettle();
        final Finder scrollable = find.descendant(
          of: find.byType(MSMasterDetail),
          matching: find.byType(Scrollable),
        );
        final double offset = tester
            .state<ScrollableState>(scrollable.last)
            .position
            .pixels;
        expect(offset, greaterThan(0));

        await tester.pumpWidget(unkeyed('b'));

        expect(
          tester.state<ScrollableState>(scrollable.last).position.pixels,
          offset,
        );
      });
    });

    testWidgets('Tab into a row below the fold scrolls the list only', (
      tester,
    ) async {
      setWidth(tester, 1440);

      // Only the list takes focus, so reading order walks it top to bottom.
      await tester.pumpWidget(
        bounded(
          MSMasterDetail(
            scrollPanes: true,
            master: rows(masterKey, 'row'),
            detail: rows(detailKey, 'field', focusable: false),
          ),
        ),
      );

      Focus.of(tester.element(find.text('row 0'))).requestFocus();
      await tester.pump();

      // Row 14 ends at 1200 px, past the 900 px window.
      for (int i = 0; i < 14; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(Focus.of(tester.element(find.text('row 14'))).hasFocus, isTrue);
      expect(positionOf(tester, masterKey).pixels, greaterThan(0));
      expect(positionOf(tester, detailKey).pixels, 0);
      expect(
        tester.getBottomLeft(find.text('row 14')).dy,
        lessThanOrEqualTo(900),
      );
    });

    testWidgets('below the breakpoint the one column scrolls as one', (
      tester,
    ) async {
      setWidth(tester, 390);

      await tester.pumpWidget(
        bounded(
          MSMasterDetail(
            scrollPanes: true,
            master: rows(masterKey, 'row'),
            detail: rows(detailKey, 'field'),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byKey(masterKey), findsNothing);
      expect(find.byType(Scrollable), findsOneWidget);

      await tester.drag(find.text('field 2'), const Offset(0, -400));
      await tester.pumpAndSettle();

      expect(positionOf(tester, detailKey).pixels, greaterThan(0));
    });

    testWidgets('below the breakpoint a selection opens at the top', (
      tester,
    ) async {
      setWidth(tester, 390);

      Widget page({required bool selected}) {
        return bounded(
          MSMasterDetail(
            scrollPanes: true,
            master: rows(masterKey, 'row'),
            detail: selected ? rows(detailKey, 'field') : null,
          ),
        );
      }

      await tester.pumpWidget(page(selected: false));
      await tester.drag(find.text('row 2'), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(positionOf(tester, masterKey).pixels, greaterThan(0));

      await tester.pumpWidget(page(selected: true));

      expect(positionOf(tester, detailKey).pixels, 0);
    });
  });

  testWidgets('inside a page scroll the columns add no scroll of their own', (
    tester,
  ) async {
    setWidth(tester, 1440);

    await tester.pumpWidget(
      wrap(const MSMasterDetail(scrollPanes: true, master: list, detail: item)),
    );

    expect(find.byType(Scrollable), findsOneWidget);
  });

  testWidgets('MasterDetail preview renders at both widths', (tester) async {
    for (final double width in const <double>[390, 1440]) {
      setWidth(tester, width);
      await tester.pumpWidget(wrap(const MasterDetailPreview()));
      expect(find.byType(MasterDetailPreview), findsOneWidget);
    }
  });
}
