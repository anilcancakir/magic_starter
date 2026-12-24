import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

/// The package's own English copy, flattened to the dotted keys `trans()`
/// looks up.
Map<String, dynamic> _shippedCatalogue() {
  final File stub = File(
    '${Directory.current.path}/assets/stubs/install/en.stub',
  );

  return _flatten(jsonDecode(stub.readAsStringSync()) as Map<String, dynamic>);
}

Map<String, dynamic> _flatten(Map<String, dynamic> json, [String prefix = '']) {
  return <String, dynamic>{
    for (final MapEntry<String, dynamic> entry in json.entries)
      if (entry.value is Map<String, dynamic>)
        ..._flatten(entry.value as Map<String, dynamic>, '$prefix${entry.key}.')
      else
        '$prefix${entry.key}': entry.value,
  };
}

class _ShippedLoader implements TranslationLoader {
  const _ShippedLoader();

  @override
  Future<Map<String, dynamic>> load(Locale _) async => _shippedCatalogue();
}

/// Records what the screen asked the system to open instead of opening it.
class _RecordingLaunchAdapter implements LaunchAdapter {
  _RecordingLaunchAdapter({this.opens = true});

  final bool opens;

  final List<Uri> launched = <Uri>[];

  @override
  Future<bool> launch(
    Uri url, {
    LaunchMode mode = LaunchMode.externalApplication,
    String? webOnlyWindowName,
  }) async {
    launched.add(url);

    return opens;
  }

  @override
  Future<bool> canLaunch(Uri url) async => true;
}

Map<String, dynamic> summaryJson(String slug, String question) =>
    <String, dynamic>{'id': slug.hashCode, 'slug': slug, 'question': question};

Map<String, dynamic> sectionJson({
  String? section = 'monitors',
  String? label = 'Monitors',
  required List<Map<String, dynamic>> articles,
}) => <String, dynamic>{
  'section': section,
  'section_label': ?label,
  'articles_count': articles.length,
  'articles': articles,
};

Map<String, dynamic> articleJson(
  String slug, {
  String question = 'How do I add a monitor?',
  String body = 'Press New monitor.',
  List<Map<String, dynamic>> related = const <Map<String, dynamic>>[],
}) => <String, dynamic>{
  'id': 1,
  'slug': slug,
  'section': 'monitors',
  'section_label': 'Monitors',
  'question': question,
  'body': body,
  'body_format': 'markdown',
  'url': null,
  'related': related,
};

typedef Answers = Map<String, MagicResponse Function(MagicRequest request)>;

/// Fakes the backend; an unlisted request answers 404.
List<MagicRequest> fakeBackend(Answers answers) {
  final List<MagicRequest> sent = <MagicRequest>[];

  Http.fake((request) {
    sent.add(request);
    final answer = answers['${request.method} ${request.url}'];
    if (answer == null) return Http.response(<String, dynamic>{}, 404);

    return answer(request);
  });

  return sent;
}

