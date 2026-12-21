import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

/// A ring as Wind paints it: an outline drawn over the box, never a class
/// string, so a token that parses to nothing cannot pass.
final Finder _rings = find.byWidgetPredicate(
  (Widget w) =>
      w is DecoratedBox &&
      w.position == DecorationPosition.foreground &&
      w.decoration is BoxDecoration &&
      ((w.decoration as BoxDecoration).border?.top.width ?? 0) > 0,
);

Widget _wrap(Widget widget) {
  return MaterialApp(
    home: WindTheme(
      data: WindThemeData(),
      child: Scaffold(body: SingleChildScrollView(child: widget)),
    ),
  );
}

/// A desktop browser window with keyboard highlighting, as the QA walk had.
void _useDesktopKeyboard(WidgetTester tester) {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final FocusHighlightStrategy previous =
      FocusManager.instance.highlightStrategy;
  FocusManager.instance.highlightStrategy =
      FocusHighlightStrategy.alwaysTraditional;
  addTearDown(() => FocusManager.instance.highlightStrategy = previous);
}

void _setUpApp() {
  MagicApp.reset();
  Magic.flush();
  Magic.singleton('log', () => LogManager());
  Magic.singleton('magic_starter', () => MagicStarterManager());
  Magic.put(MagicStarterAuthController());
}

/// Whether [element] is [target] or sits under it.
bool _within(Element element, Element target) {
  if (element == target) return true;

  var found = false;
  element.visitAncestorElements((Element ancestor) {
    found = ancestor == target;
    return !found;
  });

  return found;
}

/// The name of the control holding primary focus, checked most specific
/// first, because the eye sits inside the password field.
String? _focused(WidgetTester tester, Map<String, Finder> controls) {
  final BuildContext? context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return null;

  for (final MapEntry<String, Finder> control in controls.entries) {
    if (_within(context as Element, tester.element(control.value))) {
      return control.key;
    }
  }

  return null;
}

/// The tappable anchor around a text link.
Finder _linkAnchor(String text) {
  return find
      .ancestor(
        of: find.text(text),
        matching: find.byWidgetPredicate(
          (Widget w) => w is WAnchor && w.onTap != null,
        ),
      )
      .first;
}

