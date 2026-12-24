import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart' hide EventDispatcher;
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';
import 'package:material_ui/material_ui.dart';

/// The package's own English copy, so the views render real labels.
class _ShippedLoader implements TranslationLoader {
  const _ShippedLoader();

  @override
  Future<Map<String, dynamic>> load(Locale _) async {
    final String raw = File(
      '${Directory.current.path}/assets/stubs/install/en.stub',
    ).readAsStringSync();

    return _flatten(jsonDecode(raw) as Map<String, dynamic>);
  }

  static Map<String, dynamic> _flatten(
    Map<String, dynamic> json, [
    String prefix = '',
  ]) {
    final Map<String, dynamic> result = <String, dynamic>{};

    for (final MapEntry<String, dynamic> entry in json.entries) {
      final String key = prefix.isEmpty ? entry.key : '$prefix.${entry.key}';

      if (entry.value is Map<String, dynamic>) {
        result.addAll(_flatten(entry.value as Map<String, dynamic>, key));
      } else {
        result[key] = entry.value;
      }
    }

    return result;
  }
}

Map<String, dynamic> _notice(
  String id, {
  String severity = 'info',
  bool dismissible = true,
  String? title,
  String? body,
}) => <String, dynamic>{
  'id': id,
  'severity': severity,
  'title': title ?? 'Notice $id',
  'body': body ?? 'Body of $id.',
  'dismissible': dismissible,
  'ends_at': DateTime.utc(2027, 1, 1).toIso8601String(),
};

