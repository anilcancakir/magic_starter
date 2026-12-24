import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:magic/magic.dart';
import 'package:magic_starter/magic_starter.dart';

Map<String, dynamic> summaryJson(String slug) => <String, dynamic>{
  'id': slug.hashCode,
  'slug': slug,
  'question': 'How about $slug?',
};

/// `GET support/article-sections` as `magic-starter-laravel` answers it: a
/// section without a stored key sends `section: null`, one without a configured
/// name sends no `section_label`.
Map<String, dynamic> sectionsJson([String slug = 'add-monitor']) =>
    <String, dynamic>{
      'data': <Map<String, dynamic>>[
        <String, dynamic>{
          'section': 'monitors',
          'section_label': 'Monitors',
          'articles_count': 7,
          'articles': <Map<String, dynamic>>[summaryJson(slug)],
        },
        <String, dynamic>{
          'section': null,
          'articles_count': 1,
          'articles': <Map<String, dynamic>>[summaryJson('other')],
        },
      ],
    };

/// `GET support/articles/{slug}`.
Map<String, dynamic> articleJson(String slug, {String body = 'Body'}) =>
    <String, dynamic>{
      'data': <String, dynamic>{
        'id': 3,
        'slug': slug,
        'section': 'monitors',
        'section_label': 'Monitors',
        'question': 'How about $slug?',
        'body': body,
        'body_format': 'markdown',
        'url': 'https://example.com/faq#$slug',
        'related': <Map<String, dynamic>>[summaryJson('related')],
      },
    };

