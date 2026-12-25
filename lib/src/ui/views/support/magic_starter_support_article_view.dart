import 'dart:async' show unawaited;

import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../../../configuration/magic_starter_config.dart';
import '../../../http/controllers/magic_starter_support_controller.dart';
import '../../../models/magic_starter_support_conversation.dart';
import '../../../routes/support_routes.dart';
import '../../components/button/index.dart';
import '../../components/card/index.dart';
import '../../components/error_state/index.dart';
import '../../components/page_scaffold/index.dart';
import '../../components/skeleton/index.dart';
import 'magic_starter_support_article_body.dart';
import 'magic_starter_support_help_view.dart';

/// One help article: its question, its answer and the related questions.
///
/// The question heads the answer rather than the page, whose title would clamp
/// a long one.
class MagicStarterSupportArticleView
    extends MagicStatefulView<MagicStarterSupportController> {
  const MagicStarterSupportArticleView({super.key});

  @override
  State<MagicStarterSupportArticleView> createState() =>
      _MagicStarterSupportArticleViewState();
}

class _MagicStarterSupportArticleViewState
    extends
        MagicStatefulViewState<
          MagicStarterSupportController,
          MagicStarterSupportArticleView
        > {
  static const _iconError = Icons.error_outline;

  String? _slug;

  /// Read on every change, not once. A related question opens a new page, but a
  /// `go` to another article (a link from outside) keeps this state.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final String slug =
        MagicRouter.instance.pathParameterOf(context, 'slug') ?? '';
    if (slug == _slug) return;

    _slug = slug;
    unawaited(controller.loadArticle(slug, quietStart: true));
  }

  @override
  Widget build(BuildContext context) {
    final String slug = _slug!;

    return MSPageScaffold(
      // A new article starts at the top, not where the last one was left.
      key: ValueKey<String>('support-article-page-$slug'),
      title: trans('magic_starter.titles.support_article'),
      backLabel: trans('magic_starter.titles.support_help'),
      backFallback: MagicStarterConfig.supportHelpRoute(),
      onBack: () => magicStarterSupportBack(
        context,
        MagicStarterConfig.supportHelpRoute(),
      ),
      children: [_buildBody(slug)],
    );
  }

  Widget _buildBody(String slug) {
    final MagicStarterSupportArticleDetail? article = controller.articleFor(
      slug,
    );
    if (article != null) return _buildArticle(article);

    final MagicStarterSupportReadStatus status = controller.articleStatusFor(
      slug,
    );
    if (status == MagicStarterSupportReadStatus.idle) _readDropped(slug);

    return switch (status) {
      MagicStarterSupportReadStatus.notFound => MSErrorState(
        icon: _iconError,
        title: trans('magic_starter.support.article_missing_title'),
        action: _buildAction(
          'magic_starter.support.help_back',
          () => MagicRoute.backTo(MagicStarterConfig.supportHelpRoute()),
        ),
      ),
      MagicStarterSupportReadStatus.failed => MSErrorState(
        icon: _iconError,
        title: trans('magic_starter.support.article_load_error'),
        action: _buildAction(
          'magic_starter.support.retry',
          () => unawaited(controller.loadArticle(slug)),
        ),
      ),
      MagicStarterSupportReadStatus.idle ||
      MagicStarterSupportReadStatus.loading ||
      MagicStarterSupportReadStatus.loaded => const MSSkeleton(height: 160),
    };
  }

  /// Reads [slug] again after a session reset dropped it. Each open article page
  /// does this for its own as it rebuilds, so a covered one when it is shown
  /// again. A read leaves `idle` at once and only another reset returns to it,
  /// so a failed one is not repeated.
  void _readDropped(String slug) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          controller.articleStatusFor(slug) !=
              MagicStarterSupportReadStatus.idle) {
        return;
      }
      unawaited(controller.loadArticle(slug));
    });
  }

  Widget _buildAction(String labelKey, VoidCallback onPressed) {
    return MSButton(
      intent: ButtonIntent.secondary,
      onPressed: onPressed,
      child: WText(trans(labelKey), className: 'text-center'),
    );
  }

  Widget _buildArticle(MagicStarterSupportArticleDetail article) {
    final String? section = article.sectionLabel;

    return WDiv(
      className: 'flex flex-col gap-6',
      children: [
        MSCard(
          child: WDiv(
            className: 'flex flex-col gap-4',
            children: [
              if (section != null)
                WText(section, className: 'text-xs font-medium text-fg-muted'),
              Semantics(
                header: true,
                child: WText(
                  article.question,
                  className: 'text-xl font-bold text-fg',
                ),
              ),
              MagicStarterSupportArticleBody(article.body),
            ],
          ),
        ),
        if (article.related.isNotEmpty)
          MagicStarterSupportArticleGroup(
            heading: trans('magic_starter.support.related_label'),
            articles: [
              for (final related in article.related)
                (slug: related.slug, question: related.question, excerpt: null),
            ],
          ),
      ],
    );
  }
}
