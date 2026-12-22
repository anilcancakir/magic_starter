import 'package:material_ui/material_ui.dart'
    hide DropdownMenu, DropdownMenuItem, DropdownMenuEntry;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

void main() {
  setUp(() {
    MagicApp.reset();
    Magic.flush();
    Magic.singleton('magic_starter', () => MagicStarterManager());
  });

  Widget wrap(Widget widget) {
    return MaterialApp(
      home: WindTheme(
        data: WindThemeData(),
        child: Scaffold(body: Center(child: widget)),
      ),
    );
  }

  group('DropdownMenu', () {
    testWidgets('renders trigger child', (tester) async {
      await tester.pumpWidget(
        wrap(
          MSDropdownMenu(
            items: const [MSDropdownMenuItem(label: 'Item 1')],
            child: const Text('open menu'),
          ),
        ),
      );

      expect(find.text('open menu'), findsOneWidget);
    });

    testWidgets('items are not visible when closed', (tester) async {
      await tester.pumpWidget(
        wrap(
          MSDropdownMenu(
            items: const [MSDropdownMenuItem(label: 'Hidden Item')],
            child: const Text('open menu'),
          ),
        ),
      );

      expect(find.text('Hidden Item'), findsNothing);
    });

    testWidgets('tapping trigger opens the menu items', (tester) async {
      await tester.pumpWidget(
        wrap(
          MSDropdownMenu(
            items: const [MSDropdownMenuItem(label: 'Visible Item')],
            child: const Text('open menu'),
          ),
        ),
      );

      await tester.tap(find.text('open menu'));
      await tester.pump();

      expect(find.text('Visible Item'), findsOneWidget);
    });

    testWidgets('tapping an item invokes onTap callback', (tester) async {
      bool tapped = false;

      await tester.pumpWidget(
        wrap(
          MSDropdownMenu(
            items: [
              MSDropdownMenuItem(label: 'Tap me', onTap: () => tapped = true),
            ],
            child: const Text('open menu'),
          ),
        ),
      );

      await tester.tap(find.text('open menu'));
      // Newer wind_kit lays the panel out in an ignored measuring frame first,
      // so a second frame is needed before the item takes taps.
      await tester.pump();
      await tester.pump();
      await tester.tap(find.text('Tap me'));
      await tester.pump();

      expect(tapped, isTrue);
    });

    testWidgets('DropdownMenuItem disabled label is rendered in menu', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          MSDropdownMenu(
            items: const [
              MSDropdownMenuItem(label: 'Normal'),
              MSDropdownMenuItem(label: 'Disabled', disabled: true),
            ],
            child: const Text('open menu'),
          ),
        ),
      );

      await tester.tap(find.text('open menu'));
      await tester.pump();

      // Both labels should be visible; the disabled item is rendered but
      // without a tap handler (no WAnchor wrapper).
      expect(find.text('Normal'), findsOneWidget);
      expect(find.text('Disabled'), findsOneWidget);
    });
  });

  // ---------------------------------------------------------------------------
  // DropdownMenuItem data class
  // ---------------------------------------------------------------------------

  test('DropdownMenuItem holds label, onTap, disabled', () {
    const item = MSDropdownMenuItem(label: 'Test', disabled: false);
    // Data-class field assertions use the type directly (not tester.widget).
    expect(item.label, 'Test');
    expect(item.disabled, isFalse);
    expect(item.onTap, isNull);
  });

  // Verify DropdownMenu is re-exported from index.dart
  test('DropdownMenu is re-exported from index.dart', () {
    expect(MSDropdownMenu, isNotNull);
  });

  // ---------------------------------------------------------------------------
  // Caller className append (WIND-1)
  // ---------------------------------------------------------------------------

  group('DropdownMenu className append', () {
    testWidgets('panel appends caller className onto the default', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          MSDropdownMenu(
            className: 'mt-10',
            items: const [MSDropdownMenuItem(label: 'Item 1')],
            child: const Text('open menu'),
          ),
        ),
      );
      final popover = tester.widget<WPopover>(find.byType(WPopover));
      expect(popover.className, contains('bg-surface'));
      expect(popover.className, contains('mt-10'));
    });

    testWidgets('item appends caller className onto the item default', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          MSDropdownMenu(
            items: const [
              MSDropdownMenuItem(label: 'Edit', className: 'mt-10'),
            ],
            child: const Text('open menu'),
          ),
        ),
      );
      await tester.tap(find.text('open menu'));
      await tester.pump();
      final itemDiv = tester
          .widgetList<WDiv>(find.byType(WDiv))
          .firstWhere((w) => w.className?.contains('mt-10') == true);
      expect(itemDiv.className, contains('px-4'));
    });

    testWidgets(
      'disabled item appends caller className onto the disabled default',
      (tester) async {
        await tester.pumpWidget(
          wrap(
            MSDropdownMenu(
              items: const [
                MSDropdownMenuItem(
                  label: 'Gone',
                  disabled: true,
                  className: 'mt-10',
                ),
              ],
              child: const Text('open menu'),
            ),
          ),
        );
        await tester.tap(find.text('open menu'));
        await tester.pump();
        final itemDiv = tester
            .widgetList<WDiv>(find.byType(WDiv))
            .firstWhere((w) => w.className?.contains('mt-10') == true);
        expect(itemDiv.className, contains('text-fg-disabled'));
      },
    );
  });

  group('DropdownMenu keyboard focus', () {
    /// A `bg-primary` no palette default paints, so the ring has to come from
    /// the theme and not from the recipe's fallback.
    final theme = WindThemeData(
      aliases: const {'bg-primary': 'bg-emerald-700'},
    );

    /// The ring is an outline wind paints in a foreground DecoratedBox, so the
    /// resolved colour is read off the border rather than the className string.
    Finder ringOutline() => find.byWidgetPredicate(
      (widget) =>
          widget is DecoratedBox &&
          widget.position == DecorationPosition.foreground &&
          widget.decoration is BoxDecoration &&
          (widget.decoration as BoxDecoration).border != null,
    );

    Future<void> openByKeyboard(
      WidgetTester tester, {
      String? firstClassName,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: WindTheme(
            data: theme,
            child: Scaffold(
              body: Center(
                child: MSDropdownMenu(
                  items: [
                    MSDropdownMenuItem(
                      label: 'Edit',
                      onTap: () {},
                      className: firstClassName,
                    ),
                    MSDropdownMenuItem(label: 'Delete', onTap: () {}),
                  ],
                  child: const Text('open menu'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
    }

    Future<BorderSide> tabToRing(WidgetTester tester, String label) async {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();

      expect(ringOutline(), findsOneWidget);
      expect(
        find.descendant(of: ringOutline(), matching: find.text(label)),
        findsOneWidget,
      );
      final decoration =
          tester.widget<DecoratedBox>(ringOutline()).decoration
              as BoxDecoration;

      return (decoration.border! as Border).top;
    }

    test('the row recipe carries an inset focus ring with its dark pair', () {
      final cls = dropdownMenuItemRecipe();
      expect(cls, contains('focus:ring-2'));
      expect(cls, contains('focus:ring-inset'));
      expect(cls, contains('focus:ring-primary-500'));
      expect(cls, contains('dark:focus:ring-primary-400'));
    });

    testWidgets('an open menu paints no ring before a row is focused', (
      tester,
    ) async {
      await openByKeyboard(tester);

      expect(find.text('Edit'), findsOneWidget);
      expect(ringOutline(), findsNothing);
    });

    testWidgets('Tab rings one row at a time, inside the clipped panel', (
      tester,
    ) async {
      await openByKeyboard(tester);

      for (final label in ['Edit', 'Delete']) {
        final side = await tabToRing(tester, label);

        expect(side.width, 2);
        expect(side.color, theme.getColor('emerald', 700));
        expect(side.strokeAlign, BorderSide.strokeAlignInside);
      }
    });

    testWidgets('a ring named in the item className wins', (tester) async {
      await openByKeyboard(
        tester,
        firstClassName: 'focus:ring-red-500 dark:focus:ring-red-400',
      );

      final side = await tabToRing(tester, 'Edit');

      expect(side.color, theme.getColor('red', 500));
    });
  });

  group('DropdownMenu long labels', () {
    const longLabel = 'A label far wider than the pinned menu panel';

    Future<void> openMenu(
      WidgetTester tester, {
      required List<MSDropdownMenuItem> items,
      String? className,
      double textScale = 1.0,
    }) async {
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: wrap(
            MSDropdownMenu(
              className: className,
              items: items,
              child: const Text('open menu'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open menu'));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('an active label wraps inside a pinned panel at 1.3x', (
      tester,
    ) async {
      await openMenu(
        tester,
        className: 'w-48',
        textScale: 1.3,
        items: const [
          MSDropdownMenuItem(
            label: longLabel,
            leading: SizedBox(width: 16, height: 16),
          ),
        ],
      );

      expect(tester.takeException(), isNull);
      final label = tester.getSize(find.text(longLabel));
      expect(label.width, lessThanOrEqualTo(192));
      expect(label.height, greaterThan(14 * 1.3 * 2));
    });

    testWidgets('a disabled label wraps inside a pinned panel', (tester) async {
      await openMenu(
        tester,
        className: 'w-48',
        items: const [
          MSDropdownMenuItem(
            label: longLabel,
            disabled: true,
            leading: SizedBox(width: 16, height: 16),
          ),
        ],
      );

      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.text(longLabel)).width,
        lessThanOrEqualTo(192),
      );
    });

    /// The width of the panel the row of [label] sits in.
    double panelWidth(WidgetTester tester, String label) => tester
        .getSize(
          find
              .ancestor(
                of: find.text(label),
                matching: find.byWidgetPredicate(
                  (w) =>
                      w is WDiv &&
                      (w.className?.contains('shadow-lg') ?? false),
                ),
              )
              .first,
        )
        .width;

    testWidgets('an unpinned panel holds 160 px inside its border', (
      tester,
    ) async {
      await openMenu(tester, items: const [MSDropdownMenuItem(label: 'Edit')]);

      expect(panelWidth(tester, 'Edit'), 160 + 2);
    });

    testWidgets('an unpinned panel is as wide as its longest label, and every '
        'row fills it', (tester) async {
      await openMenu(
        tester,
        items: [
          MSDropdownMenuItem(label: 'Edit', onTap: () {}),
          const MSDropdownMenuItem(label: 'Gone', disabled: true),
          MSDropdownMenuItem(label: longLabel, onTap: () {}),
        ],
      );

      final label = tester.getSize(find.text(longLabel)).width;
      final panel = panelWidth(tester, longLabel);
      expect(panel, moreOrLessEquals(label + 2 * 16 + 2, epsilon: 1));

      // The hover fill and the tap area reach both edges on a short row too.
      for (final String short in ['Edit', 'Gone']) {
        final row = find
            .ancestor(of: find.text(short), matching: find.byType(WDiv))
            .first;
        expect(tester.getSize(row).width, panel - 2, reason: short);
      }
    });

    testWidgets('an unpinned panel is never wider than the window', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await openMenu(
        tester,
        items: [MSDropdownMenuItem(label: longLabel, onTap: () {})],
      );

      expect(tester.takeException(), isNull);
      expect(panelWidth(tester, longLabel), lessThanOrEqualTo(320));
    });
  });
}