const String _long =
    'The photo estimate is unavailable while we move to a new provider, so '
    'please try again later this afternoon.';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<Map<String, dynamic>> notices;

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    Log.fake();
    Cache.fake();
    Vault.fake();
    Carbon.setTestNow(Carbon.fromDateTime(DateTime.utc(2026, 12, 24, 12)));
    Config.set('magic_starter.features.remote_config', true);
    Magic.singleton('magic_starter', () => MagicStarterManager());

    notices = <Map<String, dynamic>>[];
    Http.fake((MagicRequest request) {
      if (request.url == '/settings') {
        return Http.response(<String, dynamic>{
          'features': <String, dynamic>{'announcements': true},
          'switches': <Object>[],
        });
      }

      return Http.response(<String, dynamic>{'data': notices});
    });

    Translator.instance.setLoader(const _ShippedLoader());
    await Translator.instance.setLocale(const Locale('en'));
  });

  tearDown(() {
    MagicStarterRemoteConfig.resetForTesting();
    Carbon.setTestNow();
    Http.unfake();
    Cache.unfake();
    Vault.unfake();
    Log.unfake();
    MagicApp.reset();
    Magic.flush();
  });

  /// Mounts [body] under a theme with the starter's aliases, on a screen of
  /// [size], with the text scaled by [textScale] in every route.
  Future<void> mount(
    WidgetTester tester,
    Widget body, {
    Size size = const Size(390, 844),
    double textScale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);

    final WindThemeData theme = WindThemeData(
      brightness: brightness,
      syncWithSystem: false,
      colors: <String, MaterialColor>{'primary': Colors.indigo},
      aliases: MagicStarterTokens.defaultAliases,
    );

    await tester.pumpWidget(
      WindTheme(
        data: theme,
        child: MaterialApp(
          theme: theme.toThemeData(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(body: body),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// A button that opens the switched-off sheet for [off].
  Widget opener(MagicStarterSwitchedOff off) => Builder(
    builder: (context) => TextButton(
      onPressed: () => MagicStarterSwitchedOffView.show(context, off),
      child: const Text('open'),
    ),
  );

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  /// Starts the reader and waits for its first read.
  Future<void> start(WidgetTester tester) async {
    MagicStarterRemoteConfig.instance.start();
    await tester.pumpAndSettle();
  }

  Widget strip() =>
      const SingleChildScrollView(child: MagicStarterAnnouncementStrip());

  Finder dismiss() => find.byType(WButton);

  group('switched off sheet', () {
    testWidgets('shows the reason staff wrote and closes', (tester) async {
      await mount(
        tester,
        opener(
          const MagicStarterSwitchedOff(
            key: 'photo_upload',
            message: 'Uploads are paused until six.',
          ),
        ),
      );

      await open(tester);

      expect(find.text('Temporarily off'), findsOneWidget);
      expect(find.text('Uploads are paused until six.'), findsOneWidget);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      expect(find.text('Temporarily off'), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('shows a default reason when staff wrote none', (tester) async {
      await mount(
        tester,
        opener(const MagicStarterSwitchedOff(key: 'photo_upload')),
      );

      await open(tester);

      expect(
        find.text('This is switched off for now. Please try again later.'),
        findsOneWidget,
      );
    });

    testWidgets('is a sheet under the default modal theme', (tester) async {
      await mount(
        tester,
        opener(const MagicStarterSwitchedOff(key: 'photo_upload')),
      );

      await open(tester);

      expect(
        ModalRoute.of(tester.element(find.text('Temporarily off'))),
        isA<ModalBottomSheetRoute<dynamic>>(),
      );
    });

    testWidgets('draws the view an app registers', (tester) async {
      MagicStarter.view.registerFor<MagicStarterSwitchedOff>(
        MagicStarterSwitchedOffView.viewKey,
        (off) => Text('mine ${off.key}'),
      );
      await mount(
        tester,
        opener(const MagicStarterSwitchedOff(key: 'photo_upload')),
      );

      await open(tester);

      expect(find.text('mine photo_upload'), findsOneWidget);
      expect(find.text('Temporarily off'), findsNothing);
    });

    testWidgets('does not overflow at 320 px with text at 200%', (
      tester,
    ) async {
      await mount(
        tester,
        opener(
          const MagicStarterSwitchedOff(key: 'photo_upload', message: _long),
        ),
        size: const Size(320, 568),
        textScale: 2,
      );

      await open(tester);

      expect(tester.takeException(), isNull);
      expect(find.text(_long), findsOneWidget);
    });
  });

  group('announcement strip', () {
    testWidgets('draws nothing with no notice', (tester) async {
      await start(tester);
      await mount(tester, strip());

      expect(find.byType(MagicStarterAnnouncementsView), findsNothing);
      expect(
        tester.getSize(find.byType(MagicStarterAnnouncementStrip)).height,
        0,
      );
    });

    testWidgets('shows each severity apart by icon and name', (tester) async {
      notices = <Map<String, dynamic>>[
        _notice('a'),
        _notice('b', severity: 'warning'),
      ];
      await start(tester);
      await mount(tester, strip());

      expect(find.text('Notice a'), findsOneWidget);
      expect(find.text('Body of a.'), findsOneWidget);
      expect(find.text('Notice b'), findsOneWidget);
      expect(find.byIcon(Icons.info_outlined), findsOneWidget);
      expect(find.byIcon(Icons.warning_amber_outlined), findsOneWidget);
      // One node per notice, read severity first.
      expect(
        find.bySemanticsLabel(RegExp(r'^Information\nNotice a\nBody of a\.$')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp(r'^Warning\nNotice b\nBody of b\.$')),
        findsOneWidget,
      );
    });

    testWidgets('dismisses a notice and keeps it away', (tester) async {
      notices = <Map<String, dynamic>>[_notice('a')];
      await start(tester);
      await mount(tester, strip());

      await tester.tap(find.bySemanticsLabel('Dismiss announcement'));
      await tester.pumpAndSettle();

      expect(find.text('Notice a'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await mount(tester, strip());

      expect(find.text('Notice a'), findsNothing);
    });

    testWidgets('gives the dismiss control a 44 px target', (tester) async {
      notices = <Map<String, dynamic>>[_notice('a')];
      await start(tester);
      await mount(tester, strip(), size: const Size(1440, 900));

      final Size size = tester.getSize(dismiss());

      expect(size.width, greaterThanOrEqualTo(44));
      expect(size.height, greaterThanOrEqualTo(44));
    });

    testWidgets('offers no dismiss on a fixed notice', (tester) async {
      notices = <Map<String, dynamic>>[
        _notice('a', dismissible: false, severity: 'warning'),
      ];
      await start(tester);
      await mount(tester, strip());

      expect(find.text('Notice a'), findsOneWidget);
      expect(dismiss(), findsNothing);
      expect(find.bySemanticsLabel('Dismiss announcement'), findsNothing);
    });

    testWidgets('rebuilds when the reader notifies', (tester) async {
      await start(tester);
      await mount(tester, strip());
      expect(find.text('Notice a'), findsNothing);

      notices = <Map<String, dynamic>>[_notice('a')];
      await MagicStarterRemoteConfig.instance.forgetAccount();
      await tester.pumpAndSettle();

      expect(find.text('Notice a'), findsOneWidget);
    });

    testWidgets('draws the view an app registers', (tester) async {
      MagicStarter.view.registerFor<List<MagicStarterAnnouncement>>(
        MagicStarterAnnouncementStrip.viewKey,
        (live) => Text('mine ${live.map((notice) => notice.id).join(',')}'),
      );
      notices = <Map<String, dynamic>>[_notice('a'), _notice('b')];
      await start(tester);
      await mount(tester, strip());

      expect(find.text('mine a,b'), findsOneWidget);
      expect(find.byType(MagicStarterAnnouncementsView), findsNothing);
    });

    testWidgets('does not overflow at 320 px with text at 200%', (
      tester,
    ) async {
      notices = <Map<String, dynamic>>[
        _notice('a', title: 'Scheduled maintenance tonight', body: _long),
        _notice('b', severity: 'warning', body: _long, dismissible: false),
      ];
      await start(tester);
      await mount(tester, strip(), size: const Size(320, 568), textScale: 2);

      expect(tester.takeException(), isNull);
      expect(find.text(_long), findsNWidgets(2));
    });

    testWidgets('keeps both severities readable in dark mode', (tester) async {
      notices = <Map<String, dynamic>>[
        _notice('a'),
        _notice('b', severity: 'warning'),
      ];
      await start(tester);
      await mount(tester, strip(), brightness: Brightness.dark);

      for (final String title in <String>['Notice a', 'Notice b']) {
        final Color? colour = tester
            .widget<RichText>(
              find.descendant(
                of: find.text(title),
                matching: find.byType(RichText),
              ),
            )
            .text
            .style
            ?.color;

        expect(colour?.computeLuminance(), greaterThan(0.6), reason: title);
      }
    });
  });

  group('registry', () {
    test('registers neither view while remote config is off', () {
      Config.set('magic_starter.features.remote_config', false);
      final MagicStarterManager manager = MagicStarterManager();

      expect(manager.view.has(MagicStarterSwitchedOffView.viewKey), isFalse);
      expect(manager.view.has(MagicStarterAnnouncementStrip.viewKey), isFalse);
    });
  });
}
