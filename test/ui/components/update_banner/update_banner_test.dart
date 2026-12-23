import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/src/ui/components/button/index.dart';
import 'package:magic_starter/src/ui/components/update_banner/index.dart';
import 'package:magic_starter/src/ui/components/update_banner/update_banner.preview.dart';

void main() {
  const String message = 'A new version of the app is ready.';
  const String actionLabel = 'Reload';
  const String dismissLabel = 'Later';

  Widget wrap(Widget widget) => MaterialApp(
    home: WindTheme(
      data: WindThemeData(),
      child: Scaffold(body: SingleChildScrollView(child: widget)),
    ),
  );

  Future<void> mountAt(WidgetTester tester, Size size, Widget widget) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap(widget));
    await tester.pumpAndSettle();
  }

  group('MSUpdateBanner', () {
    testWidgets('renders the message and both button labels', (tester) async {
      await mountAt(
        tester,
        const Size(1440, 900),
        MSUpdateBanner(
          message: message,
          actionLabel: actionLabel,
          onAction: () {},
          dismissLabel: dismissLabel,
          onDismiss: () {},
        ),
      );

      expect(find.text(message), findsOneWidget);
      expect(find.text(actionLabel), findsOneWidget);
      expect(find.text(dismissLabel), findsOneWidget);
    });

    testWidgets('tapping the action calls onAction once and not onDismiss', (
      tester,
    ) async {
      int actions = 0;
      int dismissals = 0;

      await mountAt(
        tester,
        const Size(1440, 900),
        MSUpdateBanner(
          message: message,
          actionLabel: actionLabel,
          onAction: () => actions++,
          dismissLabel: dismissLabel,
          onDismiss: () => dismissals++,
        ),
      );

      await tester.tap(find.text(actionLabel));
      await tester.pump();

      expect(actions, 1);
      expect(dismissals, 0);
    });

    testWidgets('tapping Later calls onDismiss once and not onAction', (
      tester,
    ) async {
      int actions = 0;
      int dismissals = 0;

      await mountAt(
        tester,
        const Size(1440, 900),
        MSUpdateBanner(
          message: message,
          actionLabel: actionLabel,
          onAction: () => actions++,
          dismissLabel: dismissLabel,
          onDismiss: () => dismissals++,
        ),
      );

      await tester.tap(find.text(dismissLabel));
      await tester.pump();

      expect(dismissals, 1);
      expect(actions, 0);
    });

    for (final Size size in const <Size>[Size(390, 844), Size(1440, 900)]) {
      testWidgets('renders without overflow at ${size.width.toInt()} px', (
        tester,
      ) async {
        await mountAt(
          tester,
          size,
          MSUpdateBanner(
            message:
                'A new version of the app is ready. Reload to get the latest '
                'fixes and improvements, nothing you have open is lost.',
            actionLabel: actionLabel,
            onAction: () {},
            dismissLabel: dismissLabel,
            onDismiss: () {},
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.text(actionLabel), findsOneWidget);
        expect(find.text(dismissLabel), findsOneWidget);
      });
    }

    testWidgets('is announced as a live region', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();

      await mountAt(
        tester,
        const Size(1440, 900),
        MSUpdateBanner(
          message: message,
          actionLabel: actionLabel,
          onAction: () {},
          dismissLabel: dismissLabel,
          onDismiss: () {},
        ),
      );

      expect(
        tester.getSemantics(
          find
              .descendant(
                of: find.byType(MSUpdateBanner),
                matching: find.byWidgetPredicate(
                  (Widget w) =>
                      w is Semantics && w.properties.liveRegion == true,
                ),
              )
              .first,
        ),
        isSemantics(isLiveRegion: true),
      );

      handle.dispose();
    });

    // QA (campaign-model D-01) reported the banner exposing no semantics nodes
    // and no keyboard reach. Not reproduced on wind 1.9.1: the action and the
    // dismiss are enabled buttons and Tab reaches each in turn.
    testWidgets('action and dismiss are enabled buttons reached by Tab '
        '(D-01 not reproduced)', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();

      await mountAt(
        tester,
        const Size(390, 844),
        MSUpdateBanner(
          message: message,
          actionLabel: actionLabel,
          onAction: () {},
          dismissLabel: dismissLabel,
          onDismiss: () {},
        ),
      );

      for (final String label in const <String>[actionLabel, dismissLabel]) {
        expect(
          tester.getSemantics(find.bySemanticsLabel(label)),
          isSemantics(
            label: label,
            isButton: true,
            isEnabled: true,
            hasEnabledState: true,
            hasTapAction: true,
            isFocusable: true,
          ),
        );
      }

      bool focused(String label) =>
          Focus.maybeOf(tester.element(find.text(label)))?.hasPrimaryFocus ??
          false;

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(focused(actionLabel), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(focused(dismissLabel), isTrue);

      handle.dispose();
    });

    testWidgets('draws the default update icon unless one is given', (
      tester,
    ) async {
      await mountAt(
        tester,
        const Size(1440, 900),
        MSUpdateBanner(
          message: message,
          actionLabel: actionLabel,
          onAction: () {},
          dismissLabel: dismissLabel,
          onDismiss: () {},
        ),
      );
      expect(find.byIcon(Icons.system_update_alt), findsOneWidget);

      await mountAt(
        tester,
        const Size(1440, 900),
        MSUpdateBanner(
          message: message,
          actionLabel: actionLabel,
          onAction: () {},
          dismissLabel: dismissLabel,
          onDismiss: () {},
          icon: Icons.refresh,
        ),
      );
      expect(find.byIcon(Icons.refresh), findsOneWidget);
      expect(find.byIcon(Icons.system_update_alt), findsNothing);
    });

    testWidgets('draws the action in the primary intent unless one is given', (
      tester,
    ) async {
      MSUpdateBanner banner({ButtonIntent? intent}) => intent == null
          ? MSUpdateBanner(
              message: message,
              actionLabel: actionLabel,
              onAction: () {},
              dismissLabel: dismissLabel,
              onDismiss: () {},
            )
          : MSUpdateBanner(
              message: message,
              actionLabel: actionLabel,
              actionIntent: intent,
              onAction: () {},
              dismissLabel: dismissLabel,
              onDismiss: () {},
            );
      ButtonIntent actionIntent() => tester
          .widget<MSButton>(find.widgetWithText(MSButton, actionLabel))
          .intent;

      await mountAt(tester, const Size(390, 844), banner());
      expect(actionIntent(), ButtonIntent.primary);

      await mountAt(
        tester,
        const Size(390, 844),
        banner(intent: ButtonIntent.secondary),
      );
      expect(actionIntent(), ButtonIntent.secondary);
    });

    testWidgets('names the versions it is given under the message', (
      tester,
    ) async {
      Future<void> mountWith({String? version, String? installed}) => mountAt(
        tester,
        const Size(320, 640),
        MSUpdateBanner(
          message: message,
          version: version,
          installed: installed,
          actionLabel: actionLabel,
          onAction: () {},
          dismissLabel: dismissLabel,
          onDismiss: () {},
        ),
      );

      await mountWith(version: '1.5.0', installed: 'yours 1.4.0');
      expect(find.text('1.5.0 · yours 1.4.0'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await mountWith(installed: 'yours 1.4.0');
      expect(find.text('yours 1.4.0'), findsOneWidget);

      await mountWith();
      expect(find.textContaining('1.4.0'), findsNothing);
    });

    testWidgets('preview renders without error', (tester) async {
      await mountAt(tester, const Size(1440, 900), const UpdateBannerPreview());

      expect(find.byType(MSUpdateBanner), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
