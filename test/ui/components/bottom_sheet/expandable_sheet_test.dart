import 'dart:async' show unawaited;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:magic_starter/src/ui/components/bottom_sheet/bottom_sheet_panel.dart';
import 'package:material_ui/material_ui.dart' hide BottomSheet;

/// `MSBottomSheet.show(expandable: true)`: a sheet that rests at half of the
/// usable height or at all of it, driven here by real drags and flings.
void main() {
  const double topInset = 47;
  const double bottomInset = 34;

  late int blocked;
  late Object? result;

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
    blocked = 0;
    result = #unset;
  });

  void setScreen(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(
      top: topInset,
      bottom: bottomInset,
    );
    tester.view.viewPadding = const FakeViewPadding(
      top: topInset,
      bottom: bottomInset,
    );
    addTearDown(tester.view.reset);
  }

  void setKeyboard(WidgetTester tester, double height) {
    tester.view.viewInsets = FakeViewPadding(bottom: height);
  }

  Widget rows(int count) => Column(
    children: [
      for (int i = 0; i < count; i++) SizedBox(height: 50, child: Text('r$i')),
    ],
  );

  Future<void> open(
    WidgetTester tester, {
    Widget? body,
    bool scrollable = true,
    bool expandable = true,
    String? dialogBreakpoint,
    ValueNotifier<bool>? canDismiss,
  }) async {
    final themeData = WindThemeData(colors: {'primary': Colors.indigo});

    await tester.pumpWidget(
      WindTheme(
        data: themeData,
        child: MaterialApp(
          theme: themeData.toThemeData(),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await MSBottomSheet.show<String>(
                    context,
                    title: 'Filters',
                    body: body ?? rows(60),
                    scrollable: scrollable,
                    expandable: expandable,
                    dialogBreakpoint: dialogBreakpoint,
                    canDismiss: canDismiss,
                    onDismissBlocked: (_) => blocked++,
                    footerBuilder: (_) =>
                        const SizedBox(height: 40, child: Text('Apply')),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  final Finder panel = find.byType(MSBottomSheetPanel);

  double screenHeight(WidgetTester tester) => tester.view.physicalSize.height;

  double usable(WidgetTester tester) {
    final double keyboard = tester.view.viewInsets.bottom;

    return screenHeight(tester) -
        topInset -
        (keyboard > bottomInset ? keyboard : bottomInset);
  }

  /// What shows of the sheet above the keyboard or the screen's bottom edge.
  double sheetHeight(WidgetTester tester) =>
      screenHeight(tester) -
      tester.view.viewInsets.bottom -
      tester.getRect(panel).top;

  Matcher isHalf(WidgetTester tester) => closeTo(usable(tester) / 2, 0.5);

  Matcher isFull(WidgetTester tester) => closeTo(usable(tester), 0.5);

  /// A point on the drag handle, clear of its centre.
  Offset handle(WidgetTester tester) =>
      tester.getRect(panel).topCenter + const Offset(0, 14);

  Offset header(WidgetTester tester) => tester.getCenter(find.text('Filters'));

  Offset bodyPoint(WidgetTester tester) => Offset(
    tester.getRect(panel).center.dx,
    tester.getRect(find.text('Apply')).top - 60,
  );

  Future<void> dragFrom(WidgetTester tester, Offset from, double dy) async {
    // Slow enough that the release carries no fling.
    await tester.timedDragFrom(from, Offset(0, dy), const Duration(seconds: 4));
    await tester.pumpAndSettle();
  }

  Future<void> flingFrom(WidgetTester tester, Offset from, double dy) async {
    await tester.flingFrom(from, Offset(0, dy), 2500);
    await tester.pumpAndSettle();
  }

  Future<void> grow(WidgetTester tester) async {
    await flingFrom(tester, handle(tester), -100);
    expect(sheetHeight(tester), isFull(tester));
  }

  ScrollPosition bodyScroll(WidgetTester tester) =>
      Scrollable.of(tester.element(find.text('r0', skipOffstage: false)))
          .position;

  for (final size in const [Size(390, 844), Size(375, 667)]) {
    group('at ${size.width.toInt()}x${size.height.toInt()}', () {
      testWidgets('opens at half whatever the height of the body', (
        tester,
      ) async {
        setScreen(tester, size);

        await open(tester, body: const SizedBox(height: 10));
        expect(sheetHeight(tester), isHalf(tester));

        Navigator.of(tester.element(panel)).pop();
        await tester.pumpAndSettle();

        await open(tester);
        expect(sheetHeight(tester), isHalf(tester));
      });

      final Map<String, Offset Function(WidgetTester)> grips = {
        'the handle': handle,
        'the header': header,
        'the body': bodyPoint,
      };

      for (final grip in grips.entries) {
        testWidgets('${grip.key} follows the finger and settles on the nearer '
            'height', (tester) async {
          setScreen(tester, size);
          await open(tester);
          final double half = usable(tester) / 2;

          // 1. The sheet is where the finger is before the release.
          final TestGesture gesture = await tester.startGesture(
            grip.value(tester),
          );
          await gesture.moveBy(const Offset(0, -30));
          final double start = sheetHeight(tester);
          await gesture.moveBy(const Offset(0, -40));
          await tester.pump();
          expect(sheetHeight(tester), closeTo(start + 40, 0.5));
          await tester.pump(const Duration(seconds: 1));
          await gesture.up();
          await tester.pumpAndSettle();
          expect(sheetHeight(tester), isHalf(tester));

          // 2. Past the middle it goes up, short of it it goes back.
          await dragFrom(tester, grip.value(tester), -half * 0.7);
          expect(sheetHeight(tester), isFull(tester));

          await dragFrom(tester, grip.value(tester), half * 0.3);
          expect(sheetHeight(tester), isFull(tester));

          await dragFrom(tester, grip.value(tester), half * 0.7);
          expect(sheetHeight(tester), isHalf(tester));
        });

        testWidgets('a fling on ${grip.key} goes the way it was thrown', (
          tester,
        ) async {
          setScreen(tester, size);
          await open(tester);

          await flingFrom(tester, grip.value(tester), -50);
          expect(sheetHeight(tester), isFull(tester));

          await flingFrom(tester, grip.value(tester), 50);
          expect(sheetHeight(tester), isHalf(tester));

          await flingFrom(tester, grip.value(tester), 50);
          expect(panel, findsNothing);
          expect(result, isNull);
        });

        testWidgets('a drag down on ${grip.key} closes only from half and past '
            'the threshold', (tester) async {
          setScreen(tester, size);
          await open(tester);
          await grow(tester);
          final double half = usable(tester) / 2;

          // One long pull from full stops at half, however far it goes.
          await dragFrom(tester, grip.value(tester), half * 1.8);
          expect(sheetHeight(tester), isHalf(tester));

          await dragFrom(tester, grip.value(tester), half * 0.4);
          expect(sheetHeight(tester), isHalf(tester));

          await dragFrom(tester, grip.value(tester), half * 0.75);
          expect(panel, findsNothing);
          expect(result, isNull);
        });
      }

      testWidgets('one drag grows the sheet, then scrolls the body', (
        tester,
      ) async {
        setScreen(tester, size);
        await open(tester);
        final double half = usable(tester) / 2;

        final TestGesture gesture = await tester.startGesture(
          bodyPoint(tester),
        );
        await gesture.moveBy(const Offset(0, -30));
        await gesture.moveBy(Offset(0, -half / 2));
        await tester.pump();
        expect(bodyScroll(tester).pixels, 0);

        await gesture.moveBy(Offset(0, -half / 2 - 60));
        await tester.pump();
        expect(sheetHeight(tester), isFull(tester));
        expect(bodyScroll(tester).pixels, inInclusiveRange(50, 90));

        // Back down: the body first, then the sheet from the body's top.
        await gesture.moveBy(const Offset(0, 40));
        await tester.pump();
        expect(sheetHeight(tester), isFull(tester));
        await gesture.moveBy(const Offset(0, 100));
        await tester.pump();
        expect(bodyScroll(tester).pixels, 0);
        expect(sheetHeight(tester), lessThan(usable(tester) - 40));

        await tester.pump(const Duration(seconds: 1));
        await gesture.up();
        await tester.pumpAndSettle();
        expect(sheetHeight(tester), isFull(tester));
      });

      testWidgets('at full the body flings through its own content', (
        tester,
      ) async {
        setScreen(tester, size);
        await open(tester);
        await grow(tester);

        await flingFrom(tester, bodyPoint(tester), -200);
        expect(sheetHeight(tester), isFull(tester));
        expect(bodyScroll(tester).pixels, greaterThan(250));

        await flingFrom(tester, bodyPoint(tester), 100);
        expect(sheetHeight(tester), isFull(tester));
      });

      testWidgets('a body that owns its scrolling gets the current height', (
        tester,
      ) async {
        setScreen(tester, size);
        double? seen;
        final ScrollController list = ScrollController();
        addTearDown(list.dispose);

        await open(
          tester,
          scrollable: false,
          body: LayoutBuilder(
            builder: (context, constraints) {
              seen = constraints.maxHeight;

              return ListView(
                controller: list,
                children: [
                  for (int i = 0; i < 60; i++)
                    SizedBox(height: 50, child: Text('r$i')),
                ],
              );
            },
          ),
        );
        final double atHalf = seen!;

        // 1. Its list scrolls without moving the sheet.
        await dragFrom(tester, bodyPoint(tester), -120);
        expect(list.offset, greaterThan(80));
        expect(sheetHeight(tester), isHalf(tester));

        // 2. The handle and the header move the sheet, and the body follows.
        await flingFrom(tester, handle(tester), -60);
        expect(sheetHeight(tester), isFull(tester));
        expect(seen, closeTo(atHalf + usable(tester) / 2, 0.5));

        await flingFrom(tester, header(tester), 60);
        expect(sheetHeight(tester), isHalf(tester));
        expect(seen, closeTo(atHalf, 0.5));
      });

      testWidgets('the footer sits above the home indicator at both heights', (
        tester,
      ) async {
        setScreen(tester, size);
        await open(tester, body: const SizedBox(height: 10));
        final Finder footer = find.byKey(const Key('bottom_sheet_footer'));

        expect(tester.getRect(footer).bottom, size.height - bottomInset);
        await grow(tester);
        expect(tester.getRect(footer).bottom, size.height - bottomInset);
      });

      testWidgets('the keyboard grows the sheet and keeps the focused field '
          'and the footer above it', (tester) async {
        setScreen(tester, size);
        const double keyboard = 320;
        await open(
          tester,
          body: Column(
            children: [
              rows(3),
              const TextField(key: Key('field')),
              rows(20),
            ],
          ),
        );
        final Finder field = find.byKey(const Key('field'));
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        await tester.showKeyboard(field);
        expect(sheetHeight(tester), isHalf(tester));

        setKeyboard(tester, keyboard);
        await tester.pumpAndSettle();

        expect(sheetHeight(tester), isFull(tester));
        final double edge = size.height - keyboard;
        final Rect footer = tester.getRect(
          find.byKey(const Key('bottom_sheet_footer')),
        );
        expect(footer.bottom, lessThanOrEqualTo(edge));
        expect(tester.getRect(field).bottom, lessThanOrEqualTo(footer.top));
        expect(tester.getRect(field).top, greaterThanOrEqualTo(topInset));
        // Not under the header either, which is pinned again at full.
        expect(field.hitTestable(), findsOneWidget);

        // It stays grown once the keyboard is gone.
        setKeyboard(tester, 0);
        await tester.pumpAndSettle();
        expect(sheetHeight(tester), isFull(tester));
      });
    });
  }

  group('a body that scrolls itself and takes the sheet\'s controller', () {
    const Key listKey = Key('list');

    /// A view built below the sheet, so it can ask for the sheet's controller.
    Widget taking(Widget Function(ScrollController? controller) view) =>
        Builder(
          builder: (context) => view(MSBottomSheet.scrollControllerOf(context)),
        );

    /// A pinned row above a list that fills what is left of the body.
    Widget pinnedAbove(Widget list) => Column(
      children: [
        const SizedBox(height: 40, child: Text('Pinned')),
        Expanded(child: list),
      ],
    );

    Widget optedIn({Widget? child, bool reverse = false}) => pinnedAbove(
      taking(
        (controller) => SingleChildScrollView(
          key: listKey,
          controller: controller,
          reverse: reverse,
          child: child ?? rows(60),
        ),
      ),
    );

    Offset listPoint(WidgetTester tester) =>
        tester.getCenter(find.byKey(listKey));

    for (final size in const [Size(390, 844), Size(375, 667)]) {
      group('at ${size.width.toInt()}x${size.height.toInt()}', () {
        testWidgets('a drag up grows the sheet before the list scrolls, and a '
            'drag down at its top shrinks it', (tester) async {
          setScreen(tester, size);
          await open(tester, scrollable: false, body: optedIn());
          final double half = usable(tester) / 2;

          final TestGesture gesture = await tester.startGesture(
            listPoint(tester),
          );
          await gesture.moveBy(const Offset(0, -30));
          await gesture.moveBy(Offset(0, -half / 2));
          await tester.pump();
          expect(sheetHeight(tester), greaterThan(half * 1.4));
          expect(bodyScroll(tester).pixels, 0);

          await gesture.moveBy(Offset(0, -half / 2 - 60));
          await tester.pump();
          expect(sheetHeight(tester), isFull(tester));
          expect(bodyScroll(tester).pixels, inInclusiveRange(50, 90));
          await tester.pump(const Duration(seconds: 1));
          await gesture.up();
          await tester.pumpAndSettle();

          // A further drag scrolls the list and leaves the sheet alone.
          final double scrolled = bodyScroll(tester).pixels;
          await dragFrom(tester, listPoint(tester), -120);
          expect(sheetHeight(tester), isFull(tester));
          expect(bodyScroll(tester).pixels, greaterThan(scrolled + 80));

          // Back to the top, then on down to half.
          bodyScroll(tester).jumpTo(0);
          await tester.pump();
          await dragFrom(tester, listPoint(tester), half * 0.7);
          expect(sheetHeight(tester), isHalf(tester));
          expect(bodyScroll(tester).pixels, 0);
        });

        testWidgets('the pinned row stays in place while the list scrolls', (
          tester,
        ) async {
          setScreen(tester, size);
          await open(tester, scrollable: false, body: optedIn());
          await flingFrom(tester, listPoint(tester), -60);
          expect(sheetHeight(tester), isFull(tester));
          final Rect pinned = tester.getRect(find.text('Pinned'));

          await dragFrom(tester, listPoint(tester), -200);

          expect(bodyScroll(tester).pixels, greaterThan(150));
          expect(tester.getRect(find.text('Pinned')), pinned);
          expect(find.text('Pinned').hitTestable(), findsOneWidget);
        });
      });
    }

    testWidgets('the list keeps its offset while the sheet changes height', (
      tester,
    ) async {
      setScreen(tester, const Size(390, 844));
      await open(tester, scrollable: false, body: optedIn());
      await grow(tester);
      await dragFrom(tester, listPoint(tester), -200);
      final double scrolled = bodyScroll(tester).pixels;
      expect(scrolled, greaterThan(150));

      await flingFrom(tester, handle(tester), 60);
      expect(sheetHeight(tester), isHalf(tester));
      expect(bodyScroll(tester).pixels, scrolled);

      // A drag up on the scrolled list grows the sheet before it scrolls on.
      await dragFrom(tester, listPoint(tester), -usable(tester) * 0.35);
      expect(sheetHeight(tester), isFull(tester));
      expect(bodyScroll(tester).pixels, scrolled);
    });

    testWidgets('a list that fits still moves the sheet', (tester) async {
      setScreen(tester, const Size(390, 844));
      await open(
        tester,
        scrollable: false,
        body: optedIn(child: const SizedBox(height: 10)),
      );

      await flingFrom(tester, listPoint(tester), -60);
      expect(sheetHeight(tester), isFull(tester));

      await flingFrom(tester, listPoint(tester), 60);
      expect(sheetHeight(tester), isHalf(tester));
    });

    testWidgets(
      'two at once, as while one replaces the other, do not throw on a phone',
      (tester) async {
        const Key otherKey = Key('other');
        setScreen(tester, const Size(390, 844));
        await open(
          tester,
          scrollable: false,
          body: Column(
            children: [
              for (final key in [listKey, otherKey])
                Expanded(
                  child: taking(
                    (controller) => SingleChildScrollView(
                      key: key,
                      controller: controller,
                      child: Column(
                        children: [
                          for (int i = 0; i < 60; i++)
                            SizedBox(height: 50, child: Text('${key}_$i')),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
        ScrollPosition position(Key key) => tester
            .state<ScrollableState>(
              find.descendant(
                of: find.byKey(key),
                matching: find.byType(Scrollable),
              ),
            )
            .position;

        await flingFrom(tester, listPoint(tester), -60);
        expect(sheetHeight(tester), isFull(tester));
        await dragFrom(tester, tester.getCenter(find.byKey(otherKey)), -120);

        expect(tester.takeException(), isNull);
        expect(position(listKey).pixels, 0);
        expect(position(otherKey).pixels, greaterThan(80));
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );

    testWidgets('a horizontal one keeps its drags to itself', (tester) async {
      setScreen(tester, const Size(390, 844));
      await open(
        tester,
        scrollable: false,
        body: pinnedAbove(
          taking(
            (controller) => SingleChildScrollView(
              key: listKey,
              controller: controller,
              scrollDirection: Axis.horizontal,
              child: const SizedBox(width: 2000, height: 40, child: Text('r0')),
            ),
          ),
        ),
      );

      await tester.timedDragFrom(
        listPoint(tester),
        const Offset(-150, 0),
        const Duration(seconds: 1),
      );
      await tester.pumpAndSettle();

      expect(bodyScroll(tester).pixels, greaterThan(100));
      expect(sheetHeight(tester), isHalf(tester));
    });

    testWidgets('a wind scroll container takes it through scrollPrimary', (
      tester,
    ) async {
      setScreen(tester, const Size(390, 844));
      await open(
        tester,
        scrollable: false,
        body: pinnedAbove(
          taking((controller) {
            final Widget list = WDiv(
              key: listKey,
              className: 'w-full overflow-y-auto',
              scrollPrimary: true,
              child: rows(60),
            );

            return controller == null
                ? list
                : PrimaryScrollController(controller: controller, child: list);
          }),
        ),
      );

      await dragFrom(tester, listPoint(tester), -usable(tester) * 0.35);
      expect(sheetHeight(tester), isFull(tester));
      expect(bodyScroll(tester).pixels, 0);

      await dragFrom(tester, listPoint(tester), -120);
      expect(bodyScroll(tester).pixels, greaterThan(80));
    });

    testWidgets('a reversed list keeps its own drags', (tester) async {
      setScreen(tester, const Size(390, 844));
      await open(tester, scrollable: false, body: optedIn(reverse: true));

      await dragFrom(tester, listPoint(tester), -100);
      expect(sheetHeight(tester), isHalf(tester));

      await flingFrom(tester, listPoint(tester), -100);
      expect(sheetHeight(tester), isHalf(tester));

      // A finger going down is what scrolls a reversed list on.
      await dragFrom(tester, listPoint(tester), 120);
      expect(bodyScroll(tester).pixels, greaterThan(80));
      expect(sheetHeight(tester), isHalf(tester));

      // The handle still moves the sheet.
      await grow(tester);
    });

    for (final travel in const [0.3, 0.7]) {
      testWidgets('a list removed in mid-drag, ${(travel * 100).toInt()}% of '
          'the way up, settles the sheet', (tester) async {
        setScreen(tester, const Size(390, 844));
        final loading = ValueNotifier<bool>(false);
        addTearDown(loading.dispose);
        await open(
          tester,
          scrollable: false,
          body: ValueListenableBuilder<bool>(
            valueListenable: loading,
            builder: (context, busy, _) =>
                busy ? const Text('Loading') : optedIn(),
          ),
        );
        final double half = usable(tester) / 2;

        final TestGesture gesture = await tester.startGesture(
          listPoint(tester),
        );
        await gesture.moveBy(const Offset(0, -30));
        await gesture.moveBy(Offset(0, -half * travel));
        await tester.pump();
        loading.value = true;
        await tester.pumpAndSettle();

        final Matcher rest = travel < 0.5 ? isHalf(tester) : isFull(tester);
        expect(tester.takeException(), isNull);
        expect(sheetHeight(tester), rest);
        await gesture.up();
        await tester.pumpAndSettle();
        expect(sheetHeight(tester), rest);
      });
    }

    for (final change in const ['is reversed', 'gives the controller back']) {
      testWidgets('a list that $change in mid-drag settles the sheet', (
        tester,
      ) async {
        setScreen(tester, const Size(390, 844));
        final changed = ValueNotifier<bool>(false);
        addTearDown(changed.dispose);
        await open(
          tester,
          scrollable: false,
          body: pinnedAbove(
            taking(
              (controller) => ValueListenableBuilder<bool>(
                valueListenable: changed,
                builder: (context, isChanged, _) => SingleChildScrollView(
                  key: listKey,
                  controller: isChanged && change != 'is reversed'
                      ? null
                      : controller,
                  primary: false,
                  reverse: isChanged && change == 'is reversed',
                  child: rows(60),
                ),
              ),
            ),
          ),
        );
        final double half = usable(tester) / 2;

        final TestGesture gesture = await tester.startGesture(
          listPoint(tester),
        );
        await gesture.moveBy(const Offset(0, -30));
        await gesture.moveBy(Offset(0, -half * 0.3));
        await tester.pump();
        expect(sheetHeight(tester), greaterThan(half + 50));
        changed.value = true;
        await tester.pump();
        await gesture.moveBy(const Offset(0, -20));
        await tester.pumpAndSettle();
        expect(sheetHeight(tester), isHalf(tester));

        // The rest of the drag is the list's own.
        await gesture.moveBy(const Offset(0, -40));
        await gesture.up();
        await tester.pumpAndSettle();
        expect(sheetHeight(tester), isHalf(tester));
        expect(tester.takeException(), isNull);
      });
    }

    // Flutter builds a new position for new physics and hands it the drag.
    for (final startsLocked in [true, false]) {
      testWidgets('a list whose physics ${startsLocked ? 'unlock' : 'lock'} in '
          'mid-drag still settles the sheet', (tester) async {
        setScreen(tester, const Size(390, 844));
        final locked = ValueNotifier<bool>(startsLocked);
        addTearDown(locked.dispose);
        await open(
          tester,
          scrollable: false,
          body: pinnedAbove(
            taking(
              (controller) => ValueListenableBuilder<bool>(
                valueListenable: locked,
                builder: (context, isLocked, _) => SingleChildScrollView(
                  key: listKey,
                  controller: controller,
                  physics: isLocked
                      ? const NeverScrollableScrollPhysics()
                      : null,
                  child: rows(60),
                ),
              ),
            ),
          ),
        );
        final double half = usable(tester) / 2;
        final ScrollPosition before = bodyScroll(tester);

        final TestGesture gesture = await tester.startGesture(
          listPoint(tester),
        );
        await gesture.moveBy(const Offset(0, -30));
        await gesture.moveBy(Offset(0, -half * 0.3));
        await tester.pump();
        locked.value = !startsLocked;
        await tester.pump();
        expect(bodyScroll(tester), isNot(same(before)));
        await gesture.moveBy(Offset(0, -half * 0.4));
        await tester.pump(const Duration(seconds: 1));
        await gesture.up();
        await tester.pumpAndSettle();

        expect(sheetHeight(tester), isFull(tester));
      });
    }

    testWidgets('a sheet closed in mid-drag settles nothing', (tester) async {
      setScreen(tester, const Size(390, 844));
      await open(tester, scrollable: false, body: optedIn());

      final TestGesture gesture = await tester.startGesture(listPoint(tester));
      await gesture.moveBy(const Offset(0, -30));
      await gesture.moveBy(const Offset(0, -60));
      await tester.pump();
      Navigator.of(tester.element(panel)).pop();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(panel, findsNothing);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('Open'), findsOneWidget);
    });

    // A pop cancels live pointers first; a root swapped out does not.
    testWidgets('a sheet torn down with its app in mid-drag settles nothing', (
      tester,
    ) async {
      setScreen(tester, const Size(390, 844));
      await open(tester, scrollable: false, body: optedIn());

      final TestGesture gesture = await tester.startGesture(listPoint(tester));
      await gesture.moveBy(const Offset(0, -30));
      await gesture.moveBy(const Offset(0, -60));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      await gesture.up();
    });

    for (final guarded in [false, true]) {
      testWidgets('a sheet with one height keeps the controller, and a pull at '
          'the top ${guarded ? 'is held by the guard' : 'closes it'}', (
        tester,
      ) async {
        setScreen(tester, const Size(844, 390));
        await open(
          tester,
          scrollable: false,
          canDismiss: ValueNotifier<bool>(!guarded),
          body: taking(
            (controller) => SingleChildScrollView(
              key: listKey,
              controller: controller,
              child: rows(60),
            ),
          ),
        );
        expect(sheetHeight(tester), isFull(tester));

        await dragFrom(tester, listPoint(tester), -120);
        expect(bodyScroll(tester).pixels, greaterThan(80));
        expect(sheetHeight(tester), isFull(tester));

        bodyScroll(tester).jumpTo(0);
        await tester.pump();
        await dragFrom(tester, listPoint(tester), usable(tester) * 0.8);
        if (guarded) {
          expect(sheetHeight(tester), isFull(tester));
        } else {
          expect(panel, findsNothing);
        }
      });
    }

    final Map<String, ({bool expandable, bool scrollable, String? breakpoint})>
    without = {
      'a sheet that is not expandable': (
        expandable: false,
        scrollable: false,
        breakpoint: null,
      ),
      'a sheet that scrolls its body': (
        expandable: true,
        scrollable: true,
        breakpoint: null,
      ),
      'a dialog': (expandable: true, scrollable: false, breakpoint: 'sm'),
    };

    for (final entry in without.entries) {
      testWidgets('there is none in ${entry.key}', (tester) async {
        setScreen(tester, const Size(700, 900));
        Object? seen = #unread;
        await open(
          tester,
          expandable: entry.value.expandable,
          scrollable: entry.value.scrollable,
          dialogBreakpoint: entry.value.breakpoint,
          body: taking((controller) {
            seen = controller;

            return const SizedBox(height: 40);
          }),
        );

        expect(seen, isNull);
      });
    }

    final Map<String, Widget Function(Widget body)> nested = {
      'plain sheet': (body) => MSBottomSheet(scrollable: false, body: body),
      'dialog': (body) => MSDialog(scrollable: false, body: body),
    };

    for (final entry in nested.entries) {
      testWidgets('there is none in a ${entry.key} drawn inside the body', (
        tester,
      ) async {
        setScreen(tester, const Size(390, 844));
        Object? seen = #unread;
        await open(
          tester,
          scrollable: false,
          body: entry.value(
            taking((controller) {
              seen = controller;

              return const SizedBox(height: 40);
            }),
          ),
        );

        expect(seen, isNull);
      });
    }

    // Without semantics nothing else asks for the frame that settles it.
    testWidgets(
      'a list that gives the controller back under a still finger '
      'settles the sheet',
      semanticsEnabled: false,
      (tester) async {
        setScreen(tester, const Size(390, 844));
        final own = ValueNotifier<bool>(false);
        addTearDown(own.dispose);
        await open(
          tester,
          scrollable: false,
          body: pinnedAbove(
            taking(
              (controller) => ValueListenableBuilder<bool>(
                valueListenable: own,
                builder: (context, isOwn, _) => SingleChildScrollView(
                  key: listKey,
                  controller: isOwn ? null : controller,
                  primary: false,
                  child: rows(60),
                ),
              ),
            ),
          ),
        );

        final TestGesture gesture = await tester.startGesture(
          listPoint(tester),
        );
        await gesture.moveBy(const Offset(0, -30));
        await gesture.moveBy(const Offset(0, -80));
        await tester.pump();
        own.value = true;
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();

        expect(sheetHeight(tester), isHalf(tester));
      },
    );

    testWidgets('there is none outside a sheet, or in its footer', (
      tester,
    ) async {
      setScreen(tester, const Size(390, 844));
      Object? body;
      await open(
        tester,
        scrollable: false,
        body: taking((controller) {
          body = controller;

          return const SizedBox(height: 40);
        }),
      );

      expect(body, isA<ScrollController>());
      expect(
        MSBottomSheet.scrollControllerOf(tester.element(find.text('Apply'))),
        isNull,
      );
      expect(
        MSBottomSheet.scrollControllerOf(
          tester.element(find.text('Open', skipOffstage: false)),
        ),
        isNull,
      );
    });

    testWidgets('one that is not primary keeps its own drags', (tester) async {
      setScreen(tester, const Size(390, 844));
      await open(
        tester,
        scrollable: false,
        body: pinnedAbove(
          SingleChildScrollView(key: listKey, primary: false, child: rows(60)),
        ),
      );

      await dragFrom(tester, listPoint(tester), -120);

      expect(bodyScroll(tester).pixels, greaterThan(80));
      expect(sheetHeight(tester), isHalf(tester));
    }, variant: TargetPlatformVariant.mobile());

    testWidgets('one that names no primary keeps its own drags on a phone', (
      tester,
    ) async {
      setScreen(tester, const Size(390, 844));
      await open(
        tester,
        scrollable: false,
        body: pinnedAbove(SingleChildScrollView(key: listKey, child: rows(60))),
      );

      await dragFrom(tester, listPoint(tester), -120);

      expect(bodyScroll(tester).pixels, greaterThan(80));
      expect(sheetHeight(tester), isHalf(tester));
    }, variant: TargetPlatformVariant.mobile());
  });

  group('a body that scrolls itself and does not ask for the controller', () {
    testWidgets('a Scrollbar with no controller takes a drag', (tester) async {
      setScreen(tester, const Size(390, 844));
      await open(
        tester,
        scrollable: false,
        body: Scrollbar(child: ListView(children: [rows(60)])),
      );

      await dragFrom(tester, bodyPoint(tester), -120);

      expect(tester.takeException(), isNull);
      expect(bodyScroll(tester).pixels, greaterThan(80));
      expect(sheetHeight(tester), isHalf(tester));
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('Page Down right after opening scrolls its list', (
      tester,
    ) async {
      setScreen(tester, const Size(390, 844));
      await open(
        tester,
        scrollable: false,
        body: ListView(children: [rows(60)]),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
      await tester.pumpAndSettle();

      expect(bodyScroll(tester).pixels, greaterThan(0));
    }, variant: TargetPlatformVariant.mobile());

    testWidgets('a primary list keeps its own drags', (tester) async {
      setScreen(tester, const Size(390, 844));
      await open(
        tester,
        scrollable: false,
        body: SingleChildScrollView(primary: true, child: rows(60)),
      );

      await dragFrom(tester, bodyPoint(tester), -120);

      expect(bodyScroll(tester).pixels, greaterThan(80));
      expect(sheetHeight(tester), isHalf(tester));
    }, variant: TargetPlatformVariant.mobile());
  });

  testWidgets('a keyboard that belongs to the page below leaves it at half', (
    tester,
  ) async {
    setScreen(tester, const Size(390, 844));
    await open(tester);

    setKeyboard(tester, 300);
    await tester.pumpAndSettle();

    expect(sheetHeight(tester), isHalf(tester));
  });

  testWidgets('a field focused while the keyboard is already up grows it', (
    tester,
  ) async {
    setScreen(tester, const Size(375, 667));
    setKeyboard(tester, 300);

    await open(tester, body: const TextField(autofocus: true));

    expect(sheetHeight(tester), isFull(tester));
  });

  for (final reduceMotion in [false, true]) {
    testWidgets('the keyboard never squeezes a body that owns its scrolling'
        '${reduceMotion ? ', with reduced motion' : ''}', (tester) async {
      // Half of what this keyboard leaves is less than the handle, header and
      // footer together, so a sheet that dropped to it first would overflow.
      setScreen(tester, const Size(375, 667));
      if (reduceMotion) {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(reduceMotion: true);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
      }
      await open(
        tester,
        scrollable: false,
        body: const Align(alignment: Alignment.topCenter, child: TextField()),
      );
      final double height = sheetHeight(tester);
      await tester.showKeyboard(find.byType(TextField));

      setKeyboard(tester, 320);
      await tester.pump();
      expect(sheetHeight(tester), greaterThanOrEqualTo(height - 0.5));
      await tester.pumpAndSettle();

      expect(sheetHeight(tester), isFull(tester));
      expect(find.byType(TextField).hitTestable(), findsOneWidget);
    });
  }

  testWidgets('dragging back to half while typing is allowed', (tester) async {
    setScreen(tester, const Size(390, 844));
    await open(tester, body: const TextField(autofocus: true));
    setKeyboard(tester, 300);
    await tester.pumpAndSettle();
    expect(sheetHeight(tester), isFull(tester));

    await flingFrom(tester, handle(tester), 60);
    expect(sheetHeight(tester), isHalf(tester));

    await tester.enterText(find.byType(TextField), 'still typing');
    await tester.pumpAndSettle();
    expect(sheetHeight(tester), isHalf(tester));
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
  });

  testWidgets('below half the sheet follows the finger over the keyboard', (
    tester,
  ) async {
    setScreen(tester, const Size(390, 844));
    await open(tester);
    setKeyboard(tester, 320);
    await tester.pumpAndSettle();
    final double rest = sheetHeight(tester);

    final TestGesture gesture = await tester.startGesture(header(tester));
    await gesture.moveBy(const Offset(0, 30));
    await gesture.moveBy(const Offset(0, 10));
    await tester.pump();
    final double before = sheetHeight(tester);
    await gesture.moveBy(const Offset(0, 60));
    await tester.pump();

    expect(before, closeTo(rest - 10, 0.5));
    expect(before - sheetHeight(tester), closeTo(60, 0.5));
    await gesture.up();
    await tester.pumpAndSettle();
  });

  group('where half has no room for the footer', () {
    for (final bool scrollable in [true, false]) {
      testWidgets('a landscape phone rests at full only '
          '(scrollable: $scrollable)', (tester) async {
        setScreen(tester, const Size(844, 390));
        await open(tester, scrollable: scrollable, body: const SizedBox());

        expect(tester.takeException(), isNull);
        expect(sheetHeight(tester), isFull(tester));
        expect(find.bySemanticsLabel('Sheet handle'), findsNothing);

        await dragFrom(tester, header(tester), 60);
        expect(sheetHeight(tester), isFull(tester));
        await dragFrom(tester, header(tester), usable(tester) * 0.8);
        expect(panel, findsNothing);
      });
    }

    testWidgets('a turn to landscape and back keeps a height that fits', (
      tester,
    ) async {
      setScreen(tester, const Size(390, 844));
      await open(tester, scrollable: false, body: const SizedBox());
      expect(sheetHeight(tester), isHalf(tester));

      tester.view.physicalSize = const Size(844, 390);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(sheetHeight(tester), isFull(tester));

      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      await dragFrom(tester, header(tester), usable(tester) * 0.4);
      expect(sheetHeight(tester), isHalf(tester));
    });

    testWidgets('a small phone with the keyboard up does not go back to half', (
      tester,
    ) async {
      setScreen(tester, const Size(360, 640));
      await open(tester, scrollable: false, body: const TextField());
      await tester.tap(find.byType(TextField));
      setKeyboard(tester, 300);
      await tester.pumpAndSettle();

      await dragFrom(tester, header(tester), usable(tester) * 0.4);

      expect(tester.takeException(), isNull);
      expect(sheetHeight(tester), isFull(tester));
    });
  });

  testWidgets('a drag released while the sheet is leaving pops nothing else', (
    tester,
  ) async {
    setScreen(tester, const Size(390, 844));
    await open(tester);
    final NavigatorState navigator = tester.state(find.byType(Navigator));
    // The page the sheet is over, with one of its own below it.
    navigator.pop();
    await tester.pumpAndSettle();
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () => MSBottomSheet.show<void>(
                context,
                title: 'Filters',
                body: rows(60),
                expandable: true,
              ),
              child: const Text('Page B'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Page B'));
    await tester.pumpAndSettle();

    final TestGesture gesture = await tester.startGesture(header(tester));
    await gesture.moveBy(const Offset(0, 40));
    await tester.pump();
    await gesture.moveBy(Offset(0, usable(tester) * 0.4));
    await tester.pump();
    navigator.pop();
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(panel, findsNothing);
    expect(find.text('Page B'), findsOneWidget);
  });

  testWidgets('a drag interrupted by a jump still settles', (tester) async {
    setScreen(tester, const Size(390, 844));
    await open(tester);

    final TestGesture gesture = await tester.startGesture(bodyPoint(tester));
    await gesture.moveBy(const Offset(0, -30));
    await gesture.moveBy(const Offset(0, -60));
    await tester.pump();
    bodyScroll(tester).jumpTo(20);
    await tester.pumpAndSettle();
    expect(sheetHeight(tester), isHalf(tester));

    await gesture.up();
    await tester.pumpAndSettle();
    expect(sheetHeight(tester), isHalf(tester));
  });

  testWidgets('a bouncing body hands the drag over the same way', (
    tester,
  ) async {
    setScreen(tester, const Size(390, 844));
    await open(tester, canDismiss: ValueNotifier<bool>(false));

    await flingFrom(tester, bodyPoint(tester), -60);
    expect(sheetHeight(tester), isFull(tester));
    await dragFrom(tester, bodyPoint(tester), 700);
    expect(sheetHeight(tester), isHalf(tester));
    expect(bodyScroll(tester).pixels, 0);
    await flingFrom(tester, bodyPoint(tester), -60);
    expect(sheetHeight(tester), isFull(tester));
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('without expandable a drag up changes nothing', (tester) async {
    setScreen(tester, const Size(390, 844));
    await open(tester, expandable: false, body: const SizedBox(height: 60));
    final double height = sheetHeight(tester);

    await flingFrom(tester, handle(tester), -200);

    expect(sheetHeight(tester), height);
  });

  group('canDismiss', () {
    testWidgets('a refusing guard lets a drag resize the sheet, never close '
        'it', (tester) async {
      setScreen(tester, const Size(390, 844));
      await open(tester, canDismiss: ValueNotifier<bool>(false));

      for (final grip in [handle, header, bodyPoint]) {
        await flingFrom(tester, grip(tester), 300);
        expect(sheetHeight(tester), isHalf(tester));
        await dragFrom(tester, grip(tester), 350);
        expect(sheetHeight(tester), isHalf(tester));

        await flingFrom(tester, grip(tester), -60);
        expect(sheetHeight(tester), isFull(tester));
        await flingFrom(tester, grip(tester), 60);
        expect(sheetHeight(tester), isHalf(tester));
      }

      expect(result, #unset);
      expect(blocked, 0);
    });

    testWidgets('a scrim tap, Back and Escape are refused and reported', (
      tester,
    ) async {
      setScreen(tester, const Size(390, 844));
      await open(tester, canDismiss: ValueNotifier<bool>(false));

      await tester.tapAt(const Offset(8, 8));
      await tester.pumpAndSettle();
      expect(blocked, 1);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(blocked, 2);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(blocked, 3);

      expect(sheetHeight(tester), isHalf(tester));
      expect(result, #unset);
    });

    testWidgets('a guard that turns false while the sheet is open holds the '
        'next drag', (tester) async {
      setScreen(tester, const Size(390, 844));
      final canDismiss = ValueNotifier<bool>(true);
      await open(tester, canDismiss: canDismiss);

      canDismiss.value = false;
      await flingFrom(tester, handle(tester), 300);
      expect(sheetHeight(tester), isHalf(tester));

      canDismiss.value = true;
      await flingFrom(tester, handle(tester), 300);
      expect(panel, findsNothing);
      expect(result, isNull);
    });

    testWidgets('a pop the body refuses brings the sheet back to half', (
      tester,
    ) async {
      setScreen(tester, const Size(390, 844));
      await open(
        tester,
        body: const PopScope<Object?>(
          canPop: false,
          child: SizedBox(height: 40),
        ),
      );

      await dragFrom(tester, handle(tester), 320);

      expect(sheetHeight(tester), isHalf(tester));
      expect(result, #unset);
    });
  });

  group('accessibility', () {
    testWidgets('the handle says its state and a tap toggles the heights', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      setScreen(tester, const Size(390, 844));
      await open(tester);

      SemanticsNode node() =>
          tester.getSemantics(find.bySemanticsLabel('Sheet handle'));

      expect(
        node(),
        isSemantics(
          label: 'Sheet handle',
          isButton: true,
          hasExpandedState: true,
          isExpanded: false,
          hasTapAction: true,
          isFocusable: true,
        ),
      );
      expect(node().rect.height, greaterThanOrEqualTo(44));
      expect(node().rect.width, greaterThanOrEqualTo(44));

      tester.semantics.tap(find.semantics.byLabel('Sheet handle'));
      await tester.pumpAndSettle();
      expect(sheetHeight(tester), isFull(tester));
      expect(node(), isSemantics(hasExpandedState: true, isExpanded: true));

      tester.semantics.tap(find.semantics.byLabel('Sheet handle'));
      await tester.pumpAndSettle();
      expect(sheetHeight(tester), isHalf(tester));
      semantics.dispose();
    });

    // Android asks for 48 dp; elsewhere the handle keeps the 44 it had.
    for (final (TargetPlatform platform, double height) in [
      (TargetPlatform.android, 48),
      (TargetPlatform.iOS, 44),
    ]) {
      testWidgets('the handle is ${height.toInt()} high on ${platform.name}', (
        tester,
      ) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        setScreen(tester, const Size(390, 844));
        await open(tester);

        final Rect node = tester
            .getSemantics(find.bySemanticsLabel('Sheet handle'))
            .rect;
        expect(node.height, height);
        expect(node.width, greaterThanOrEqualTo(48));

        // A tap just inside the lower edge is still the handle's.
        final Rect button = tester.getRect(
          find.ancestor(
            of: find.byWidgetPredicate(
              (widget) =>
                  widget is Semantics &&
                  widget.properties.label == 'Sheet handle',
            ),
            matching: find.byType(MergeSemantics),
          ),
        );
        expect(button.height, height);
        await tester.tapAt(button.bottomCenter - const Offset(0, 2));
        await tester.pumpAndSettle();
        expect(sheetHeight(tester), isFull(tester));
        semantics.dispose();
      }, variant: TargetPlatformVariant.only(platform));
    }

    testWidgets('the label comes from the catalogue', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      Translator.instance.setLoader(_SheetCatalogue());
      await Translator.instance.setLocale(const Locale('tr'));
      addTearDown(Translator.reset);
      setScreen(tester, const Size(390, 844));

      await open(tester);

      expect(find.bySemanticsLabel('Tutamak'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('the keyboard reaches the handle and toggles it', (
      tester,
    ) async {
      setScreen(tester, const Size(390, 844));
      await open(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(sheetHeight(tester), isFull(tester));

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(sheetHeight(tester), isHalf(tester));
    });

    testWidgets('a screen reader scrolls the body at half', (tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      setScreen(tester, const Size(375, 667));
      await open(tester);

      tester.semantics.scrollUp();
      await tester.pumpAndSettle();

      expect(bodyScroll(tester).pixels, greaterThan(0));
      expect(sheetHeight(tester), isHalf(tester));
      semantics.dispose();
    });
  });

  testWidgets('a call presented as a dialog ignores expandable', (
    tester,
  ) async {
    setScreen(tester, const Size(1280, 900));
    await open(
      tester,
      dialogBreakpoint: 'lg',
      body: const SizedBox(height: 10),
    );
    expect(find.byType(MSDialog), findsOneWidget);
    expect(find.bySemanticsLabel('Sheet handle'), findsNothing);
    final double dialogHeight = tester.getSize(find.byType(MSDialog)).height;

    Navigator.of(tester.element(find.byType(MSDialog))).pop();
    await tester.pumpAndSettle();
    MagicStarter.useModalTheme(
      MagicStarter.manager.modalTheme.copyWith(
        presentation: MagicStarterModalPresentation.adaptive,
      ),
    );
    await open(tester, body: const SizedBox(height: 10));
    expect(find.byType(MSDialog), findsOneWidget);
    expect(tester.getSize(find.byType(MSDialog)).height, dialogHeight);
  });

  group('Reduce Motion', () {
    final Map<String, FakeAccessibilityFeatures> flags = {
      'disableAnimations': const FakeAccessibilityFeatures(
        disableAnimations: true,
      ),
      'reduceMotion': const FakeAccessibilityFeatures(reduceMotion: true),
    };

    for (final flag in flags.entries) {
      testWidgets('${flag.key} applies the snap at once', (tester) async {
        setScreen(tester, const Size(390, 844));
        await open(tester);
        tester.platformDispatcher.accessibilityFeaturesTestValue = flag.value;
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        await tester.pump();

        await tester.flingFrom(handle(tester), const Offset(0, -60), 2500);
        await tester.pump();

        expect(sheetHeight(tester), isFull(tester));
      });
    }

    testWidgets('without it the snap is animated', (tester) async {
      setScreen(tester, const Size(390, 844));
      await open(tester);

      await tester.flingFrom(handle(tester), const Offset(0, -60), 2500);
      await tester.pump();

      expect(sheetHeight(tester), lessThan(usable(tester) - 50));
      await tester.pumpAndSettle();
      expect(sheetHeight(tester), isFull(tester));
    });
  });
}

class _SheetCatalogue implements TranslationLoader {
  @override
  Future<Map<String, dynamic>> load(Locale locale) async => {
    'magic_starter.sheet.handle': 'Tutamak',
  };
}