MagicResponse ok(Object? data) =>
    Http.response(<String, dynamic>{'data': data});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _RecordingLaunchAdapter launcher;

  setUp(() async {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();

    Magic.singleton('log', () => LogManager());
    Config.set('logging', <String, dynamic>{
      'default': 'console',
      'channels': <String, dynamic>{
        'console': <String, dynamic>{'driver': 'console', 'level': 'debug'},
      },
    });

    Config.set('magic_starter.features.support', true);
    Magic.singleton('magic_starter', () => MagicStarterManager());
    Auth.fake(
      user: MagicStarterAuthUser.fromMap(<String, dynamic>{
        'id': 5,
        'name': 'Ada Lovelace',
        'email': 'ada@example.com',
      }),
    );
    launcher = _RecordingLaunchAdapter();
    Magic.singleton('launch', () => LaunchService(adapter: launcher));

    Translator.instance.setLoader(const _ShippedLoader());
    await Translator.instance.setLocale(const Locale('en'));
  });

  tearDown(() {
    Auth.unfake();
    Http.unfake();
    Log.unfake();
    MagicRouter.reset();
    MagicApp.reset();
    Magic.flush();
  });

  /// The help page, and beside it the create form the chat panel draws once
  /// [chatForm] turns true.
  Widget helpBesideChat(ValueListenable<bool> chatForm) {
    return Row(
      children: <Widget>[
        Expanded(child: MagicStarter.view.make('support.help')),
        SizedBox(
          width: 400,
          child: ValueListenableBuilder<bool>(
            valueListenable: chatForm,
            builder: (_, open, _) => open
                ? MagicStarterSupportCreateForm(
                    compact: true,
                    surface: 'chat',
                    onCreated: (_) {},
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }

  /// Mounts the help pages THROUGH THE REGISTRY on a real router, beside
  /// stand-ins for the pages they navigate to.
  Future<void> mount(
    WidgetTester tester, {
    required String at,
    Size size = const Size(1280, 2000),
    double textScale = 1,
    ValueListenable<bool>? chatForm,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);

    Magic.put(MagicStarterSupportController());

    MagicRoute.page(
      MagicStarterConfig.supportRoute(),
      () => const Text('the conversation list'),
    );
    MagicRoute.page(
      MagicStarterConfig.supportCreateRoute(),
      () => const Text('the contact form'),
    ).stacked();
    MagicRoute.page(
      MagicStarterConfig.supportHelpRoute(),
      () => chatForm == null
          ? MagicStarter.view.make('support.help')
          : helpBesideChat(chatForm),
    ).stacked();
    MagicRoute.page(
      MagicStarterConfig.supportArticleRoute(),
      () => MagicStarter.view.make('support.article'),
    ).stacked();
    MagicRoute.page('/settings', () => const Text('the settings page'));
    MagicRouter.instance.setInitialLocation(at);

    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: MagicRouter.instance.routerConfig,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: WindTheme(
            data: WindThemeData(aliases: MagicStarterTokens.defaultAliases),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  List<Map<String, dynamic>> twoSections() => <Map<String, dynamic>>[
    sectionJson(
      articles: <Map<String, dynamic>>[
        summaryJson('add-monitor', 'How do I add a monitor?'),
      ],
    ),
    sectionJson(
      section: 'billing',
      label: null,
      articles: <Map<String, dynamic>>[
        summaryJson('invoices', 'Where are my invoices?'),
      ],
    ),
    sectionJson(
      section: null,
      label: null,
      articles: <Map<String, dynamic>>[summaryJson('misc', 'Anything else?')],
    ),
  ];

  SemanticsNode semanticsOf(String label) =>
      find.semantics.byLabel(label).evaluate().single;

  /// The style each piece of paragraph text is drawn in, ancestors merged.
  Map<String, TextStyle> drawnStyles(WidgetTester tester) {
    final Map<String, TextStyle> styles = <String, TextStyle>{};

    void walk(InlineSpan span, TextStyle inherited) {
      final TextStyle style = inherited.merge(span.style);
      if (span is! TextSpan) return;

      if (span.text case final String text) styles[text] = style;
      for (final InlineSpan child in span.children ?? const <InlineSpan>[]) {
        walk(child, style);
      }
    }

    for (final paragraph in tester.widgetList<RichText>(
      find.byType(RichText),
    )) {
      walk(paragraph.text, const TextStyle());
    }

    return styles;
  }

  group('the help page', () {
    testWidgets('lists the sections with headings a screen reader can reach', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      fakeBackend({'GET /support/article-sections': (_) => ok(twoSections())});

      await mount(tester, at: '/support/help');

      for (final heading in <String>[
        'Monitors',
        'billing',
        trans('magic_starter.support.help_no_section'),
      ]) {
        expect(
          semanticsOf(heading),
          isSemantics(isHeader: true),
          reason: heading,
        );
      }
      expect(find.text('How do I add a monitor?'), findsOneWidget);
      expect(find.text('Anything else?'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a tap on a question opens the article', (tester) async {
      fakeBackend({
        'GET /support/article-sections': (_) => ok(twoSections()),
        'GET /support/articles/add-monitor': (_) =>
            ok(articleJson('add-monitor')),
      });
      await mount(tester, at: '/support/help');

      await tester.tap(find.text('How do I add a monitor?'));
      await tester.pumpAndSettle();

      expect(find.text('Press New monitor.'), findsOneWidget);
    });

    testWidgets('a slug that needs encoding is encoded once', (tester) async {
      final List<MagicRequest> sent = fakeBackend({
        'GET /support/article-sections': (_) => ok(<Map<String, dynamic>>[
          sectionJson(
            articles: <Map<String, dynamic>>[
              summaryJson('a b?c/d%e', 'An odd slug'),
            ],
          ),
        ]),
      });
      await mount(tester, at: '/support/help');

      await tester.tap(find.text('An odd slug'));
      await tester.pumpAndSettle();

      expect(sent.last.url, '/support/articles/a%20b%3Fc%2Fd%25e');
    });

    testWidgets('the write button goes to the contact form', (tester) async {
      fakeBackend({'GET /support/article-sections': (_) => ok(twoSections())});
      await mount(tester, at: '/support/help');

      await tester.tap(
        find.text(trans('magic_starter.support.help_write_button')),
      );
      await tester.pumpAndSettle();

      expect(find.text('the contact form'), findsOneWidget);
    });

    testWidgets('search shows the matches and opens one in the app', (
      tester,
    ) async {
      final sent = <MagicRequest>[];
      fakeBackend({
        'GET /support/article-sections': (_) => ok(twoSections()),
        'GET /support/articles': (request) {
          sent.add(request);
          return ok(<Map<String, dynamic>>[
            <String, dynamic>{
              'id': 1,
              'slug': 'found',
              'question': 'Found by search',
              'excerpt': 'Open the billing page.',
              'url': 'https://example.com/faq#found',
            },
          ]);
        },
        'GET /support/articles/found': (_) =>
            ok(articleJson('found', body: 'The found answer.')),
      });
      await mount(tester, at: '/support/help');

      await tester.enterText(find.byType(EditableText), 'in');
      await tester.pump(const Duration(seconds: 1));
      expect(sent, isEmpty, reason: 'the backend takes three characters');

      await tester.enterText(find.byType(EditableText), 'invoice');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(sent.single.queryParameters?['search'], 'invoice');
      expect(find.text('Open the billing page.'), findsOneWidget);

      await tester.tap(find.text('Found by search'));
      await tester.pumpAndSettle();

      expect(find.text('The found answer.'), findsOneWidget);
      expect(launcher.launched, isEmpty);
    });

    Map<String, dynamic> matchJson(String question) => <String, dynamic>{
      'id': question.hashCode,
      'slug': 'found',
      'question': question,
      'excerpt': null,
      'url': null,
    };

    /// Searches the help page for `invoice`, with the chat panel still closed.
    Future<ValueNotifier<bool>> searchBesideChat(WidgetTester tester) async {
      final ValueNotifier<bool> chatForm = ValueNotifier<bool>(false);
      addTearDown(chatForm.dispose);
      fakeBackend({
        'GET /support/article-sections': (_) => ok(twoSections()),
        'GET /support/conversations': (_) => ok(<Map<String, dynamic>>[]),
        'GET /support/articles': (request) => ok(<Map<String, dynamic>>[
          matchJson(
            request.queryParameters?['search'] == 'invoice'
                ? 'Found by search'
                : 'Found for the message',
          ),
        ]),
      });
      await mount(tester, at: '/support/help', chatForm: chatForm);

      await tester.enterText(find.byType(EditableText), 'invoice');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Found by search'), findsOneWidget);

      return chatForm;
    }

    Finder onHelpPage(String text) => find.descendant(
      of: find.byType(MagicStarterSupportHelpView),
      matching: find.text(text),
    );

    testWidgets('a message typed in the chat keeps the search matches', (
      tester,
    ) async {
      final chatForm = await searchBesideChat(tester);
      chatForm.value = true;
      await tester.pumpAndSettle();

      await tester.enterText(
        find.descendant(
          of: find.byType(MagicStarterSupportCreateForm),
          matching: find.byType(EditableText),
        ),
        'My monitor stays red',
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(onHelpPage('Found for the message'), findsNothing);
      expect(onHelpPage('Found by search'), findsOneWidget);
      // The form still offers what matches the message.
      expect(find.text('Found for the message'), findsOneWidget);
    });

    testWidgets('opening the chat form keeps the search matches', (
      tester,
    ) async {
      final chatForm = await searchBesideChat(tester);

      chatForm.value = true;
      await tester.pumpAndSettle();
      // The panel reads its list as it opens, which rebuilds the help page.
      await MagicStarterSupportController.instance.loadConversations();
      await tester.pumpAndSettle();

      expect(onHelpPage('Found by search'), findsOneWidget);
    });

    testWidgets('the search is still there after the contact form', (
      tester,
    ) async {
      await searchBesideChat(tester);

      await tester.tap(
        find.text(trans('magic_starter.support.help_write_button')),
      );
      await tester.pumpAndSettle();
      MagicRoute.back();
      await tester.pumpAndSettle();

      expect(find.text('Found by search'), findsOneWidget);
    });

    testWidgets('a backend without articles says so and keeps the button', (
      tester,
    ) async {
      final logs = Log.fake();
      fakeBackend({});

      await mount(tester, at: '/support/help');

      expect(
        find.text(trans('magic_starter.support.help_unavailable_title')),
        findsOneWidget,
      );
      expect(
        find.text(trans('magic_starter.support.help_write_button')),
        findsOneWidget,
      );
      expect(find.byType(EditableText), findsNothing);
      expect(logs.entries, isEmpty);
    });

    testWidgets('an empty knowledge base says so', (tester) async {
      fakeBackend({
        'GET /support/article-sections': (_) => ok(<Map<String, dynamic>>[]),
      });

      await mount(tester, at: '/support/help');

      expect(
        find.text(trans('magic_starter.support.help_empty_title')),
        findsOneWidget,
      );
    });

    testWidgets('a failed read offers a retry that reads again', (
      tester,
    ) async {
      Log.fake();
      var failures = 1;
      fakeBackend({
        'GET /support/article-sections': (_) => failures-- > 0
            ? Http.response(<String, dynamic>{}, 500)
            : ok(twoSections()),
      });
      await mount(tester, at: '/support/help');
      expect(
        find.text(trans('magic_starter.support.help_load_error')),
        findsOneWidget,
      );

      await tester.tap(find.text(trans('magic_starter.support.retry')));
      await tester.pumpAndSettle();

      expect(find.text('How do I add a monitor?'), findsOneWidget);
    });
  });

  group('the article page', () {
    Future<void> open(
      WidgetTester tester,
      String body, {
      List<Map<String, dynamic>> related = const <Map<String, dynamic>>[],
      Size size = const Size(1280, 2000),
      double textScale = 1,
    }) async {
      fakeBackend({
        'GET /support/articles/a': (_) =>
            ok(articleJson('a', body: body, related: related)),
        'GET /support/articles/b': (_) => ok(
          articleJson('b', question: 'The second one', body: 'Second body.'),
        ),
      });
      await mount(
        tester,
        at: '/support/help/a',
        size: size,
        textScale: textScale,
      );
    }

    testWidgets('draws the Markdown with headings and lists', (tester) async {
      final semantics = tester.ensureSemantics();

      await open(
        tester,
        '## Steps\n\nPress **New** and *save*.\n\n- one\n- two\n\n'
        '3. three\n4. four\n\n> quoted\n\n```\ncode line\n```\n\n'
        '| Plan | Limit |\n|---|---|\n| Free | 5 |',
      );

      expect(
        semanticsOf('How do I add a monitor?'),
        isSemantics(isHeader: true),
      );
      expect(semanticsOf('Steps'), isSemantics(isHeader: true));
      expect(find.text('Press New and save.'), findsOneWidget);
      for (final text in <String>[
        'one',
        'two',
        '•',
        '3.',
        '4.',
        'three',
        'quoted',
        'code line',
        'Plan',
        'Free',
      ]) {
        expect(find.text(text), findsWidgets, reason: text);
      }
      expect(find.textContaining('**'), findsNothing);
      semantics.dispose();
    });

    testWidgets('a nested style keeps the looks around it', (tester) async {
      await open(
        tester,
        '## The [linked heading](https://example.com/a)\n\n'
        'Read [**bold link**](https://example.com/b), '
        '[`code link`](https://example.com/c) and ~~*struck*~~.',
      );

      final light = drawnStyles(tester);
      final Color linkColor = light['bold link']!.color!;

      expect(light['linked heading']!.fontSize, 18);
      expect(light['linked heading']!.fontWeight, FontWeight.w600);
      expect(light['linked heading']!.decoration, TextDecoration.underline);
      expect(light['linked heading']!.color, linkColor);
      expect(light['bold link']!.fontWeight, FontWeight.w600);
      expect(light['bold link']!.decoration, TextDecoration.underline);
      expect(light['code link']!.decoration, TextDecoration.underline);
      expect(light['code link']!.color, linkColor);
      expect(light['code link']!.fontFamily, isNot(light['Read ']!.fontFamily));
      expect(light['code link']!.backgroundColor, isNotNull);
      expect(light['struck']!.decoration, TextDecoration.lineThrough);
      expect(light['struck']!.fontStyle, FontStyle.italic);
      expect(light['Read ']!.color, isNot(linkColor));

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.pumpAndSettle();

      final dark = drawnStyles(tester);
      expect(dark['bold link']!.color, isNot(linkColor));
      expect(
        dark['code link']!.backgroundColor,
        isNot(light['code link']!.backgroundColor),
      );
    });

    testWidgets('typed HTML stays literal text', (tester) async {
      await open(
        tester,
        'Before <b>bold</b> <img src="https://example.com/x.png"> after.\n\n'
        '<script>alert(1)</script>\n\n'
        '<div>a block</div>',
      );

      expect(find.textContaining('<b>bold</b>'), findsOneWidget);
      expect(find.textContaining('<img src='), findsOneWidget);
      expect(find.textContaining('<script>alert(1)</script>'), findsOneWidget);
      expect(find.textContaining('<div>a block</div>'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('opens a web link in the system', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(
        tester,
        'Read [the guide](https://example.com/guide) or '
        '[plain http](http://example.com/old).',
      );

      expect(semanticsOf('the guide'), isSemantics(isLink: true));
      await tester.tapOnText(find.textRange.ofSubstring('the guide'));
      await tester.tapOnText(find.textRange.ofSubstring('plain http'));
      await tester.pump();

      expect(launcher.launched, <Uri>[
        Uri.parse('https://example.com/guide'),
        Uri.parse('http://example.com/old'),
      ]);
      semantics.dispose();
    });

    testWidgets('says when the system cannot open a link', (tester) async {
      launcher = _RecordingLaunchAdapter(opens: false);
      Magic.singleton('launch', () => LaunchService(adapter: launcher));
      await open(tester, '[the guide](https://example.com/guide)');

      await tester.tapOnText(find.textRange.ofSubstring('the guide'));
      await tester.pump();
      await tester.pump();

      expect(
        find.text(trans('magic_starter.support.article_open_error')),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('an in-app path navigates inside the app', (tester) async {
      await open(tester, 'Go to [settings](/settings).');

      await tester.tapOnText(find.textRange.ofSubstring('settings'));
      await tester.pumpAndSettle();

      expect(find.text('the settings page'), findsOneWidget);
      expect(launcher.launched, isEmpty);
    });

    testWidgets('a refused link reads as plain text', (tester) async {
      final semantics = tester.ensureSemantics();
      const refused = <String, String>{
        'script': 'javascript:alert(1)',
        'mail': 'mailto:a@example.com',
        'protocol': '//example.com/x',
        'data': 'data:text/html,x',
        'relative': 'other-page',
        'anchor': '#part',
        'hostless': 'https:///path',
        'phone': 'tel:+123',
      };

      await open(
        tester,
        <String>[
          for (final entry in refused.entries) '[${entry.key}](${entry.value})',
          '<someone@example.com>',
        ].join('\n\n'),
      );

      for (final label in <String>[...refused.keys, 'someone@example.com']) {
        expect(find.text(label), findsOneWidget, reason: label);
        expect(semanticsOf(label), isSemantics(isLink: false), reason: label);
        await tester.tap(find.text(label));
      }
      await tester.pumpAndSettle();

      expect(launcher.launched, isEmpty);
      expect(find.text('script'), findsOneWidget, reason: 'still here');
      semantics.dispose();
    });

    testWidgets('loads a web image only, else its alt text', (tester) async {
      await open(
        tester,
        '![a chart](https://example.com/chart.png)\n\n'
        '![local](/etc/passwd)\n\n'
        '![inline](data:image/png;base64,AAAA)',
      );

      final images = tester.widgetList<Image>(find.byType(Image)).toList();
      expect(images, hasLength(1));
      expect(
        (images.single.image as NetworkImage).url,
        'https://example.com/chart.png',
      );
      expect(find.text('local'), findsOneWidget);
      expect(find.text('inline'), findsOneWidget);
    });

    testWidgets('lists the related questions and opens one', (tester) async {
      await open(
        tester,
        'First body.',
        related: <Map<String, dynamic>>[summaryJson('b', 'The second one')],
      );
      expect(
        find.text(trans('magic_starter.support.related_label')),
        findsOneWidget,
      );

      await tester.tap(find.text('The second one'));
      await tester.pumpAndSettle();

      expect(find.text('Second body.'), findsOneWidget);
      expect(find.text('First body.'), findsNothing);
    });

    /// Pumps a read and a page transition through. Not `pumpAndSettle`, which
    /// never returns while a skeleton pulses.
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
    }

    /// Two article pages open at once: `a`, then its related `b` on top.
    Future<void> openRelated(WidgetTester tester) async {
      await open(
        tester,
        'First body.',
        related: <Map<String, dynamic>>[summaryJson('b', 'The second one')],
      );
      await tester.tap(find.text('The second one'));
      await tester.pumpAndSettle();
    }

    /// What a team switch does to the controller, with the next team's answers.
    Future<List<MagicRequest>> switchTeam(
      WidgetTester tester,
      Answers answers,
    ) async {
      final sent = fakeBackend(answers);
      await MagicStarterSupportController.instance.resetForSession();
      await settle(tester);

      return sent;
    }

    Answers nextTeam() => <String, MagicResponse Function(MagicRequest)>{
      'GET /support/articles/a': (_) =>
          ok(articleJson('a', body: 'First body, team two.')),
      'GET /support/articles/b': (_) =>
          ok(articleJson('b', body: 'Second body, team two.')),
    };

    testWidgets(
      'a team switch after going back reads the first article again',
      (tester) async {
        await openRelated(tester);
        MagicRoute.back();
        await tester.pumpAndSettle();
        expect(find.text('First body.'), findsOneWidget);

        await switchTeam(tester, nextTeam());

        expect(find.text('First body, team two.'), findsOneWidget);
      },
    );

    testWidgets('a team switch on a related article reads both pages again', (
      tester,
    ) async {
      await openRelated(tester);

      await switchTeam(tester, nextTeam());
      expect(find.text('Second body, team two.'), findsOneWidget);

      MagicRoute.back();
      await settle(tester);

      expect(find.text('First body, team two.'), findsOneWidget);
    });

    testWidgets('a read that fails after a team switch is asked once a page', (
      tester,
    ) async {
      Log.fake();
      await openRelated(tester);

      final sent = await switchTeam(
        tester,
        <String, MagicResponse Function(MagicRequest)>{
          'GET /support/articles/a': (_) =>
              Http.response(<String, dynamic>{}, 500),
          'GET /support/articles/b': (_) =>
              Http.response(<String, dynamic>{}, 500),
        },
      );
      await settle(tester);
      // The covered page has not been rebuilt, so it has asked nothing yet.
      expect(sent.map((request) => request.url), <String>[
        '/support/articles/b',
      ]);

      MagicRoute.back();
      await settle(tester);

      expect(sent.map((request) => request.url), <String>[
        '/support/articles/b',
        '/support/articles/a',
      ]);
      expect(
        find.text(trans('magic_starter.support.article_load_error')),
        findsOneWidget,
      );
      expect(find.text(trans('magic_starter.support.retry')), findsOneWidget);
    });

    testWidgets('a missing article says so and leads back to help', (
      tester,
    ) async {
      final logs = Log.fake();
      fakeBackend({
        'GET /support/article-sections': (_) => ok(<Map<String, dynamic>>[]),
      });
      await mount(tester, at: '/support/help/gone');

      expect(
        find.text(trans('magic_starter.support.article_missing_title')),
        findsOneWidget,
      );
      expect(logs.entries, isEmpty);

      await tester.tap(find.text(trans('magic_starter.support.help_back')));
      await tester.pumpAndSettle();

      expect(
        find.text(trans('magic_starter.support.help_empty_title')),
        findsOneWidget,
      );
    });

    testWidgets('back to help returns to the page the search is on', (
      tester,
    ) async {
      fakeBackend({
        'GET /support/article-sections': (_) => ok(twoSections()),
        'GET /support/articles': (_) =>
            ok(<Map<String, dynamic>>[summaryJson('gone', 'Found by search')]),
      });
      await mount(tester, at: '/support/help');
      await tester.enterText(find.byType(EditableText), 'invoice');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Found by search'));
      await tester.pumpAndSettle();

      await tester.tap(find.text(trans('magic_starter.support.help_back')));
      await tester.pumpAndSettle();

      expect(find.text('Found by search'), findsOneWidget);
      expect(find.text('invoice'), findsOneWidget);
    });

    testWidgets('a failed read offers a retry that reads again', (
      tester,
    ) async {
      Log.fake();
      var failures = 1;
      fakeBackend({
        'GET /support/articles/a': (_) => failures-- > 0
            ? Http.response(<String, dynamic>{}, 500)
            : ok(articleJson('a')),
      });
      await mount(tester, at: '/support/help/a');
      expect(
        find.text(trans('magic_starter.support.article_load_error')),
        findsOneWidget,
      );

      await tester.tap(find.text(trans('magic_starter.support.retry')));
      await tester.pumpAndSettle();

      expect(find.text('Press New monitor.'), findsOneWidget);
    });
  });

  group('at 375 px with text scale 2', () {
    const String longWord =
        'supercalifragilisticexpialidocioussupercalifragilisticexpialidocious';

    testWidgets('the help page does not overflow', (tester) async {
      fakeBackend({
        'GET /support/article-sections': (_) => ok(<Map<String, dynamic>>[
          sectionJson(
            label: 'A section with a very long name that has to wrap $longWord',
            articles: <Map<String, dynamic>>[
              summaryJson('a', 'A question long enough to wrap $longWord?'),
            ],
          ),
        ]),
      });

      await mount(
        tester,
        at: '/support/help',
        size: const Size(375, 2400),
        textScale: 2,
      );

      expect(find.textContaining('A question long enough'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an article does not overflow', (tester) async {
      fakeBackend({
        'GET /support/articles/a': (_) => ok(
          articleJson(
            'a',
            question: 'A question long enough to wrap $longWord?',
            body:
                '# $longWord\n\n'
                'https://example.com/$longWord\n\n'
                '1. $longWord\n    - $longWord\n\n'
                '```\n$longWord $longWord\n```\n\n'
                '| one | two | three | four |\n|---|---|---|---|\n'
                '| $longWord | b | c | d |',
            related: <Map<String, dynamic>>[summaryJson('b', longWord)],
          ),
        ),
      });

      await mount(
        tester,
        at: '/support/help/a',
        size: const Size(375, 2400),
        textScale: 2,
      );

      expect(find.byType(Table), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