MagicStarterAuthUser user(int id) => MagicStarterAuthUser.fromMap(
  <String, dynamic>{'id': id, 'name': 'Ada', 'email': 'ada@example.com'},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MagicStarterSupportController controller;

  setUp(() {
    MagicApp.reset();
    Magic.flush();
    MagicRouter.reset();
    setUpMagicStarterForTests();
    Auth.fake(user: user(5));

    controller = MagicStarterSupportController();
  });

  tearDown(() {
    controller.dispose();
    Http.unfake();
    Auth.unfake();
    Log.unfake();
    MagicRouter.reset();
    MagicApp.reset();
    Magic.flush();
  });

  group('loadArticleSections', () {
    test('reads the sections in the app locale', () async {
      MagicRequest? sent;
      Http.fake((request) {
        sent = request;
        return Http.response(sectionsJson());
      });

      expect(controller.articleSections, isNull);
      expect(controller.articleSectionsAvailable, isFalse);

      await controller.loadArticleSections();

      expect(sent!.url, '/support/article-sections');
      expect(sent!.queryParameters, <String, dynamic>{'locale': 'en'});
      expect(controller.articleSectionsAvailable, isTrue);
      expect(
        controller.articleSectionsStatus,
        MagicStarterSupportReadStatus.loaded,
      );

      final sections = controller.articleSections!;
      expect(sections.first.section, 'monitors');
      expect(sections.first.sectionLabel, 'Monitors');
      expect(sections.first.articlesCount, 7);
      expect(sections.first.articles.single.slug, 'add-monitor');
      expect(sections.first.articles.single.question, 'How about add-monitor?');
      expect(sections.last.section, isNull);
      expect(sections.last.sectionLabel, isNull);
    });

    test('a 404 reads as not served and logs nothing', () async {
      final logs = Log.fake();
      Http.fake((request) => Http.response(sectionsJson()));
      await controller.loadArticleSections();

      Http.fake((request) => Http.response(<String, dynamic>{}, 404));
      await controller.loadArticleSections();

      expect(controller.articleSections, isNull);
      expect(controller.articleSectionsAvailable, isFalse);
      expect(
        controller.articleSectionsStatus,
        MagicStarterSupportReadStatus.notFound,
      );
      expect(logs.entries, isEmpty);
    });

    test('a failure keeps the sections held and says so', () async {
      final logs = Log.fake();
      Http.fake((request) => Http.response(sectionsJson()));
      await controller.loadArticleSections();

      Http.fake((request) => Http.response(<String, dynamic>{}, 500));
      await controller.loadArticleSections();

      expect(
        controller.articleSectionsStatus,
        MagicStarterSupportReadStatus.failed,
      );
      expect(controller.articleSections, hasLength(2));
      expect(logs.entries.single.level, 'warning');
    });

    test('an older answer is dropped', () async {
      final answers = <Completer<MagicResponse>>[];
      Http.fake((request) {
        answers.add(Completer<MagicResponse>());
        return answers.last.future;
      });

      final first = controller.loadArticleSections();
      final second = controller.loadArticleSections();
      answers[1].complete(Http.response(sectionsJson('newer')));
      await second;
      answers[0].complete(Http.response(sectionsJson('older')));
      await first;

      expect(controller.articleSections!.first.articles.single.slug, 'newer');
    });

    test('an answer after a sign-out is dropped', () async {
      final answer = Completer<MagicResponse>();
      Http.fake((MagicRequest request) => answer.future);

      final read = controller.loadArticleSections();
      await Auth.logout();
      answer.complete(Http.response(sectionsJson()));
      await read;

      expect(controller.articleSections, isNull);
    });

    test('a session reset drops them and reads them again', () async {
      Http.fake((request) => Http.response(sectionsJson('old')));
      await controller.loadArticleSections();

      final late = Completer<MagicResponse>();
      var calls = 0;
      Http.fake((MagicRequest request) async {
        calls++;
        if (calls == 1) return late.future;

        return Http.response(sectionsJson('new'));
      });

      final stale = controller.loadArticleSections();
      await controller.resetForSession();
      late.complete(Http.response(sectionsJson('stale')));
      await stale;

      expect(controller.articleSections!.first.articles.single.slug, 'new');
    });
  });

  group('loadArticle', () {
    test('reads one article in full', () async {
      MagicRequest? sent;
      Http.fake((request) {
        sent = request;
        return Http.response(articleJson('add-monitor', body: '# Title'));
      });

      final article = await controller.loadArticle('add-monitor');

      expect(sent!.url, '/support/articles/add-monitor');
      expect(sent!.queryParameters, <String, dynamic>{'locale': 'en'});
      expect(article!.slug, 'add-monitor');
      expect(article.section, 'monitors');
      expect(article.sectionLabel, 'Monitors');
      expect(article.question, 'How about add-monitor?');
      expect(article.body, '# Title');
      expect(article.bodyFormat, 'markdown');
      expect(article.url, 'https://example.com/faq#add-monitor');
      expect(article.related.single.slug, 'related');
      expect(controller.articleFor('add-monitor'), same(article));
      expect(controller.articleMissing('add-monitor'), isFalse);
    });

    test('a slug with a slash or a question mark is encoded', () async {
      final urls = <String>[];
      Http.fake((request) {
        urls.add(request.url);
        return Http.response(articleJson('a'));
      });

      await controller.loadArticle('../conversations?x=1#y');

      expect(urls, <String>[
        '/support/articles/..%2Fconversations%3Fx%3D1%23y',
      ]);
    });

    test('a 404 reads as missing and logs nothing', () async {
      final logs = Log.fake();
      Http.fake((request) => Http.response(<String, dynamic>{}, 404));

      final article = await controller.loadArticle('gone');

      expect(article, isNull);
      expect(controller.articleMissing('gone'), isTrue);
      expect(controller.articleMissing('other'), isFalse);
      expect(logs.entries, isEmpty);
    });

    test('a failure is not missing and keeps the copy held', () async {
      final logs = Log.fake();
      Http.fake((request) => Http.response(articleJson('a')));
      await controller.loadArticle('a');

      Http.fake((request) => Http.response(<String, dynamic>{}, 500));
      final article = await controller.loadArticle('a');

      expect(article, isNull);
      expect(controller.articleMissing('a'), isFalse);
      expect(
        controller.articleStatusFor('a'),
        MagicStarterSupportReadStatus.failed,
      );
      expect(controller.articleFor('a'), isNotNull);
      expect(logs.entries.single.level, 'warning');
    });

    test('a payload it cannot read is a failure', () async {
      Log.fake();
      Http.fake((request) => Http.response(<String, dynamic>{'data': 'no'}));

      expect(await controller.loadArticle('a'), isNull);
      expect(
        controller.articleStatusFor('a'),
        MagicStarterSupportReadStatus.failed,
      );
    });

    test('an older answer for the same slug is dropped', () async {
      final answers = <Completer<MagicResponse>>[];
      Http.fake((request) {
        answers.add(Completer<MagicResponse>());
        return answers.last.future;
      });

      final first = controller.loadArticle('a');
      final second = controller.loadArticle('a');
      answers[1].complete(Http.response(articleJson('a', body: 'newer')));
      await second;
      answers[0].complete(Http.response(<String, dynamic>{}, 404));

      expect(await first, isNull);
      expect(controller.articleFor('a')!.body, 'newer');
      expect(controller.articleMissing('a'), isFalse);
    });

    test('an answer after a sign-out is dropped', () async {
      final answer = Completer<MagicResponse>();
      Http.fake((MagicRequest request) => answer.future);

      final read = controller.loadArticle('a');
      await Auth.logout();
      answer.complete(Http.response(articleJson('a')));

      expect(await read, isNull);
      expect(controller.articleFor('a'), isNull);
    });

    test('a session reset drops the articles and leaves them idle', () async {
      Http.fake((request) => Http.response(articleJson('a', body: 'old')));
      await controller.loadArticle('a');
      await controller.loadArticle('b');

      final urls = <String>[];
      Http.fake((request) {
        urls.add(request.url);
        return Http.response(articleJson('b', body: 'new'));
      });
      await controller.resetForSession();

      // Each open page reads its own again: only it knows its slug is shown.
      expect(urls, isEmpty);
      for (final slug in <String>['a', 'b']) {
        expect(controller.articleFor(slug), isNull);
        expect(
          controller.articleStatusFor(slug),
          MagicStarterSupportReadStatus.idle,
        );
      }
    });
  });

  group('searchArticles', () {
    test('an answer after a sign-out is dropped', () async {
      final answer = Completer<MagicResponse>();
      Http.fake((MagicRequest request) => answer.future);

      final search = controller.searchArticles('invoice');
      final suggestion = controller.suggestArticles('My monitor stays red');
      await Auth.logout();
      answer.complete(
        Http.response(<String, dynamic>{
          'data': <Map<String, dynamic>>[summaryJson('a')],
        }),
      );
      await search;
      await suggestion;

      expect(controller.articleMatches, isEmpty);
      expect(controller.articleSuggestions, isEmpty);
    });

    test('a session reset drops the matches and the suggestions', () async {
      Http.fake(
        (request) => Http.response(<String, dynamic>{
          'data': <Map<String, dynamic>>[
            <String, dynamic>{'id': 1, 'slug': 'a', 'question': 'A?'},
          ],
        }),
      );
      await controller.searchArticles('invoice');
      await controller.suggestArticles('My monitor stays red');

      await controller.resetForSession();

      expect(controller.articleMatches, isEmpty);
      expect(controller.articleSuggestions, isEmpty);
    });
  });

  group('routes', () {
    test('the help pages are registered through the view registry', () {
      Config.set('magic_starter.features.support', true);
      MagicStarter.view
        ..register('support.help', () => const Text('help'))
        ..register('support.article', () => const Text('article'));

      registerMagicStarterSupportRoutes();

      final paths = <String>[
        for (final layout in MagicRouter.instance.mergedLayouts)
          for (final route in layout.children) route.fullPath,
      ];

      expect(MagicStarterConfig.supportHelpRoute(), '/support/help');
      expect(MagicStarterConfig.supportArticleRoute(), '/support/help/:slug');
      expect(
        paths,
        containsAll(<String>['/support/help', '/support/help/:slug']),
      );
      // The literal segment has to win over the conversation id.
      expect(
        paths.indexOf('/support/help'),
        lessThan(paths.indexOf('/support/:id')),
      );
    });

    test('an article path carries its slug encoded', () {
      expect(
        MagicStarterConfig.supportArticlePath('a/b?c'),
        '/support/help/a%2Fb%3Fc',
      );
    });

    test('the support feature off registers no help page', () {
      registerMagicStarterSupportRoutes();

      expect(MagicRouter.instance.mergedLayouts, isEmpty);
    });
  });
}
