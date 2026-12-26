import 'dart:ui' as ui;

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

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

  Widget top(Widget header) =>
      app(Align(alignment: Alignment.topCenter, child: header));

  MSPageHeader header({
    MSPageHeaderSize size = MSPageHeaderSize.regular,
    String title = 'Milk',
    String? subtitle,
    String? className,
    List<Widget>? actions,
  }) => MSPageHeader(
    title: title,
    subtitle: subtitle,
    size: size,
    className: className,
    actions: actions,
    backLabel: 'Stock',
    backFallback: '/stock',
    onBack: () => backs++,
  );

  void useBackClass(String className) {
    MagicStarter.manager.pageHeaderTheme = const MagicStarterPageHeaderTheme()
        .copyWith(backControlClassName: className);
  }

  Finder control() => find.byWidgetPredicate(
    (Widget w) => w is WAnchor && w.semanticLabel == 'Stock',
  );

  /// The 48 x 48 square on the drawn control, kept right of and below [edge].
  Rect areaOf(WidgetTester tester, {Finder? of}) {
    final Rect area = Rect.fromCenter(
      center: tester.getCenter(of ?? control()),
      width: 48,
      height: 48,
    );

    return area.shift(
      Offset(area.left < 0 ? -area.left : 0, area.top < 0 ? -area.top : 0),
    );
  }

  /// Taps just inside each corner of [area] and expects each to go back.
  Future<void> expectCornersGoBack(WidgetTester tester, Rect area) async {
    final Rect inner = area.deflate(0.5);
    for (final Offset corner in <Offset>[
      inner.topLeft,
      inner.topRight,
      inner.bottomLeft,
      inner.bottomRight,
    ]) {
      final int before = backs;
      await tester.tapAt(corner);
      await tester.pump();
      expect(backs, before + 1, reason: 'a tap at $corner of $area');
    }
  }

  // The rects the header had before the control took a larger area.
  const Map<(MSPageHeaderSize, String?), (Rect, Rect, Rect)> before = {
    (MSPageHeaderSize.regular, null): (
      Rect.fromLTRB(14, 14, 38, 38),
      Rect.fromLTRB(56, 9, 153, 43),
      Rect.fromLTRB(0, 0, 800, 53),
    ),
    (MSPageHeaderSize.regular, 'Dairy'): (
      Rect.fromLTRB(14, 25, 38, 49),
      Rect.fromLTRB(56, 8, 153, 42),
      Rect.fromLTRB(0, 0, 800, 75),
    ),
    (MSPageHeaderSize.large, null): (
      Rect.fromLTRB(14, 21.5, 38, 45.5),
      Rect.fromLTRB(56, 8, 201, 59),
      Rect.fromLTRB(0, 0, 800, 68),
    ),
    (MSPageHeaderSize.large, 'Dairy'): (
      Rect.fromLTRB(14, 33.5, 38, 57.5),
      Rect.fromLTRB(56, 8, 201, 59),
      Rect.fromLTRB(0, 0, 800, 92),
    ),
    (MSPageHeaderSize.compact, null): (
      Rect.fromLTRB(14, 10, 38, 34),
      Rect.fromLTRB(367.5, 10.5, 432.5, 33.5),
      Rect.fromLTRB(0, 0, 800, 45),
    ),
  };

  for (final MapEntry(key: (size, subtitle), value: rects) in before.entries) {
    final String name =
        '${size.name}${subtitle == null ? '' : ' with a subtitle'}';

    testWidgets('$name keeps the chevron, title and header where they were', (
      tester,
    ) async {
      await tester.pumpWidget(top(header(size: size, subtitle: subtitle)));

      expect(tester.getRect(find.byIcon(Icons.chevron_left)), rects.$1);
      expect(tester.getRect(find.text('Milk')), rects.$2);
      expect(tester.getRect(find.byType(MSPageHeader)), rects.$3);
    });

    testWidgets('$name goes back from each corner of 48 x 48', (tester) async {
      await tester.pumpWidget(top(header(size: size, subtitle: subtitle)));
      // A standalone compact bar is 45 px high with nothing below the header
      // to hand it a tap, so its area ends with it there.
      final Rect area = areaOf(tester).intersect(rects.$3);

      await expectCornersGoBack(tester, area);
    });

    testWidgets('$name is one button with the rect of the area', (
      tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(top(header(size: size, subtitle: subtitle)));

      final SemanticsNode node = tester.getSemantics(control());
      expect(node.label, 'Stock');
      expect(node.flagsCollection.isButton, isTrue);
      expect(node.rect.size.width, 48);
      // The compact bar's blur clips what it reports to the bar.
      expect(node.rect.size.height, size == MSPageHeaderSize.compact ? 45 : 48);
      expect(find.semantics.byLabel('Stock'), findsOne);
      handle.dispose();
    });
  }

  for (final (String name, bool scrollable, bool large) in [
    ('the scrolling scaffold', true, false),
    ('the large-title scaffold', true, true),
    ('the filling scaffold', false, false),
  ]) {
    testWidgets('$name goes back from each corner', (tester) async {
      await tester.pumpWidget(
        app(
          MSPageScaffold(
            title: 'Milk',
            scrollable: scrollable,
            largeTitle: large,
            backLabel: 'Stock',
            backFallback: '/stock',
            onBack: () => backs++,
            children: const [SizedBox(height: 40)],
          ),
        ),
      );

      await expectCornersGoBack(tester, areaOf(tester));
    });
  }

  testWidgets('the collapsed compact bar goes back from each corner, the two '
      'below the bar too', (tester) async {
    await tester.pumpWidget(
      app(
        MSPageScaffold(
          title: 'Milk',
          largeTitle: true,
          backLabel: 'Stock',
          backFallback: '/stock',
          onBack: () => backs++,
          children: const [SizedBox(height: 2000)],
        ),
      ),
    );
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -500),
    );
    await tester.pumpAndSettle();
    expect(find.byType(NavigationToolbar), findsOneWidget);

    final Rect area = areaOf(
      tester,
      of: find.descendant(
        of: find.byType(NavigationToolbar),
        matching: control(),
      ),
    );
    expect(area.bottom, 48);
    await expectCornersGoBack(tester, area);
  });

  testWidgets('a compact bar under a status bar holds the whole area', (
    tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(
      app(
        Builder(
          builder: (BuildContext context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(padding: const EdgeInsets.only(top: 47)),
            child: Align(
              alignment: Alignment.topCenter,
              child: header(size: MSPageHeaderSize.compact),
            ),
          ),
        ),
      ),
    );
    final Rect bar = tester.getRect(find.byType(MSPageHeader));
    final Rect area = Rect.fromLTWH(2, bar.bottom - 48, 48, 48);

    await expectCornersGoBack(tester, area);
    expect(tester.getSemantics(control()).rect.size, const Size(48, 48));
    handle.dispose();
  });

  testWidgets('a long title on a narrow phone stays where it was', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    const String title = 'A title far too long for one line of a small phone';

    await tester.pumpWidget(top(header(title: title)));

    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.text(title)).left, 56);
    expect(tester.getRect(find.text(title)).right, lessThanOrEqualTo(312));
  });

  testWidgets('a tap just outside the area does nothing', (tester) async {
    await tester.pumpWidget(top(header(subtitle: 'Dairy')));
    final Rect area = areaOf(tester);

    await tester.tapAt(area.centerRight + const Offset(1, 0));
    await tester.tapAt(area.bottomCenter + const Offset(0, 1));

    expect(backs, 0);
  });

  testWidgets('the title and an action beside the control lose no tap', (
    tester,
  ) async {
    var edits = 0;
    await tester.pumpWidget(
      top(
        header(
          actions: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => edits++,
              child: const SizedBox(width: 40, height: 40),
            ),
          ],
        ),
      ),
    );

    await tester.tapAt(
      tester.getRect(find.text('Milk')).centerLeft + const Offset(1, 0),
    );
    final Finder action = find.byType(GestureDetector).last;
    final Rect rect = tester.getRect(action);
    await tester.tapAt(rect.topLeft + const Offset(1, 1));

    expect(backs, 0);
    expect(edits, 1);
  });

  testWidgets('an action stacked right below the control loses no tap', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    useBackClass('flex items-center justify-center size-6');
    MagicStarter.manager.pageHeaderTheme = MagicStarter.pageHeaderTheme
        .copyWith(containerClassName: 'w-full flex flex-col items-start p-2');
    const Key action = Key('action');
    var edits = 0;
    await tester.pumpWidget(
      top(
        header(
          actions: [
            GestureDetector(
              key: action,
              behavior: HitTestBehavior.opaque,
              onTap: () => edits++,
              child: const SizedBox(width: 120, height: 40),
            ),
          ],
        ),
      ),
    );
    final Rect below = tester.getRect(find.byKey(action));

    await tester.tapAt(Offset(tester.getCenter(control()).dx, below.top + 0.5));

    expect(edits, 1);
    expect(backs, 0);
  });

  testWidgets('a container with a hover class still hands out the area', (
    tester,
  ) async {
    MagicStarter.manager.pageHeaderTheme = const MagicStarterPageHeaderTheme()
        .copyWith(
          containerClassName: 'w-full flex flex-row p-2 hover:bg-gray-100',
        );
    await tester.pumpWidget(top(header()));

    await expectCornersGoBack(tester, areaOf(tester));
  });

  testWidgets('a container that scrolls still hands out the area', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    MagicStarter.manager.pageHeaderTheme = const MagicStarterPageHeaderTheme()
        .copyWith(
          containerClassName: 'w-full flex flex-col gap-4 p-2 overflow-y-auto',
        );
    await tester.pumpWidget(
      top(header(actions: const [SizedBox(width: 120, height: 40)])),
    );

    await expectCornersGoBack(tester, areaOf(tester));
  });

  testWidgets('a control scrolled out of its container takes no tap', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    MagicStarter.manager.pageHeaderTheme = const MagicStarterPageHeaderTheme()
        .copyWith(
          containerClassName:
              'w-full flex flex-row items-center gap-4 p-2 overflow-x-auto',
        );
    await tester.pumpWidget(
      top(header(actions: const [SizedBox(width: 500, height: 40)])),
    );
    await tester.drag(find.text('Milk'), const Offset(-220, 0));
    await tester.pumpAndSettle();
    expect(tester.getRect(control()).right, lessThan(0));

    await tester.tapAt(Offset(10, tester.getCenter(control()).dy));

    expect(backs, 0);
  });

  testWidgets('the header keeps its state when the back control goes', (
    tester,
  ) async {
    final ValueNotifier<String?> label = ValueNotifier<String?>('Stock');
    addTearDown(label.dispose);
    await tester.pumpWidget(
      top(
        ValueListenableBuilder<String?>(
          valueListenable: label,
          builder: (BuildContext context, String? value, Widget? _) =>
              MSPageHeader(
                title: 'Milk',
                backLabel: value,
                backFallback: '/stock',
                actions: const [SizedBox(width: 120, child: TextField())],
              ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'hello');

    label.value = null;
    await tester.pump();

    expect(find.byIcon(Icons.chevron_left), findsNothing);
    expect(find.text('hello'), findsOneWidget);
  });

  testWidgets('a right-to-left header without side padding keeps 48 wide', (
    tester,
  ) async {
    await tester.pumpWidget(
      top(
        Directionality(
          textDirection: ui.TextDirection.rtl,
          child: header(className: 'px-0 lg:px-0'),
        ),
      ),
    );
    final Rect drawn = tester.getRect(control());
    expect(drawn.right, 800);

    await expectCornersGoBack(
      tester,
      Rect.fromLTWH(800 - 48, drawn.center.dy - 24, 48, 48),
    );
  });

  testWidgets('a header without top padding moves the area down', (
    tester,
  ) async {
    await tester.pumpWidget(top(header(className: 'pt-0 lg:pt-0')));
    final Rect area = areaOf(tester);

    expect(area.top, 0);
    await expectCornersGoBack(tester, area);
  });

  testWidgets('a smaller class of the host keeps its box and gets the area', (
    tester,
  ) async {
    useBackClass('flex items-center justify-center size-6');
    await tester.pumpWidget(top(header()));

    expect(tester.getSize(control()), const Size(24, 24));
    await expectCornersGoBack(tester, areaOf(tester));
  });

  testWidgets('a larger class of the host is its own area', (tester) async {
    useBackClass('flex items-center justify-center size-16');
    await tester.pumpWidget(top(header()));
    final Rect box = tester.getRect(control());

    expect(box.size, const Size(64, 64));
    await expectCornersGoBack(tester, box);
    await tester.tapAt(box.centerRight + const Offset(1, 0));
    expect(backs, 4);
  });

  testWidgets('a class that flexes the control still lays out', (tester) async {
    useBackClass('flex-1 flex items-center justify-center size-9');
    await tester.pumpWidget(top(header()));

    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(Icons.chevron_left));
    expect(backs, 1);
  });
}
