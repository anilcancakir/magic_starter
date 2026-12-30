import 'dart:ui' as ui show TextDirection;

import 'package:material_ui/material_ui.dart' hide BottomSheet;
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

void main() {
  setUp(() {
    MagicApp.reset();
    Magic.flush();
    Magic.singleton('magic_starter', () => MagicStarterManager());
    Magic.singleton('log', () => LogManager());
    Config.set('logging', {
      'default': 'console',
      'channels': {
        'console': {'driver': 'console', 'level': 'debug'},
      },
    });
    Config.set('wind.colors.primary', 'indigo');
  });

  Widget wrap(
    Widget widget, {
    ui.TextDirection direction = ui.TextDirection.ltr,
  }) {
    final themeData = WindThemeData(colors: {'primary': Colors.indigo});
    return WindTheme(
      data: themeData,
      child: MaterialApp(
        theme: themeData.toThemeData(),
        builder: (context, child) =>
            Directionality(textDirection: direction, child: child!),
        home: Scaffold(body: widget),
      ),
    );
  }

  void phone(WidgetTester tester, [Size size = const Size(400, 800)]) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  const Widget leading = SizedBox(key: Key('leading'), width: 36, height: 36);
  const Widget trailing = SizedBox(key: Key('trailing'), width: 96, height: 36);
  const Key leadingKey = Key('leading');
  const Key trailingKey = Key('trailing');

  group('MSBottomSheet header slots', () {
    testWidgets('centres the title on the sheet whatever the widths', (
      tester,
    ) async {
      phone(tester);

      await tester.pumpWidget(
        wrap(
          const MSBottomSheet(
            title: 'Title',
            leading: leading,
            trailing: trailing,
            body: Text('body'),
          ),
        ),
      );

      final Rect title = tester.getRect(find.text('Title'));
      expect(title.center.dx, moreOrLessEquals(200, epsilon: 0.5));
      expect(tester.getRect(find.byKey(leadingKey)).left, 24);
      expect(tester.getRect(find.byKey(trailingKey)).right, 376);
      expect(
        tester.getRect(find.byKey(leadingKey)).center.dy,
        moreOrLessEquals(title.center.dy, epsilon: 0.5),
      );
      expect(
        tester.getRect(find.byKey(trailingKey)).center.dy,
        moreOrLessEquals(title.center.dy, epsilon: 0.5),
      );
    });

    testWidgets('keeps a long title to one line between the buttons', (
      tester,
    ) async {
      phone(tester, const Size(320, 700));
      const String long = 'A very long sheet title that cannot possibly fit';

      await tester.pumpWidget(
        wrap(
          const MSBottomSheet(
            title: long,
            leading: leading,
            trailing: trailing,
            body: Text('body'),
          ),
        ),
      );

      final Rect title = tester.getRect(find.text(long));
      expect(title.center.dx, moreOrLessEquals(160, epsilon: 0.5));
      expect(
        title.left,
        greaterThanOrEqualTo(tester.getRect(find.byKey(leadingKey)).right),
      );
      expect(
        title.right,
        lessThanOrEqualTo(tester.getRect(find.byKey(trailingKey)).left),
      );
      expect(title.height, lessThan(36));
      expect(tester.takeException(), isNull);
    });

    testWidgets('takes one button alone', (tester) async {
      phone(tester);

      await tester.pumpWidget(
        wrap(
          const MSBottomSheet(
            title: 'Title',
            trailing: trailing,
            body: Text('body'),
          ),
        ),
      );

      expect(
        tester.getCenter(find.text('Title')).dx,
        moreOrLessEquals(200, epsilon: 0.5),
      );
      expect(tester.getRect(find.byKey(trailingKey)).right, 376);
    });

    testWidgets('draws the buttons without a title', (tester) async {
      phone(tester);

      await tester.pumpWidget(
        wrap(const MSBottomSheet(leading: leading, body: Text('body'))),
      );

      expect(tester.getRect(find.byKey(leadingKey)).left, 24);
    });

    testWidgets('puts the description under the row', (tester) async {
      phone(tester);

      await tester.pumpWidget(
        wrap(
          const MSBottomSheet(
            title: 'Title',
            description: 'About it',
            leading: leading,
            body: Text('body'),
          ),
        ),
      );

      final Rect description = tester.getRect(find.text('About it'));
      expect(
        description.top,
        greaterThanOrEqualTo(tester.getRect(find.byKey(leadingKey)).bottom),
      );
      expect(description.center.dx, moreOrLessEquals(200, epsilon: 0.5));
    });

    testWidgets('mirrors in a right to left language', (tester) async {
      phone(tester);

      await tester.pumpWidget(
        wrap(
          const MSBottomSheet(
            title: 'Title',
            leading: leading,
            trailing: trailing,
            body: Text('body'),
          ),
          direction: ui.TextDirection.rtl,
        ),
      );

      expect(tester.getRect(find.byKey(leadingKey)).right, 376);
      expect(tester.getRect(find.byKey(trailingKey)).left, 24);
    });

    testWidgets('follows a change of language while open', (tester) async {
      phone(tester);
      const Widget sheet = MSBottomSheet(
        title: 'Title',
        leading: leading,
        trailing: trailing,
        body: Text('body'),
      );

      await tester.pumpWidget(wrap(sheet));
      expect(tester.getRect(find.byKey(leadingKey)).left, 24);

      await tester.pumpWidget(wrap(sheet, direction: ui.TextDirection.rtl));
      expect(tester.getRect(find.byKey(leadingKey)).right, 376);
    });

    testWidgets('answers a dry layout with the size it takes', (tester) async {
      phone(tester);

      await tester.pumpWidget(
        wrap(
          const MSBottomSheet(
            title: 'Title',
            leading: leading,
            trailing: trailing,
            body: Text('body'),
          ),
        ),
      );

      final RenderBox row = tester.renderObject<RenderBox>(
        find
            .ancestor(
              of: find.byKey(leadingKey),
              matching: find.byWidgetPredicate(
                (widget) => widget is SlottedMultiChildRenderObjectWidget,
              ),
            )
            .first,
      );
      expect(row.getDryLayout(row.constraints), row.size);
    });

    testWidgets('MSDialog.show passes the slots on', (tester) async {
      phone(tester, const Size(1200, 800));

      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => MSDialog.show<void>(
                context,
                title: 'Title',
                leading: leading,
                trailing: trailing,
                body: const Text('body'),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.byKey(leadingKey), findsOneWidget);
      expect(find.byKey(trailingKey), findsOneWidget);
    });

    testWidgets('a button in the header takes its taps', (tester) async {
      phone(tester);
      int taps = 0;

      await tester.pumpWidget(
        wrap(
          MSBottomSheet(
            title: 'Title',
            trailing: WButton(onTap: () => taps++, child: const WText('Done')),
            body: const Text('body'),
          ),
        ),
      );
      await tester.tap(find.text('Done'));

      expect(taps, 1);
    });

    for (final bool expandable in [false, true]) {
      testWidgets('show(expandable: $expandable) passes the slots on', (
        tester,
      ) async {
        phone(tester);

        await tester.pumpWidget(
          wrap(
            Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => MSBottomSheet.show<void>(
                  context,
                  title: 'Title',
                  leading: leading,
                  trailing: trailing,
                  expandable: expandable,
                  body: const Text('body'),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        expect(find.byKey(leadingKey), findsOneWidget);
        expect(find.byKey(trailingKey), findsOneWidget);
        expect(
          tester.getCenter(find.text('Title')).dx,
          moreOrLessEquals(200, epsilon: 0.5),
        );
      });
    }

    for (final bool scrollable in [true, false]) {
      testWidgets('the dialog keeps the slots (scrollable: $scrollable)', (
        tester,
      ) async {
        phone(tester, const Size(1200, 800));

        await tester.pumpWidget(
          wrap(
            Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => MSBottomSheet.show<void>(
                  context,
                  title: 'Title',
                  leading: leading,
                  trailing: trailing,
                  dialogBreakpoint: 'lg',
                  scrollable: scrollable,
                  body: const Text('body'),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        expect(find.byType(MSDialog), findsOneWidget);
        expect(find.byKey(leadingKey), findsOneWidget);
        expect(find.byKey(trailingKey), findsOneWidget);
        expect(find.text('body'), findsOneWidget);
        expect(
          tester.getCenter(find.text('Title')).dx,
          moreOrLessEquals(600, epsilon: 0.5),
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the dialog keeps the header in place as the body scrolls', (
      tester,
    ) async {
      phone(tester, const Size(1200, 800));

      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => MSBottomSheet.show<void>(
                context,
                title: 'Title',
                leading: leading,
                trailing: trailing,
                dialogBreakpoint: 'lg',
                body: Column(
                  children: [
                    for (int i = 0; i < 40; i++)
                      SizedBox(height: 40, child: Text('row $i')),
                  ],
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      final Rect title = tester.getRect(find.text('Title'));
      final Rect button = tester.getRect(find.byKey(leadingKey));
      final double row = tester.getRect(find.text('row 5')).top;

      await tester.drag(find.text('row 5'), const Offset(0, -200));
      await tester.pumpAndSettle();

      expect(tester.getRect(find.text('row 5')).top, lessThan(row - 100));
      expect(tester.getRect(find.text('Title')), title);
      expect(tester.getRect(find.byKey(leadingKey)), button);
    });

    testWidgets('MSDialog drawn as a sheet keeps the slots', (tester) async {
      phone(tester);

      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                builder: (_) => const MSDialog(
                  title: 'Title',
                  leading: leading,
                  trailing: trailing,
                  body: Text('body'),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.byKey(leadingKey), findsOneWidget);
      expect(find.byKey(trailingKey), findsOneWidget);
    });

    testWidgets('a sheet without slots keeps its plain header', (tester) async {
      phone(tester);

      await tester.pumpWidget(
        wrap(const MSBottomSheet(title: 'Title', body: Text('body'))),
      );

      // Start aligned under the header padding, as before.
      expect(tester.getRect(find.text('Title')).left, 24);
    });
  });
}