void main() {
  group('auth focus rings: login', () {
    setUp(_setUpApp);

    testWidgets(
      'Tab rings the eye, the remember-me box and the forgot link in turn',
      (WidgetTester tester) async {
        _useDesktopKeyboard(tester);

        await tester.pumpWidget(_wrap(const MagicStarterLoginView()));
        await tester.pumpAndSettle();

        final Map<String, Finder> controls = {
          'toggle': find.byType(MagicStarterPasswordToggle),
          'theme': find.byWidgetPredicate(
            (Widget w) => w is WAnchor && w.semanticLabel == 'Toggle theme',
          ),
          'remember': find.byType(WFormCheckbox),
          'forgot': _linkAnchor(trans('auth.forgot_password')),
          'submit': find.widgetWithText(MSButton, trans('auth.login_title')),
          'email': find.widgetWithText(WFormInput, trans('attributes.email')),
          'password': find.widgetWithText(
            WFormInput,
            trans('attributes.password'),
          ),
        };

        // The remember-me row owns focus (wind_kit's WFormCheckbox makes the
        // row of box and label one stop), but its ring lights on the box,
        // a `WCheckbox.indicator` that reads the row's focus.
        final Map<String, Finder> ringSites = {
          ...controls,
          'remember': find.byType(WCheckbox),
        };

        expect(_rings, findsNothing);

        final List<String?> sequence = [];
        final List<String> unringed = [];
        for (var i = 0; i < 7; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pumpAndSettle();

          final String? name = _focused(tester, controls);
          sequence.add(name);

          if (name == 'remember') {
            final FocusNode row = FocusManager.instance.primaryFocus!;
            expect(
              _within(
                row.context! as Element,
                tester.element(ringSites[name]!),
              ),
              isFalse,
              reason: 'the box owns no focus of its own',
            );
            expect(
              row.rect.contains(
                tester.getCenter(find.text(trans('auth.remember_me'))),
              ),
              isTrue,
              reason: 'the focus rect spans the label as well as the box',
            );
          }

          // The fields ring through their own border.
          if (name == null || const {'email', 'password'}.contains(name)) {
            continue;
          }

          final bool ringed = tester.any(
            find.descendant(of: ringSites[name]!, matching: _rings),
          );
          if (!ringed || _rings.evaluate().length != 1) unringed.add(name);
        }

        expect(unringed, isEmpty, reason: 'focused with no ring of its own');

        // The stops the screen already had and no more: a ring wrapper that
        // took focus of its own would show up here as a repeated name.
        expect(sequence, [
          'theme',
          'email',
          'password',
          'toggle',
          'remember',
          'forgot',
          'submit',
        ]);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets(
      'an empty focusRingClassName draws no ring on the small controls',
      (WidgetTester tester) async {
        _useDesktopKeyboard(tester);
        MagicStarter.useFormTheme(
          MagicStarter.formTheme.copyWith(focusRingClassName: ''),
        );

        await tester.pumpWidget(_wrap(const MagicStarterLoginView()));
        await tester.pumpAndSettle();

        final Finder submit = find.widgetWithText(
          MSButton,
          trans('auth.login_title'),
        );
        for (var i = 0; i < 8; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pumpAndSettle();

          final Element focused =
              FocusManager.instance.primaryFocus!.context! as Element;
          if (_within(focused, tester.element(submit))) continue;

          expect(_rings, findsNothing);
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );
  });

  group('auth focus rings: text fields', () {
    const String slot = 'focus:ring-2 focus:ring-primary-500';

    setUp(_setUpApp);
    tearDown(MagicRouter.reset);

    void useSlot() {
      MagicStarter.useFormTheme(
        MagicStarter.formTheme.copyWith(inputFocusClassName: slot),
      );
    }

    Future<void> mountOnRouter(
      WidgetTester tester,
      String path,
      Widget Function() view,
    ) async {
      MagicRouter.reset();
      MagicRoute.page(path, view);
      MagicRouter.instance.setInitialLocation(path);
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: MagicRouter.instance.routerConfig,
          builder: (BuildContext context, Widget? child) => WindTheme(
            data: WindThemeData(),
            child: Scaffold(body: SingleChildScrollView(child: child)),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    List<String> fieldClassNames(WidgetTester tester) => tester
        .widgetList<WFormInput>(find.byType(WFormInput))
        .map((WFormInput field) => '${field.className}')
        .toList();

    final Map<String, Future<void> Function(WidgetTester)> screens = {
      'login': (WidgetTester tester) async {
        await tester.pumpWidget(_wrap(const MagicStarterLoginView()));
        await tester.pumpAndSettle();
      },
      'register': (WidgetTester tester) async {
        await tester.pumpWidget(_wrap(const MagicStarterRegisterView()));
        await tester.pumpAndSettle();
      },
      'forgot password': (WidgetTester tester) async {
        await tester.pumpWidget(_wrap(const MagicStarterForgotPasswordView()));
        await tester.pumpAndSettle();
      },
      'reset password': (WidgetTester tester) => mountOnRouter(
        tester,
        '/auth/reset-password',
        () => const MagicStarterResetPasswordView(),
      ),
      'two-factor challenge': (WidgetTester tester) {
        Config.set('magic_starter.features.two_factor', true);

        return mountOnRouter(
          tester,
          MagicStarterConfig.twoFactorChallengeRoute(),
          () => const MagicStarterTwoFactorChallengeView(),
        );
      },
      'one-time code': (WidgetTester tester) async {
        Magic.put(MagicStarterOtpController());
        await tester.pumpWidget(_wrap(const MagicStarterOtpVerifyView()));
        await tester.pumpAndSettle();
      },
    };

    for (final MapEntry<String, Future<void> Function(WidgetTester)> screen
        in screens.entries) {
      testWidgets('${screen.key}: every field carries the theme slot', (
        WidgetTester tester,
      ) async {
        useSlot();
        await screen.value(tester);

        final List<String> classNames = fieldClassNames(tester);
        expect(classNames, isNotEmpty);
        for (final String className in classNames) {
          expect(className, endsWith(' $slot'));
        }
      });

      testWidgets(
        '${screen.key}: no slot leaves the field className as it was',
        (WidgetTester tester) async {
          await screen.value(tester);

          final List<String> classNames = fieldClassNames(tester);
          expect(classNames, isNotEmpty);
          for (final String className in classNames) {
            expect(className, MagicStarter.formTheme.inputClassName);
          }
        },
      );
    }

    testWidgets('a focused login field rings through the theme slot', (
      WidgetTester tester,
    ) async {
      _useDesktopKeyboard(tester);
      // The input string a host brings carries no ring of its own.
      MagicStarter.useFormTheme(
        MagicStarter.formTheme.copyWith(
          inputClassName: 'w-full px-3 py-3 rounded-lg border',
          inputFocusClassName: slot,
        ),
      );

      await tester.pumpWidget(_wrap(const MagicStarterLoginView()));
      await tester.pumpAndSettle();

      expect(_rings, findsNothing);

      await tester.tap(find.byType(EditableText).first);
      await tester.pumpAndSettle();

      expect(_rings, findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('a focused login field draws no ring without the slot', (
      WidgetTester tester,
    ) async {
      _useDesktopKeyboard(tester);
      MagicStarter.useFormTheme(
        MagicStarter.formTheme.copyWith(
          inputClassName: 'w-full px-3 py-3 rounded-lg border',
        ),
      );

      await tester.pumpWidget(_wrap(const MagicStarterLoginView()));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(EditableText).first);
      await tester.pumpAndSettle();

      expect(_rings, findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  });

  group('auth focus rings: every stop on the other screens', () {
    setUp(_setUpApp);
    tearDown(MagicRouter.reset);

    /// Tabs once round the screen and returns the stops that drew no ring
    /// of their own, by the text under them. Text fields ring through their
    /// border. A labelled checkbox is focused on its row, whose ring lights on
    /// the box inside it, so it is held to the same check as any other stop.
    Future<List<String>> unringedStops(WidgetTester tester) async {
      final List<String> unringed = [];
      final Set<FocusNode> seen = {};

      for (var i = 0; i < 20; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();

        final FocusNode node = FocusManager.instance.primaryFocus!;
        if (!seen.add(node)) break;

        final Element focused = node.context! as Element;
        final bool isField =
            focused.findAncestorWidgetOfExactType<EditableText>() != null ||
            focused.widget is EditableText;
        if (isField) continue;

        final Finder own = find.descendant(
          of: find.byElementPredicate((Element e) => e == focused),
          matching: _rings,
        );
        if (!tester.any(own) || _rings.evaluate().length != 1) {
          unringed.add(
            find
                .descendant(
                  of: find.byElementPredicate((Element e) => e == focused),
                  matching: find.byType(RichText),
                )
                .evaluate()
                .map((Element e) => (e.widget as RichText).text.toPlainText())
                .join(' ')
                .trim(),
          );
        }
      }

      return unringed;
    }

    Future<void> mountOnRouter(
      WidgetTester tester,
      String path,
      Widget Function() view,
    ) async {
      MagicRoute.page(path, view);
      MagicRouter.instance.setInitialLocation(path);
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: MagicRouter.instance.routerConfig,
          builder: (BuildContext context, Widget? child) => WindTheme(
            data: WindThemeData(),
            child: Scaffold(body: SingleChildScrollView(child: child)),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('login with registration on', (WidgetTester tester) async {
      _useDesktopKeyboard(tester);
      Config.set('magic_starter.features.registration', true);

      await tester.pumpWidget(_wrap(const MagicStarterLoginView()));
      await tester.pumpAndSettle();

      expect(await unringedStops(tester), isEmpty);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('register with the newsletter box and the legal links', (
      WidgetTester tester,
    ) async {
      _useDesktopKeyboard(tester);
      Config.set('magic_starter.features.newsletter', true);
      Config.set('magic_starter.legal.terms_url', 'https://example.test/t');
      Config.set('magic_starter.legal.privacy_url', 'https://example.test/p');

      await tester.pumpWidget(_wrap(const MagicStarterRegisterView()));
      await tester.pumpAndSettle();

      expect(await unringedStops(tester), isEmpty);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('forgot password', (WidgetTester tester) async {
      _useDesktopKeyboard(tester);

      await tester.pumpWidget(_wrap(const MagicStarterForgotPasswordView()));
      await tester.pumpAndSettle();

      expect(await unringedStops(tester), isEmpty);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('reset password', (WidgetTester tester) async {
      _useDesktopKeyboard(tester);
      MagicRouter.reset();

      await mountOnRouter(
        tester,
        '/auth/reset-password',
        () => const MagicStarterResetPasswordView(),
      );

      expect(await unringedStops(tester), isEmpty);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('two-factor challenge', (WidgetTester tester) async {
      _useDesktopKeyboard(tester);
      MagicRouter.reset();
      Config.set('magic_starter.features.two_factor', true);

      await mountOnRouter(
        tester,
        MagicStarterConfig.twoFactorChallengeRoute(),
        () => const MagicStarterTwoFactorChallengeView(),
      );

      expect(await unringedStops(tester), isEmpty);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('one-time code request', (WidgetTester tester) async {
      _useDesktopKeyboard(tester);
      Magic.put(MagicStarterOtpController());

      await tester.pumpWidget(_wrap(const MagicStarterOtpVerifyView()));
      await tester.pumpAndSettle();

      expect(await unringedStops(tester), isEmpty);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  });
}
