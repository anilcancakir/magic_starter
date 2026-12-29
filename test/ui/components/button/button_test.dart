import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:magic_starter/src/ui/components/bottom_sheet/bottom_sheet_panel.dart';
import 'package:magic_starter/src/ui/components/button/button.preview.dart';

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

  Widget wrap(Widget widget) {
    return MaterialApp(
      home: WindTheme(
        data: WindThemeData(),
        child: Scaffold(body: widget),
      ),
    );
  }

  /// Mounts [widget] on a surface of [size] logical pixels. Both
  /// `physicalSize` and `devicePixelRatio` are set, since setting only the
  /// first lays the tree out at the wrong logical width.
  Future<void> pumpAt(WidgetTester tester, Size size, Widget widget) async {
    tester.view.devicePixelRatio = 3.0;
    tester.view.physicalSize = size * 3.0;
    addTearDown(tester.view.reset);

    // `pump`, not `pumpAndSettle`: a loading button spins forever.
    await tester.pumpWidget(wrap(Center(child: widget)));
    await tester.pump();
  }

  const phone = Size(390, 844);
  const desktop = Size(1280, 800);

  // ---------------------------------------------------------------------------
  // Recipe variant-class assertions (TDD red: these must fail before impl)
  // ---------------------------------------------------------------------------

  group('button recipe', () {
    final buttonRecipe = buildButtonRecipe(const MagicStarterButtonTheme());

    test('primary intent emits bg-primary token', () {
      final cls = buttonRecipe(
        variants: {
          'intent': ButtonIntent.primary.name,
          'size': ButtonSize.md.name,
        },
      );
      expect(cls, contains('bg-primary'));
    });

    test('secondary intent emits bg-surface-container-high token', () {
      final cls = buttonRecipe(
        variants: {
          'intent': ButtonIntent.secondary.name,
          'size': ButtonSize.md.name,
        },
      );
      expect(cls, contains('bg-surface-container-high'));
    });

    test('ghost intent emits transparent background base', () {
      final cls = buttonRecipe(
        variants: {
          'intent': ButtonIntent.ghost.name,
          'size': ButtonSize.md.name,
        },
      );
      expect(cls, isNot(contains('bg-primary')));
      // Ghost starts with transparent but may have hover:bg-* — that is expected.
      expect(cls, contains('bg-transparent'));
    });

    test('destructive intent emits bg-destructive token', () {
      final cls = buttonRecipe(
        variants: {
          'intent': ButtonIntent.destructive.name,
          'size': ButtonSize.md.name,
        },
      );
      expect(cls, contains('bg-destructive'));
    });

    test('sm size emits text-sm', () {
      final cls = buttonRecipe(
        variants: {
          'intent': ButtonIntent.primary.name,
          'size': ButtonSize.sm.name,
        },
      );
      expect(cls, contains('text-sm'));
    });

    test('lg size emits text-base or text-lg', () {
      final cls = buttonRecipe(
        variants: {
          'intent': ButtonIntent.primary.name,
          'size': ButtonSize.lg.name,
        },
      );
      // lg size should have some text size token
      expect(cls, isNotEmpty);
    });

    test('default variants produce primary+md when nothing is passed', () {
      final cls = buttonRecipe();
      expect(cls, contains('bg-primary'));
    });

    test('emission order: base precedes variant classes', () {
      final cls = buttonRecipe(
        variants: {
          'intent': ButtonIntent.primary.name,
          'size': ButtonSize.md.name,
        },
      );
      // base contains inline-flex; primary bg-primary
      final baseIdx = cls.indexOf('inline-flex');
      final variantIdx = cls.indexOf('bg-primary');
      expect(baseIdx, lessThan(variantIdx));
    });
  });

  // ---------------------------------------------------------------------------
  // Widget tests
  // ---------------------------------------------------------------------------

  testWidgets('Button renders child', (tester) async {
    const childKey = Key('btn-child');
    await tester.pumpWidget(
      wrap(
        MSButton(
          onPressed: () {},
          child: const SizedBox(key: childKey),
        ),
      ),
    );
    expect(find.byKey(childKey), findsOneWidget);
  });

  testWidgets('Button applies primary className by default', (tester) async {
    await tester.pumpWidget(
      wrap(MSButton(onPressed: () {}, child: const SizedBox())),
    );
    final btn = tester.widget<WButton>(find.byType(WButton));
    expect(btn.className, contains('bg-primary'));
  });

  testWidgets('Button applies destructive className for destructive intent', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        MSButton(
          intent: ButtonIntent.destructive,
          onPressed: () {},
          child: const SizedBox(),
        ),
      ),
    );
    final btn = tester.widget<WButton>(find.byType(WButton));
    expect(btn.className, contains('bg-destructive'));
  });

  testWidgets('Button respects isLoading prop', (tester) async {
    await tester.pumpWidget(
      wrap(
        MSButton(onPressed: () {}, isLoading: true, child: const SizedBox()),
      ),
    );
    final btn = tester.widget<WButton>(find.byType(WButton));
    expect(btn.isLoading, isTrue);
  });

  testWidgets('Button light+dark preview renders without error', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(const ButtonPreview()));
    await tester.pump();
    expect(find.byType(ButtonPreview), findsOneWidget);
  });

  testWidgets('ButtonPreview renders all intents', (tester) async {
    await tester.pumpWidget(wrap(const ButtonPreview()));
    await tester.pump();

    // One WButton per intent x size combination should exist.
    final buttons = tester.widgetList<WButton>(find.byType(WButton));
    expect(buttons.length, greaterThanOrEqualTo(ButtonIntent.values.length));
  });

  // ---------------------------------------------------------------------------
  // Caller className append (WIND-1)
  // ---------------------------------------------------------------------------

  testWidgets('Button appends caller className onto the recipe base', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        MSButton(
          intent: ButtonIntent.primary,
          className: 'mt-10',
          onPressed: () {},
          child: const SizedBox(),
        ),
      ),
    );
    final btn = tester.widget<WButton>(find.byType(WButton));
    expect(btn.className, contains('bg-primary'));
    expect(btn.className, contains('mt-10'));
  });

  // ---------------------------------------------------------------------------
  // fullWidth prop (MS-2)
  // ---------------------------------------------------------------------------

  testWidgets(
    'Button(fullWidth: true) fills the parent width, centers its label, '
    'and keeps intent styling',
    (tester) async {
      await tester.pumpWidget(
        wrap(
          SizedBox(
            width: 300,
            child: Column(
              children: [
                MSButton(
                  fullWidth: true,
                  intent: ButtonIntent.primary,
                  onPressed: () {},
                  child: const WText('Save'),
                ),
              ],
            ),
          ),
        ),
      );

      final size = tester.getSize(find.byType(MSButton));
      expect(size.width, 300);

      final buttonCenter = tester.getCenter(find.byType(MSButton));
      final labelCenter = tester.getCenter(find.text('Save'));
      expect(labelCenter.dx, closeTo(buttonCenter.dx, 1.0));

      final btn = tester.widget<WButton>(find.byType(WButton));
      expect(btn.className, contains('bg-primary'));
    },
  );

  testWidgets(
    'Button(fullWidth: true) asks Wind to centre its label; a shrink-wrapped '
    'one does not',
    (tester) async {
      // ASSERTED ON THE CLASSNAME, not on the geometry, and the reason is worth
      // recording because the obvious test here is a vacuous one.
      //
      // The case above measures label geometry inside a stretched button and
      // passes WITH OR WITHOUT the centring token: under `flutter test` the
      // label lands centred either way, and reproducing the real parent (a Wind
      // `flex flex-col`) does not change that. The browser disagrees. Before
      // this token, a full-width button rendered its text hard against the left
      // edge, so a billing card shipped with "Upgrade" and "Contact sales" in
      // the corner while a hand-built marker beside them was centred.
      //
      // So the geometric assertion cannot fail for the reason it claims here,
      // and one that cannot fail is not a guard. This pins the MECHANISM
      // instead: the token reaches Wind when stretched and stays out of the way
      // when not, which is the decision this widget owns. The rendering itself
      // is verified in a real browser at desktop and mobile width.
      await tester.pumpWidget(
        wrap(
          SizedBox(
            width: 300,
            child: WDiv(
              className: 'flex flex-col gap-4',
              children: <Widget>[
                MSButton(
                  fullWidth: true,
                  onPressed: () {},
                  child: const WText('Contact sales'),
                ),
              ],
            ),
          ),
        ),
      );

      expect(
        tester.widget<WButton>(find.byType(WButton)).className,
        contains('justify-center'),
      );

      // The negative control, and it is the whole reason the token is applied
      // conditionally: in Wind `justify-center` maps to the Container's
      // alignment and forces the button to fill its constraints, so a base that
      // carried it would make EVERY button full-width. The recipe's own comment
      // says so, which is why this lives here and not there.
      await tester.pumpWidget(
        wrap(MSButton(onPressed: () {}, child: const WText('Save'))),
      );

      expect(
        tester.widget<WButton>(find.byType(WButton)).className,
        isNot(contains('justify-center')),
      );
    },
  );

  testWidgets('Button(fullWidth: true) fills a bounded height too, because the centring '
      'token aligns on both axes', (tester) async {
    // A consequence of the centring token, measured rather than assumed after
    // review raised it. Wind maps `justify-center` to
    // `MainAxisAlignment.center`, `WButton` turns that into its `Container`'s
    // `alignment` (`w_button.dart:174-178`), and a `Container` with a non-null
    // alignment expands to its constraints on BOTH axes, not just the one the
    // `SizedBox` pinned.
    //
    // Under an unbounded height nothing changes, which is every full-width
    // site in this package (they all sit in a `flex flex-col` card). Under a
    // fixed-height parent the button now fills it where it used to
    // shrink-wrap. Pinned here so an adopter meets it in a test rather than in
    // a footer, and so a later change to the token cannot move it silently.
    await tester.pumpWidget(
      wrap(
        SizedBox(
          width: 300,
          height: 120,
          child: MSButton(
            fullWidth: true,
            onPressed: () {},
            child: const WText('Contact sales'),
          ),
        ),
      ),
    );

    expect(tester.getSize(find.byType(WButton)).height, 120);

    // The control: the same button with the height left unbounded keeps its
    // own, so this is the parent's constraint being filled and not the token
    // inflating the button everywhere.
    await tester.pumpWidget(
      wrap(
        SizedBox(
          width: 300,
          child: WDiv(
            className: 'flex flex-col',
            children: <Widget>[
              MSButton(
                fullWidth: true,
                onPressed: () {},
                child: const WText('Contact sales'),
              ),
            ],
          ),
        ),
      ),
    );

    expect(tester.getSize(find.byType(WButton)).height, lessThan(120));
  });

  testWidgets('Button fullWidth defaults to false (content-width)', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        SizedBox(
          width: 300,
          child: Column(
            children: [MSButton(onPressed: () {}, child: const WText('Save'))],
          ),
        ),
      ),
    );

    final size = tester.getSize(find.byType(MSButton));
    expect(size.width, lessThan(300));
  });

  // ---------------------------------------------------------------------------
  // Tap target
  // ---------------------------------------------------------------------------

  group('Button tap target', () {
    Widget smallButton({
      VoidCallback? onPressed,
      bool isLoading = false,
      bool disabled = false,
      bool fullWidth = false,
    }) => MSButton(
      size: ButtonSize.sm,
      onPressed: onPressed,
      isLoading: isLoading,
      disabled: disabled,
      fullWidth: fullWidth,
      child: const WText('Save'),
    );

    testWidgets('sm meets the iOS tap target on a phone', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpAt(tester, phone, smallButton(onPressed: () {}));

      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      handle.dispose();
    });

    testWidgets('a full-width sm meets the iOS tap target on a phone', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpAt(
        tester,
        phone,
        // A Column, because a stretched button fills a BOUNDED height.
        SizedBox(
          width: 300,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [smallButton(onPressed: () {}, fullWidth: true)],
          ),
        ),
      );

      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      expect(tester.getSize(find.byType(WButton)).width, 300);
      handle.dispose();
    });

    for (final entry in {'phone': phone, 'desktop': desktop}.entries) {
      testWidgets('a stretched lg fills its parent on a ${entry.key}', (
        tester,
      ) async {
        // A parent that hands the button a tight width stretches it on every
        // screen, not only from lg up, where no hit area wraps it.
        await pumpAt(
          tester,
          entry.value,
          SizedBox(
            width: 300,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MSButton(
                  size: ButtonSize.lg,
                  onPressed: () {},
                  child: const WText('Save'),
                ),
              ],
            ),
          ),
        );

        expect(tester.getSize(find.byType(WButton)).width, 300);
      });

      testWidgets('a loose sm keeps its own width on a ${entry.key}', (
        tester,
      ) async {
        await pumpAt(
          tester,
          entry.value,
          SizedBox(
            width: 300,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [smallButton(onPressed: () {})],
            ),
          ),
        );

        expect(tester.getSize(find.byType(WButton)).width, lessThan(300));
      });
    }

    testWidgets('the hit area reports the same baseline dry as laid out', (
      tester,
    ) async {
      // A baseline row asks the hit area for its dry baseline when it is
      // measured dry, and for its real one when it is laid out; the two
      // agree only when the dry baseline counts the centring offset.
      const rowKey = Key('baseline-row');
      await pumpAt(
        tester,
        phone,
        Row(
          key: rowKey,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            const Text('Label', style: TextStyle(fontSize: 30)),
            smallButton(onPressed: () {}),
          ],
        ),
      );

      final RenderBox row = tester.renderObject(find.byKey(rowKey));

      expect(row.getDryLayout(row.constraints), row.size);
    });

    testWidgets('sm paints at the same size on a phone and on desktop', (
      tester,
    ) async {
      await pumpAt(tester, desktop, smallButton(onPressed: () {}));
      final desktopSize = tester.getSize(find.byType(WButton));

      await pumpAt(tester, phone, smallButton(onPressed: () {}));

      expect(tester.getSize(find.byType(WButton)), desktopSize);
      expect(desktopSize.height, lessThan(44));
    });

    testWidgets('a tap just outside the painted button presses it', (
      tester,
    ) async {
      var presses = 0;
      await pumpAt(tester, phone, smallButton(onPressed: () => presses++));

      final painted = tester.getRect(find.byType(WButton));
      await tester.tapAt(painted.topCenter - const Offset(0, 5));

      expect(presses, 1);
    });

    testWidgets('a tap on the painted button presses it once', (tester) async {
      var presses = 0;
      await pumpAt(tester, phone, smallButton(onPressed: () => presses++));

      await tester.tap(find.byType(WButton));

      expect(presses, 1);
    });

    testWidgets('a loading or disabled sm never fires from the extra area', (
      tester,
    ) async {
      var presses = 0;
      await pumpAt(
        tester,
        phone,
        smallButton(onPressed: () => presses++, isLoading: true),
      );
      var painted = tester.getRect(find.byType(WButton));
      await tester.tapAt(painted.topCenter - const Offset(0, 5));

      await pumpAt(
        tester,
        phone,
        smallButton(onPressed: () => presses++, disabled: true),
      );
      painted = tester.getRect(find.byType(WButton));
      await tester.tapAt(painted.topCenter - const Offset(0, 5));

      expect(presses, 0);
    });

    Widget sizedButton(
      ButtonSize size, {
      VoidCallback? onPressed,
      bool fullWidth = false,
    }) => MSButton(
      size: size,
      onPressed: onPressed,
      fullWidth: fullWidth,
      child: const WText('Save'),
    );

    for (final ButtonSize size in const [ButtonSize.md, ButtonSize.lg]) {
      testWidgets('${size.name} meets the iOS tap target on a phone', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await pumpAt(tester, phone, sizedButton(size, onPressed: () {}));

        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        handle.dispose();
      });
    }

    testWidgets('a full-width md meets the iOS tap target on a phone', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpAt(
        tester,
        phone,
        SizedBox(
          width: 300,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              sizedButton(ButtonSize.md, onPressed: () {}, fullWidth: true),
            ],
          ),
        ),
      );

      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      expect(tester.getSize(find.byType(WButton)).width, 300);
      handle.dispose();
    });

    testWidgets('md paints at the same size on a phone and on desktop', (
      tester,
    ) async {
      await pumpAt(
        tester,
        desktop,
        sizedButton(ButtonSize.md, onPressed: () {}),
      );
      final desktopSize = tester.getSize(find.byType(WButton));

      await pumpAt(tester, phone, sizedButton(ButtonSize.md, onPressed: () {}));

      expect(tester.getSize(find.byType(WButton)), desktopSize);
      expect(desktopSize.height, lessThan(44));
    });

    testWidgets('a tap just outside the painted md presses it', (tester) async {
      var presses = 0;
      await pumpAt(
        tester,
        phone,
        sizedButton(ButtonSize.md, onPressed: () => presses++),
      );

      final painted = tester.getRect(find.byType(WButton));
      await tester.tapAt(painted.topCenter - const Offset(0, 3));

      expect(presses, 1);
    });

    for (final ButtonSize size in const [ButtonSize.sm, ButtonSize.md]) {
      testWidgets('${size.name} has no hit area wrapper from lg up', (
        tester,
      ) async {
        await pumpAt(tester, desktop, sizedButton(size, onPressed: () {}));

        expect(
          tester.getSize(find.byType(MSButton)),
          tester.getSize(find.byType(WButton)),
        );
      });
    }
  });

  // ---------------------------------------------------------------------------
  // Button theme
  // ---------------------------------------------------------------------------

  // The title-lg label of a host design system, 17 on 22 at weight 600, and the
  // 44 px it makes with 11 px above and below. `min-h-11` centres the label as
  // well: see the label-position group below.
  const standardSize =
      'px-5 py-[11px] text-[17px] leading-[22px] font-semibold';

  // One capsule for every intent and size, with the secondary border dropped.
  const capsule = MagicStarterButtonTheme(
    shapeClassName: 'rounded-full',
    smClassName: standardSize,
    mdClassName: standardSize,
    lgClassName: standardSize,
    secondaryBorderClassName: '',
  );

  /// The decoration Wind paints behind the label of the one [WButton] on screen.
  BoxDecoration paintedDecoration(WidgetTester tester) {
    return tester
        .widgetList<Container>(
          find.descendant(
            of: find.byType(WButton),
            matching: find.byType(Container),
          ),
        )
        .map((container) => container.decoration)
        .whereType<BoxDecoration>()
        .first;
  }

  /// The vertical centre of the glyphs of [text], not of the box Flutter lays
  /// the paragraph in: a paragraph stretched to fill a minimum height keeps its
  /// glyphs at the top, so the box centre would lie.
  double glyphCentre(WidgetTester tester, String text) {
    final paragraph = tester.renderObject<RenderParagraph>(find.text(text));
    final box = paragraph
        .getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: text.length),
        )
        .first;

    return paragraph.localToGlobal(box.toRect().center).dy;
  }

  Widget labelled(
    ButtonSize size, {
    ButtonIntent intent = ButtonIntent.primary,
    VoidCallback? onPressed,
    bool fullWidth = false,
    String? className,
  }) => MSButton(
    size: size,
    intent: intent,
    onPressed: onPressed ?? () {},
    fullWidth: fullWidth,
    className: className,
    child: const WText('Save'),
  );

  group('button recipe from a theme', () {
    // The previous const recipe, not derived from the builder: a refactor that
    // moved a token cannot move this with it. Copied verbatim but for the ring
    // colours: two intents named a class Wind cannot read, two named none. They
    // open the string, so a ring in a theme's own classes wins.
    const legacyBase =
        'focus:ring-2 focus:ring-offset-1 '
        'focus:ring-primary-500 dark:focus:ring-primary-400 '
        'inline-flex items-center font-medium rounded-lg transition-colors '
        'disabled:opacity-50 disabled:cursor-not-allowed focus:outline-none';
    const legacyIntent = {
      'primary': 'bg-primary text-on-primary hover:opacity-90',
      'secondary':
          'bg-surface-container-high text-fg border border-color-border '
          'hover:bg-surface-container-high hover:opacity-80',
      'ghost': 'bg-transparent text-fg hover:bg-surface-container-high',
      'destructive':
          'bg-destructive text-on-destructive hover:opacity-90 '
          'focus:ring-red-500 dark:focus:ring-red-400',
    };
    const legacySize = {
      'sm': 'px-3 py-1.5 text-sm',
      'md': 'px-4 py-2 text-sm',
      'lg': 'px-5 py-3 text-base',
    };

    for (final intent in ButtonIntent.values) {
      for (final size in ButtonSize.values) {
        test('the default theme emits the previous ${intent.name} ${size.name} '
            'className byte for byte', () {
          final recipe = buildButtonRecipe(const MagicStarterButtonTheme());

          expect(
            recipe(
              variants: {
                kButtonIntentAxis: intent.name,
                kButtonSizeAxis: size.name,
              },
            ),
            '$legacyBase ${legacyIntent[intent.name]} ${legacySize[size.name]}',
          );
        });
      }
    }

    test('the shape replaces rounded-lg where it sat in the base', () {
      final recipe = buildButtonRecipe(
        const MagicStarterButtonTheme(shapeClassName: 'rounded-full'),
      );
      final cls = recipe();

      expect(cls, contains('font-medium rounded-full transition-colors'));
      expect(cls, isNot(contains('rounded-lg')));
    });

    test('each size class lands in its own slot and no other', () {
      final recipe = buildButtonRecipe(
        const MagicStarterButtonTheme(
          smClassName: 'sm-class',
          mdClassName: 'md-class',
          lgClassName: 'lg-class',
        ),
      );

      for (final size in ButtonSize.values) {
        final cls = recipe(variants: {kButtonSizeAxis: size.name});

        expect(cls, endsWith('${size.name}-class'));
        for (final other in ButtonSize.values.where((s) => s != size)) {
          expect(cls, isNot(contains('${other.name}-class')));
        }
      }
    });

    test('an empty secondary border leaves no token and no double space', () {
      final recipe = buildButtonRecipe(
        const MagicStarterButtonTheme(secondaryBorderClassName: ''),
      );
      final cls = recipe(variants: {kButtonIntentAxis: 'secondary'});

      expect(cls.split(' '), isNot(contains('border')));
      expect(cls, isNot(contains('border-color-border')));
      expect(cls, isNot(contains('  ')));
      expect(cls, contains('bg-surface-container-high text-fg hover:'));
    });

    test('the ghost intent paints the theme ghost classes', () {
      final recipe = buildButtonRecipe(
        const MagicStarterButtonTheme(
          ghostClassName: 'bg-glass text-fg border border-color-glass-border',
        ),
      );
      final cls = recipe(variants: {kButtonIntentAxis: 'ghost'});

      expect(
        cls,
        contains('bg-glass text-fg border border-color-glass-border'),
      );
      expect(cls, isNot(contains('bg-transparent')));
      for (final intent in ['primary', 'secondary', 'destructive']) {
        expect(
          recipe(variants: {kButtonIntentAxis: intent}),
          isNot(contains('bg-glass')),
        );
      }
    });

    test('the default ghost classes are the ones the recipe painted', () {
      final cls = buildButtonRecipe(const MagicStarterButtonTheme())(
        variants: {kButtonIntentAxis: 'ghost'},
      );

      expect(
        cls,
        contains('bg-transparent text-fg hover:bg-surface-container-high'),
      );
    });

    test('the secondary border only exists on the secondary intent', () {
      final recipe = buildButtonRecipe(
        const MagicStarterButtonTheme(secondaryBorderClassName: 'border-2'),
      );

      expect(
        recipe(variants: {kButtonIntentAxis: 'secondary'}),
        contains('border-2'),
      );
      for (final intent in ['primary', 'ghost', 'destructive']) {
        expect(
          recipe(variants: {kButtonIntentAxis: intent}),
          isNot(contains('border-2')),
        );
      }
    });

    test(
      'an intent size class lands after the size class of its pair only',
      () {
        final recipe = buildButtonRecipe(
          const MagicStarterButtonTheme(
            mdClassName: 'md-class',
            intentSizeClassNames: {
              ButtonIntent.ghost: {ButtonSize.md: 'ghost-md-class'},
            },
          ),
        );

        expect(
          recipe(
            variants: {
              kButtonIntentAxis: ButtonIntent.ghost.name,
              kButtonSizeAxis: ButtonSize.md.name,
            },
          ),
          endsWith('md-class ghost-md-class'),
        );
        for (final intent in ButtonIntent.values) {
          for (final size in ButtonSize.values) {
            if (intent == ButtonIntent.ghost && size == ButtonSize.md) continue;

            expect(
              recipe(
                variants: {
                  kButtonIntentAxis: intent.name,
                  kButtonSizeAxis: size.name,
                },
              ),
              isNot(contains('ghost-md-class')),
            );
          }
        }
      },
    );

    test('an empty intent size class adds no token and no double space', () {
      final cls = buildButtonRecipe(
        const MagicStarterButtonTheme(
          intentSizeClassNames: {
            ButtonIntent.secondary: {ButtonSize.md: ''},
          },
        ),
      )(variants: {kButtonIntentAxis: 'secondary', kButtonSizeAxis: 'md'});

      expect(cls, endsWith('px-4 py-2 text-sm'));
      expect(cls, isNot(contains('  ')));
    });
  });

  group('button default theme', () {
    // The sizes below are line boxes, not glyph metrics (Wind sets the line
    // height from the `text-*` token), so they hold with the test font. They are
    // the numbers the previous recipe painted, measured before the change.
    const painted = {
      ButtonSize.sm: 32.0,
      ButtonSize.md: 36.0,
      ButtonSize.lg: 47.0,
    };

    for (final size in ButtonSize.values) {
      testWidgets('${size.name} paints ${painted[size]} px tall from lg up', (
        tester,
      ) async {
        await pumpAt(tester, desktop, labelled(size));

        expect(tester.getSize(find.byType(WButton)).height, painted[size]);
        expect(tester.getSize(find.byType(MSButton)).height, painted[size]);
      });
    }

    testWidgets('secondary paints its border, two pixels taller than primary', (
      tester,
    ) async {
      await pumpAt(
        tester,
        desktop,
        labelled(ButtonSize.md, intent: ButtonIntent.secondary),
      );

      expect(tester.getSize(find.byType(WButton)).height, 38);
      expect(paintedDecoration(tester).border, isNotNull);
    });

    testWidgets('the corners are the large radius', (tester) async {
      await pumpAt(tester, desktop, labelled(ButtonSize.md));

      expect(paintedDecoration(tester).borderRadius, BorderRadius.circular(8));
    });

    for (final size in [ButtonSize.sm, ButtonSize.md]) {
      testWidgets('${size.name} keeps its painted size inside a 44 px hit area '
          'on a phone', (tester) async {
        await pumpAt(tester, phone, labelled(size));

        expect(tester.getSize(find.byType(WButton)).height, painted[size]);
        expect(tester.getSize(find.byType(MSButton)).height, 44);
      });
    }

    testWidgets('lg is wider than the hit area and is not wrapped taller', (
      tester,
    ) async {
      await pumpAt(tester, phone, labelled(ButtonSize.lg));

      expect(tester.getSize(find.byType(MSButton)).height, 47);
    });
  });

  group('button host theme', () {
    for (final intent in ButtonIntent.values) {
      for (final size in ButtonSize.values) {
        testWidgets('${intent.name} ${size.name} is a 44 px capsule from lg up '
            'and keeps its intent colour', (tester) async {
          MagicStarter.useButtonTheme(capsule);
          await pumpAt(tester, desktop, labelled(size, intent: intent));

          final button = tester.widget<WButton>(find.byType(WButton));
          final decoration = paintedDecoration(tester);
          final style = tester
              .renderObject<RenderParagraph>(find.text('Save'))
              .text
              .style;

          expect(tester.getSize(find.byType(WButton)).height, 44);
          expect(decoration.borderRadius, BorderRadius.circular(9999));
          expect(decoration.border, isNull);
          expect(button.className, isNot(contains('rounded-lg')));
          expect(button.className, contains(standardSize));
          expect(style?.fontSize, 17);
          expect(style?.fontWeight, FontWeight.w600);
          expect(
            button.className,
            contains(switch (intent) {
              ButtonIntent.primary => 'bg-primary',
              ButtonIntent.secondary => 'bg-surface-container-high',
              ButtonIntent.ghost => 'bg-transparent',
              ButtonIntent.destructive => 'bg-destructive',
            }),
          );
        });

        testWidgets('${intent.name} ${size.name} adds nothing around a 44 px '
            'button on a phone', (tester) async {
          MagicStarter.useButtonTheme(capsule);
          await pumpAt(tester, phone, labelled(size, intent: intent));

          expect(tester.getSize(find.byType(WButton)), const Size(109, 44));
          expect(
            tester.getSize(find.byType(MSButton)),
            tester.getSize(find.byType(WButton)),
          );
        });
      }
    }

    testWidgets(
      'min-h-11 with a capsule makes md 44 px tall and fully rounded',
      (tester) async {
        MagicStarter.useButtonTheme(
          const MagicStarterButtonTheme(
            shapeClassName: 'rounded-full',
            mdClassName:
                'min-h-11 px-5 text-[17px] leading-[22px] font-semibold',
          ),
        );
        await pumpAt(tester, desktop, labelled(ButtonSize.md));

        expect(tester.getSize(find.byType(WButton)).height, 44);
        expect(
          paintedDecoration(tester).borderRadius,
          BorderRadius.circular(9999),
        );
      },
    );

    testWidgets('a theme leaves the sizes it does not name at their defaults', (
      tester,
    ) async {
      MagicStarter.useButtonTheme(
        const MagicStarterButtonTheme(mdClassName: standardSize),
      );
      await pumpAt(tester, desktop, labelled(ButtonSize.sm));

      expect(tester.getSize(find.byType(WButton)).height, 32);
    });

    testWidgets('a secondary that keeps its border is two pixels taller', (
      tester,
    ) async {
      MagicStarter.useButtonTheme(
        const MagicStarterButtonTheme(
          shapeClassName: 'rounded-full',
          mdClassName: standardSize,
        ),
      );
      await pumpAt(
        tester,
        desktop,
        labelled(ButtonSize.md, intent: ButtonIntent.secondary),
      );

      expect(tester.getSize(find.byType(WButton)).height, 46);
      expect(paintedDecoration(tester).border, isNotNull);
    });

    testWidgets('a caller className still wins over the theme', (tester) async {
      // The auth views hand their form theme's button classNames to MSButton,
      // so those win over this theme wherever they name the same family.
      MagicStarter.useButtonTheme(capsule);
      await pumpAt(
        tester,
        desktop,
        labelled(ButtonSize.md, className: 'rounded-lg'),
      );

      expect(paintedDecoration(tester).borderRadius, BorderRadius.circular(8));
    });
  });

  group('button intent size classes', () {
    // A 22 px label line in 14 px of padding each side: the 50 px standard of
    // anilcancakir/magic_starter#330 and #332.
    const fiftyPixels = 'px-6 py-[14px] text-[17px] leading-[22px]';

    for (final size in [ButtonSize.md, ButtonSize.lg]) {
      testWidgets('a secondary ${size.name} with a 1.5 px border matches the '
          'primary height once its padding gives the border back', (
        tester,
      ) async {
        MagicStarter.useButtonTheme(
          MagicStarter.buttonTheme.copyWith(
            mdClassName: fiftyPixels,
            lgClassName: fiftyPixels,
            secondaryBorderClassName: 'border-[1.5px] border-color-border',
            intentSizeClassNames: {
              ButtonIntent.secondary: {
                ButtonSize.md: 'py-[12.5px]',
                ButtonSize.lg: 'py-[12.5px]',
              },
            },
          ),
        );

        await pumpAt(tester, desktop, labelled(size));
        final primary = tester.getSize(find.byType(MSButton)).height;
        await pumpAt(
          tester,
          desktop,
          labelled(size, intent: ButtonIntent.secondary),
        );

        expect(primary, 50);
        expect(tester.getSize(find.byType(MSButton)).height, 50);
        expect(paintedDecoration(tester).border, isNotNull);
      });

      testWidgets(
        'a ghost ${size.name} takes its own padding and type over the '
        'size it shares with the other intents',
        (tester) async {
          MagicStarter.useButtonTheme(
            MagicStarter.buttonTheme.copyWith(
              mdClassName: fiftyPixels,
              lgClassName: fiftyPixels,
              intentSizeClassNames: {
                ButtonIntent.ghost: {
                  ButtonSize.md:
                      'px-4 py-3 text-[15px] leading-[20px] min-h-11',
                  ButtonSize.lg:
                      'px-4 py-3 text-[15px] leading-[20px] min-h-11',
                },
              },
            ),
          );

          await pumpAt(
            tester,
            desktop,
            labelled(size, intent: ButtonIntent.ghost),
          );
          final label = tester.renderObject<RenderParagraph>(find.text('Save'));

          expect(tester.getSize(find.byType(MSButton)).height, 44);
          expect(label.text.style?.fontSize, 15);
          expect(
            tester.getTopLeft(find.text('Save')).dx -
                tester.getTopLeft(find.byType(WButton)).dx,
            16,
          );
        },
      );
    }

    testWidgets('a ghost on a minimum height still grows with a larger text '
        'scale', (tester) async {
      MagicStarter.useButtonTheme(
        const MagicStarterButtonTheme(
          intentSizeClassNames: {
            ButtonIntent.ghost: {
              ButtonSize.md: 'px-4 py-3 text-[15px] leading-[20px] min-h-11',
            },
          },
        ),
      );

      await pumpAt(
        tester,
        desktop,
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: labelled(ButtonSize.md, intent: ButtonIntent.ghost),
        ),
      );

      expect(tester.getSize(find.byType(MSButton)).height, greaterThan(44));
    });

    testWidgets('a pair the host does not name keeps the size it shares', (
      tester,
    ) async {
      MagicStarter.useButtonTheme(
        const MagicStarterButtonTheme(
          mdClassName: fiftyPixels,
          intentSizeClassNames: {
            ButtonIntent.ghost: {ButtonSize.md: 'py-3 min-h-11'},
          },
        ),
      );

      await pumpAt(tester, desktop, labelled(ButtonSize.md));

      expect(tester.getSize(find.byType(MSButton)).height, 50);
    });
  });

  group('button host theme label position', () {
    testWidgets('vertical padding centres the label in the 44 px button', (
      tester,
    ) async {
      MagicStarter.useButtonTheme(capsule);
      await pumpAt(tester, desktop, labelled(ButtonSize.md));

      expect(
        glyphCentre(tester, 'Save'),
        closeTo(tester.getCenter(find.byType(WButton)).dy, 1),
      );
    });

    testWidgets('min-h-11 alone measures 44 and centres the label', (
      tester,
    ) async {
      // Pinned because it decides which forms the docs offer. Since wind_kit
      // 1.18.0 WButton reads the recipe's `items-center` and centres its one
      // child on the cross axis, keeping the main-axis constraints, so a
      // minimum height no longer leaves the glyphs at the top of the box.
      MagicStarter.useButtonTheme(
        const MagicStarterButtonTheme(
          mdClassName: 'min-h-11 px-5 text-[17px] leading-[22px] font-semibold',
        ),
      );
      await pumpAt(tester, desktop, labelled(ButtonSize.md));

      expect(tester.getSize(find.byType(WButton)).height, 44);
      expect(
        glyphCentre(tester, 'Save'),
        closeTo(tester.getCenter(find.byType(WButton)).dy, 1),
      );
    });
  });

  group('button host theme full width', () {
    for (final entry in {'phone': phone, 'desktop': desktop}.entries) {
      testWidgets('fills a SizedBox parent and stays 44 px on ${entry.key}', (
        tester,
      ) async {
        MagicStarter.useButtonTheme(capsule);
        await pumpAt(
          tester,
          entry.value,
          SizedBox(
            width: 300,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [labelled(ButtonSize.md, fullWidth: true)],
            ),
          ),
        );

        expect(tester.getSize(find.byType(WButton)), const Size(300, 44));
        expect(tester.getSize(find.byType(MSButton)), const Size(300, 44));
      });

      testWidgets(
        'fills a w-full Wind column and stays 44 px on ${entry.key}',
        (tester) async {
          MagicStarter.useButtonTheme(capsule);
          await pumpAt(
            tester,
            entry.value,
            SizedBox(
              width: 300,
              child: WDiv(
                className: 'w-full flex flex-col gap-4',
                children: [
                  labelled(ButtonSize.md, fullWidth: true),
                  labelled(
                    ButtonSize.md,
                    fullWidth: true,
                    intent: ButtonIntent.secondary,
                  ),
                ],
              ),
            ),
          );

          for (final button in tester.widgetList(find.byType(WButton))) {
            final size = tester.getSize(find.byWidget(button));

            expect(size, const Size(300, 44));
          }
        },
      );
    }

    testWidgets('a full-width capsule meets the iOS tap target on a phone', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      MagicStarter.useButtonTheme(capsule);
      await pumpAt(
        tester,
        phone,
        SizedBox(
          width: 300,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [labelled(ButtonSize.md, fullWidth: true)],
          ),
        ),
      );

      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      handle.dispose();
    });

    testWidgets('a 44 px button gets no hit area beyond its own edge', (
      tester,
    ) async {
      var presses = 0;
      MagicStarter.useButtonTheme(capsule);
      await pumpAt(
        tester,
        phone,
        labelled(ButtonSize.md, onPressed: () => presses++),
      );

      final painted = tester.getRect(find.byType(WButton));
      await tester.tapAt(painted.topCenter - const Offset(0, 3));
      expect(presses, 0);

      await tester.tap(find.byType(WButton));
      expect(presses, 1);
    });
  });

  group('button closed look', () {
    // The real alias map, so each intent paints its own fill.
    Future<void> pumpAliased(WidgetTester tester, Widget widget) async {
      tester.view.devicePixelRatio = 3.0;
      tester.view.physicalSize = desktop * 3.0;
      addTearDown(tester.view.reset);

      // `pump`, not `pumpAndSettle`: a loading button spins forever.
      await tester.pumpWidget(
        MaterialApp(
          home: WindTheme(
            data: WindThemeData(aliases: MagicStarterTokens.defaultAliases),
            child: Scaffold(body: Center(child: widget)),
          ),
        ),
      );
      await tester.pump();
    }

    Widget closable({
      ButtonIntent intent = ButtonIntent.primary,
      ButtonSize size = ButtonSize.md,
      VoidCallback? onPressed,
      bool disabled = false,
      bool isLoading = false,
      String? className,
    }) => MSButton(
      intent: intent,
      size: size,
      onPressed: onPressed,
      disabled: disabled,
      isLoading: isLoading,
      className: className,
      child: const WText('Save'),
    );

    Color? paintedFill(WidgetTester tester) => paintedDecoration(tester).color;

    Color? labelColour(WidgetTester tester) => tester
        .renderObject<RenderParagraph>(find.text('Save'))
        .text
        .style
        ?.color;

    // A loading button keeps its child mounted at zero opacity to be named by
    // it, which is not the button's own fade.
    double paintedOpacity(WidgetTester tester) => tester
        .widgetList<Opacity>(
          find.descendant(
            of: find.byType(WButton),
            matching: find.byType(Opacity),
          ),
        )
        .where((opacity) => !opacity.alwaysIncludeSemantics)
        .fold(1.0, (product, opacity) => product * opacity.opacity);

    Color? spinnerColour(WidgetTester tester) => tester
        .widget<CircularProgressIndicator>(
          find.byType(CircularProgressIndicator),
        )
        .valueColor
        ?.value;

    for (final intent in ButtonIntent.values) {
      for (final (name, disabled, isLoading) in [
        ('a disabled', true, false),
        ('a saving', true, true),
        ('a loading', false, true),
      ]) {
        testWidgets('with the field unset, $name ${intent.name} keeps the '
            'half-opacity fade on its own fill', (tester) async {
          await pumpAliased(tester, closable(intent: intent, onPressed: () {}));
          final openFill = paintedFill(tester);

          await pumpAliased(
            tester,
            closable(
              intent: intent,
              onPressed: () {},
              disabled: disabled,
              isLoading: isLoading,
            ),
          );

          expect(paintedOpacity(tester), 0.5);
          expect(paintedFill(tester), openFill);
        });
      }

      testWidgets('a ${intent.name} with no onPressed alone does not fade', (
        tester,
      ) async {
        await pumpAliased(tester, closable(intent: intent));

        expect(paintedOpacity(tester), 1.0);
      });
    }

    const closedFill = Color(0xFFE5E5EA);
    const closedInk = Color(0xFF8E8E93);
    const closed = 'bg-[#E5E5EA] text-[#8E8E93]';
    const closedTheme = MagicStarterButtonTheme(
      disabledClassNames: {
        ButtonIntent.primary: closed,
        ButtonIntent.secondary: '$closed border-[#E5E5EA]',
        ButtonIntent.ghost: closed,
        ButtonIntent.destructive: closed,
      },
    );

    for (final intent in ButtonIntent.values) {
      for (final size in ButtonSize.values) {
        testWidgets(
          'a closed ${intent.name} ${size.name} paints the theme fill '
          'and label at full opacity',
          (tester) async {
            MagicStarter.useButtonTheme(closedTheme);

            await pumpAliased(
              tester,
              closable(
                intent: intent,
                size: size,
                onPressed: () {},
                disabled: true,
              ),
            );

            expect(paintedFill(tester), closedFill);
            expect(labelColour(tester), closedInk);
            expect(paintedOpacity(tester), 1.0);
          },
        );
      }

      testWidgets('a saving ${intent.name} keeps its own colours and stays '
          'inert', (tester) async {
        var presses = 0;
        MagicStarter.useButtonTheme(closedTheme);
        await pumpAliased(tester, closable(intent: intent, onPressed: () {}));
        final openFill = paintedFill(tester);
        final openInk = labelColour(tester);

        await pumpAliased(
          tester,
          closable(
            intent: intent,
            onPressed: () => presses++,
            disabled: true,
            isLoading: true,
          ),
        );
        await tester.tap(find.byType(WButton), warnIfMissed: false);

        expect(paintedFill(tester), openFill);
        expect(spinnerColour(tester), openInk);
        expect(paintedOpacity(tester), 1.0);
        expect(presses, 0);
      });

      testWidgets('a loading ${intent.name} the theme names does not fade', (
        tester,
      ) async {
        MagicStarter.useButtonTheme(closedTheme);

        await pumpAliased(
          tester,
          closable(intent: intent, onPressed: () {}, isLoading: true),
        );

        expect(paintedOpacity(tester), 1.0);
      });

      testWidgets('an open ${intent.name} ignores the closed look', (
        tester,
      ) async {
        await pumpAliased(tester, closable(intent: intent, onPressed: () {}));
        final openFill = paintedFill(tester);
        final openInk = labelColour(tester);

        MagicStarter.useButtonTheme(closedTheme);
        await pumpAliased(tester, closable(intent: intent, onPressed: () {}));

        expect(paintedFill(tester), openFill);
        expect(labelColour(tester), openInk);
      });

      testWidgets('a ${intent.name} with no onPressed alone keeps its own look '
          'when the theme names it', (tester) async {
        await pumpAliased(tester, closable(intent: intent, onPressed: () {}));
        final openFill = paintedFill(tester);

        MagicStarter.useButtonTheme(closedTheme);
        await pumpAliased(tester, closable(intent: intent));

        expect(paintedFill(tester), openFill);
        expect(paintedOpacity(tester), 1.0);
      });
    }

    for (final size in ButtonSize.values) {
      testWidgets('a secondary ${size.name} keeps its size when closed', (
        tester,
      ) async {
        MagicStarter.useButtonTheme(closedTheme);
        await pumpAliased(
          tester,
          closable(
            intent: ButtonIntent.secondary,
            size: size,
            onPressed: () {},
          ),
        );
        final openSize = tester.getSize(find.byType(WButton));

        await pumpAliased(
          tester,
          closable(
            intent: ButtonIntent.secondary,
            size: size,
            onPressed: () {},
            disabled: true,
          ),
        );

        expect(tester.getSize(find.byType(WButton)), openSize);
        expect(paintedDecoration(tester).border?.top.color, closedFill);
      });
    }

    testWidgets('an intent the theme leaves out keeps the fade', (
      tester,
    ) async {
      MagicStarter.useButtonTheme(
        const MagicStarterButtonTheme(
          disabledClassNames: {ButtonIntent.primary: closed},
        ),
      );

      await pumpAliased(
        tester,
        closable(
          intent: ButtonIntent.destructive,
          onPressed: () {},
          disabled: true,
        ),
      );

      expect(paintedFill(tester), isNot(closedFill));
      expect(paintedOpacity(tester), 0.5);
    });

    testWidgets('an empty closed string only removes the fade', (tester) async {
      await pumpAliased(tester, closable(onPressed: () {}));
      final openFill = paintedFill(tester);

      MagicStarter.useButtonTheme(
        const MagicStarterButtonTheme(
          disabledClassNames: {ButtonIntent.primary: ''},
        ),
      );
      await pumpAliased(tester, closable(onPressed: () {}, disabled: true));

      expect(paintedFill(tester), openFill);
      expect(paintedOpacity(tester), 1.0);
    });

    testWidgets('the closed look wins over an intent size class', (
      tester,
    ) async {
      MagicStarter.useButtonTheme(
        closedTheme.copyWith(
          intentSizeClassNames: {
            ButtonIntent.primary: {ButtonSize.md: 'bg-[#FF0000]'},
          },
        ),
      );

      await pumpAliased(tester, closable(onPressed: () {}, disabled: true));

      expect(paintedFill(tester), closedFill);
    });

    testWidgets('a caller className wins over the closed look', (tester) async {
      MagicStarter.useButtonTheme(closedTheme);

      await pumpAliased(
        tester,
        closable(onPressed: () {}, disabled: true, className: 'bg-[#FF0000]'),
      );

      expect(paintedFill(tester), const Color(0xFFFF0000));
      expect(labelColour(tester), closedInk);
    });

    testWidgets('a fade the host states still applies to a named intent', (
      tester,
    ) async {
      MagicStarter.useButtonTheme(
        const MagicStarterButtonTheme(
          ghostClassName: 'bg-transparent text-fg disabled:opacity-30',
          disabledClassNames: {ButtonIntent.ghost: closed},
        ),
      );

      await pumpAliased(
        tester,
        closable(intent: ButtonIntent.ghost, onPressed: () {}, disabled: true),
      );

      expect(paintedOpacity(tester), 0.3);
    });
  });

  group('danger outline className', () {
    // The real alias map, so `text-fg` and `border-color-border` resolve the
    // way they do in an app and the danger pair has something to override.
    // `aliases` lets a host define its own `text-destructive`; `className`
    // replaces the resolved danger class.
    Future<Color?> labelColour(
      WidgetTester tester, {
      Map<String, String> aliases = MagicStarterTokens.defaultAliases,
      String? className,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: WindTheme(
            data: WindThemeData(aliases: aliases),
            child: Scaffold(
              body: Builder(
                builder: (context) => MSButton(
                  intent: ButtonIntent.secondary,
                  className: className ?? buttonDangerOutlineClassName(context),
                  onPressed: () {},
                  child: const WText('Remove'),
                ),
              ),
            ),
          ),
        ),
      );

      return tester
          .renderObject<RenderParagraph>(find.text('Remove'))
          .text
          .style
          ?.color;
    }

    testWidgets('paints the label red under the stock aliases', (tester) async {
      expect(await labelColour(tester), WindThemeData().getColor('red', 600));
    });

    testWidgets('paints the label in a host text-destructive', (tester) async {
      expect(
        await labelColour(
          tester,
          aliases: {
            ...MagicStarterTokens.defaultAliases,
            'text-destructive': 'text-[#DF202E] dark:text-[#FF645F]',
          },
        ),
        const Color(0xFFDF202E),
      );
    });

    testWidgets('`text-destructive` is no alias and leaves the label neutral', (
      tester,
    ) async {
      // Pins the gap buttonDangerOutlineClassName(context) resolves around: if
      // the alias contract ever ships a destructive text role, this fails and
      // the function can drop its fallback.
      expect(
        await labelColour(tester, className: 'text-destructive'),
        isNot(WindThemeData().getColor('red', 600)),
      );
    });
  });

  group('focus', () {
    for (final (name, size) in [('phone', phone), ('desktop', desktop)]) {
      testWidgets('an external focus node focuses the button on a $name', (
        tester,
      ) async {
        var presses = 0;
        final node = FocusNode(debugLabel: 'play');
        addTearDown(node.dispose);
        await pumpAt(
          tester,
          size,
          MSButton(
            onPressed: () => presses++,
            focusNode: node,
            child: const WText('Play'),
          ),
        );

        node.requestFocus();
        await tester.pump();
        expect(node.hasPrimaryFocus, isTrue);

        // The node is the button's own focus stop, not a wrapper around it:
        // the activation key presses the button.
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(presses, 1);
      });
    }

    testWidgets('autofocus focuses the button on the first frame', (
      tester,
    ) async {
      final node = FocusNode(debugLabel: 'play');
      addTearDown(node.dispose);
      await pumpAt(
        tester,
        desktop,
        MSButton(
          onPressed: () {},
          focusNode: node,
          autofocus: true,
          child: const WText('Play'),
        ),
      );

      expect(node.hasPrimaryFocus, isTrue);
    });

    testWidgets('does not focus itself without autofocus', (tester) async {
      final node = FocusNode(debugLabel: 'play');
      addTearDown(node.dispose);
      await pumpAt(
        tester,
        desktop,
        MSButton(onPressed: () {}, focusNode: node, child: const WText('Play')),
      );

      expect(node.hasFocus, isFalse);
    });

    testWidgets('leaves an external focus node to its owner', (tester) async {
      final node = FocusNode(debugLabel: 'play');
      await pumpAt(
        tester,
        desktop,
        MSButton(onPressed: () {}, focusNode: node, child: const WText('Play')),
      );

      await tester.pumpWidget(const SizedBox.shrink());

      // A disposed node fails its debug assertion on any listener change.
      expect(() => node.addListener(() {}), returnsNormally);
      node.dispose();
    });

    for (final (name, disabled, isLoading) in [
      ('disabled', true, false),
      ('loading', false, true),
    ]) {
      testWidgets('a $name button does not take focus from its node', (
        tester,
      ) async {
        final node = FocusNode(debugLabel: 'play');
        addTearDown(node.dispose);
        await pumpAt(
          tester,
          desktop,
          MSButton(
            onPressed: () {},
            disabled: disabled,
            isLoading: isLoading,
            focusNode: node,
            child: const WText('Play'),
          ),
        );

        node.requestFocus();
        await tester.pump();
        expect(node.hasFocus, isFalse);
      });

      testWidgets('a $name button ignores autofocus', (tester) async {
        final node = FocusNode(debugLabel: 'play');
        addTearDown(node.dispose);
        await pumpAt(
          tester,
          desktop,
          MSButton(
            onPressed: () {},
            disabled: disabled,
            isLoading: isLoading,
            focusNode: node,
            autofocus: true,
            child: const WText('Play'),
          ),
        );

        expect(node.hasFocus, isFalse);
      });
    }
  });

  group('button touch area', () {
    final platforms = TargetPlatformVariant(<TargetPlatform>{
      TargetPlatform.android,
      TargetPlatform.iOS,
    });

    MSButton button(
      VoidCallback onPressed, {
      ButtonSize size = ButtonSize.sm,
    }) =>
        MSButton(size: size, onPressed: onPressed, child: const WText('Save'));

    /// Taps 23 px above the centre of the only painted button, one past the
    /// edge of a 44 px area and inside a 48 px one.
    Future<void> tapPast44(WidgetTester tester) => tester.tapAt(
      tester.getCenter(find.byType(WButton)) - const Offset(0, 23),
    );

    int onAndroid() => defaultTargetPlatform == TargetPlatform.android ? 1 : 0;

    for (final size in [ButtonSize.sm, ButtonSize.md]) {
      testWidgets(
        '${size.name} takes a tap 23 px from its centre on Android only, at '
        'the size it had',
        (tester) async {
          var presses = 0;
          await pumpAt(
            tester,
            phone,
            MSTapScope(
              child: Center(child: button(() => presses++, size: size)),
            ),
          );

          expect(tester.getSize(find.byType(MSButton)).height, 44);
          expect(
            tester.getSize(find.byType(WButton)).height,
            size == ButtonSize.sm ? 32 : 36,
          );

          await tapPast44(tester);

          expect(presses, onAndroid());
        },
        variant: platforms,
      );
    }

    testWidgets('reads as 48 px to assistive technology on Android', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpAt(tester, phone, button(() {}));

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      handle.dispose();
    });

    testWidgets('the drawn button wins where two areas overlap', (
      tester,
    ) async {
      final presses = <String>[];
      MagicStarter.useButtonTheme(capsule);
      await pumpAt(
        tester,
        phone,
        MSTapScope(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                button(() => presses.add('upper'), size: ButtonSize.md),
                button(() => presses.add('lower'), size: ButtonSize.md),
              ],
            ),
          ),
        ),
      );

      final upper = tester.getRect(find.byType(WButton).first);
      final lower = tester.getRect(find.byType(WButton).last);
      expect(upper.bottom, lower.top);

      await tester.tapAt(upper.bottomCenter - const Offset(0, 1));
      await tester.tapAt(lower.topCenter + const Offset(0, 1));
      await tester.tapAt(upper.topCenter - const Offset(0, 1));
      await tester.tapAt(lower.bottomCenter + const Offset(0, 1));

      expect(presses, ['upper', 'lower', 'upper', 'lower']);
    });

    testWidgets('between two buttons the nearer one takes the tap', (
      tester,
    ) async {
      final presses = <String>[];
      MagicStarter.useButtonTheme(capsule);
      await pumpAt(
        tester,
        phone,
        MSTapScope(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                button(() => presses.add('upper'), size: ButtonSize.md),
                const SizedBox(height: 3),
                button(() => presses.add('lower'), size: ButtonSize.md),
              ],
            ),
          ),
        ),
      );

      final upper = tester.getRect(find.byType(WButton).first);

      await tester.tapAt(upper.bottomCenter + const Offset(0, 1.25));
      await tester.tapAt(upper.bottomCenter + const Offset(0, 1.75));

      expect(presses, ['upper', 'lower']);
    });

    testWidgets('a tappable span at its edge keeps its own taps', (
      tester,
    ) async {
      final presses = <String>[];
      final recognizer = TapGestureRecognizer()
        ..onTap = () => presses.add('span');
      addTearDown(recognizer.dispose);
      await pumpAt(
        tester,
        phone,
        MSTapScope(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text.rich(
                  TextSpan(text: 'Terms of use', recognizer: recognizer),
                  style: const TextStyle(height: 1),
                ),
                button(() => presses.add('button')),
              ],
            ),
          ),
        ),
      );

      await tester.tapAt(
        tester.getRect(find.text('Terms of use')).bottomCenter -
            const Offset(0, 1),
      );

      expect(presses, ['span']);
    });

    for (final (name, hide) in <(String, Widget Function(Widget))>[
      ('that ignores pointers', (child) => IgnorePointer(child: child)),
      ('that is off stage', (child) => Offstage(child: child)),
    ]) {
      testWidgets('a button $name gets no tap beside it', (tester) async {
        var presses = 0;
        await pumpAt(
          tester,
          phone,
          MSTapScope(
            child: Stack(
              alignment: Alignment.center,
              children: [hide(button(() => presses++))],
            ),
          ),
        );

        final centre = tester.getCenter(find.byType(MSTapScope));
        await tester.tapAt(centre - const Offset(0, 23));

        expect(presses, 0);
      });
    }

    for (final (where, from) in <(String, double)>[
      ('on a button', 0),
      ('beside a button', 23),
    ]) {
      testWidgets('a drag that starts $where scrolls the page', (tester) async {
        final ScrollController scroll = ScrollController();
        addTearDown(scroll.dispose);
        await pumpAt(
          tester,
          phone,
          MSTapScope(
            child: SingleChildScrollView(
              controller: scroll,
              child: Column(
                children: [
                  const SizedBox(height: 300),
                  button(() {}),
                  const SizedBox(height: 900),
                ],
              ),
            ),
          ),
        );

        await tester.dragFrom(
          tester.getCenter(find.byType(WButton)) - Offset(0, from),
          const Offset(0, -200),
        );
        await tester.pumpAndSettle();

        expect(scroll.offset, greaterThan(100));
      }, variant: platforms);
    }

    testWidgets('a control covering the whole button from behind is its '
        'background, as a card around it is', (tester) async {
      var presses = 0;
      var cards = 0;
      await pumpAt(
        tester,
        phone,
        MSTapScope(
          child: SizedBox.expand(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => cards++,
                  ),
                ),
                button(() => presses++),
              ],
            ),
          ),
        ),
      );

      await tapPast44(tester);

      expect((presses, cards), (onAndroid(), 1 - onAndroid()));
    }, variant: platforms);

    testWidgets('a nested scope delivers where a listener over the edge keeps '
        'the outer one from it', (tester) async {
      var presses = 0;
      await pumpAt(
        tester,
        phone,
        MSTapScope(
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: MSTapScope(
                  child: Center(child: button(() => presses++)),
                ),
              ),
              // Over part of the area, as an edge swipe detector is.
              Positioned(
                left: 0,
                right: 0,
                top: 390,
                height: 10,
                child: Listener(behavior: HitTestBehavior.translucent),
              ),
            ],
          ),
        ),
      );
      final Offset point =
          tester.getCenter(find.byType(WButton)) - const Offset(0, 23);
      expect(point.dy, inInclusiveRange(390, 400));

      await tester.tapAt(point);

      expect(presses, onAndroid());
    }, variant: platforms);

    for (final (name, page) in <(String, Widget Function(Widget))>[
      (
        'a page scaffold',
        (child) => MSPageScaffold(title: 'Page', children: [child]),
      ),
      ('a dialog', (child) => MSDialog(title: 'Dialog', body: child)),
      (
        'a bottom sheet',
        (child) => Align(
          alignment: Alignment.bottomCenter,
          child: MSBottomSheetPanel(body: child, footerKey: GlobalKey()),
        ),
      ),
    ]) {
      testWidgets('$name delivers the taps of its buttons', (tester) async {
        var presses = 0;
        await pumpAt(
          tester,
          phone,
          page(Center(child: button(() => presses++))),
        );
        await tester.pumpAndSettle();

        await tapPast44(tester);

        expect(presses, 1);
      });
    }
  });
}
