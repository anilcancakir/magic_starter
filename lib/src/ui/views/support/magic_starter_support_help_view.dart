import 'dart:async';

import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';

import '../../../configuration/magic_starter_config.dart';
import '../../../http/controllers/magic_starter_support_controller.dart';
import '../../../models/magic_starter_support_conversation.dart';
import '../../components/button/index.dart';
import '../../components/empty_state/index.dart';
import '../../components/error_state/index.dart';
import '../../components/input/index.dart';
import '../../components/page_scaffold/index.dart';
import '../../components/settings_row/index.dart';
import '../../components/settings_section/index.dart';
import '../../components/skeleton/index.dart';

/// A heading over a card of help articles, each a row that opens its article.
class MagicStarterSupportArticleGroup extends StatelessWidget {
  const MagicStarterSupportArticleGroup({
    super.key,
    required this.heading,
    required this.articles,
  });

  final String heading;

  /// [excerpt] is the line under the question, which only a search match has.
  final List<({String slug, String question, String? excerpt})> articles;

  static const _iconOpen = Icons.chevron_right;

  @override
  Widget build(BuildContext context) {
    return WDiv(
      className: 'flex flex-col gap-2',
      children: [
        Semantics(
          header: true,
          child: WText(
            heading,
            className: 'px-1 text-base font-semibold text-fg',
          ),
        ),
        MSSettingsSection(
          children: [
            for (final article in articles)
              MSSettingsRow(
                title: article.question,
                subtitle: article.excerpt,
                trailing: const WIcon(
                  _iconOpen,
                  className: 'text-lg text-fg-muted',
                ),
                onTap: () => MagicRoute.to(
                  MagicStarterConfig.supportArticlePath(article.slug),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// The help page: the knowledge base by section, a search over it, and the way
/// to the contact form.
///
/// A backend that serves no articles says so and keeps the button, so the page
/// is never a dead end.
class MagicStarterSupportHelpView
    extends MagicStatefulView<MagicStarterSupportController> {
  const MagicStarterSupportHelpView({super.key});

  @override
  State<MagicStarterSupportHelpView> createState() =>
      _MagicStarterSupportHelpViewState();
}

class _MagicStarterSupportHelpViewState
    extends
        MagicStatefulViewState<
          MagicStarterSupportController,
          MagicStarterSupportHelpView
        > {
  static const _iconEmpty = Icons.help_outline;
  static const _iconError = Icons.error_outline;

  /// The fewest characters the backend searches for.
  static const int _searchFrom = 3;

  /// How long typing must pause before the lookup is sent.
  static const Duration _searchDelay = Duration(milliseconds: 600);

  final TextEditingController _search = TextEditingController();

  Timer? _searchTimer;

  /// The trimmed text the last change was judged on, so a cursor move, which
  /// notifies the controller too, does not restart the pause.
  String _typed = '';

  @override
  void onInit() {
    controller.forgetArticleSuggestions(notify: false);
    _search.addListener(_onSearchChanged);
    unawaited(controller.loadArticleSections(quietStart: true));
  }

  @override
  void onClose() {
    _searchTimer?.cancel();
    _search.dispose();
  }

  void _onSearchChanged() {
    final String text = _search.text.trim();
    if (text == _typed) return;

    _typed = text;
    _searchTimer?.cancel();

    if (text.runes.length < _searchFrom) {
      controller.forgetArticleSuggestions();
      return;
    }

    _searchTimer = Timer(_searchDelay, () => controller.suggestArticles(text));
  }

  /// The contact form shares the controller's suggestions, so the search is
  /// emptied rather than left to show the matches for the message on return.
  void _write() {
    _search.clear();
    MagicRoute.to(MagicStarterConfig.supportCreateRoute());
  }

  @override
  Widget build(BuildContext context) {
    return MSPageScaffold(
      title: trans('magic_starter.titles.support_help'),
      subtitle: trans('magic_starter.support.help_subtitle'),
      backLabel: trans('magic_starter.support.index_title'),
      backFallback: MagicStarterConfig.supportRoute(),
      children: [
        _buildBody(),
        MSButton(
          onPressed: _write,
          child: WText(
            trans('magic_starter.support.help_write_button'),
            className: 'text-center',
          ),
        ),
      ],
    );
  }

  Widget _buildBody() {
    final List<MagicStarterSupportArticleSection>? sections =
        controller.articleSections;

    // A failed refresh keeps the sections already read, as the list does.
    if (sections != null) {
      return sections.isEmpty
          ? MSEmptyState(
              icon: _iconEmpty,
              title: trans('magic_starter.support.help_empty_title'),
            )
          : _buildArticles(sections);
    }

    return switch (controller.articleSectionsStatus) {
      MagicStarterSupportReadStatus.notFound => MSEmptyState(
        icon: _iconEmpty,
        title: trans('magic_starter.support.help_unavailable_title'),
      ),
      MagicStarterSupportReadStatus.failed => MSErrorState(
        icon: _iconError,
        title: trans('magic_starter.support.help_load_error'),
        action: MSButton(
          intent: ButtonIntent.secondary,
          onPressed: controller.loadArticleSections,
          child: WText(
            trans('magic_starter.support.retry'),
            className: 'text-center',
          ),
        ),
      ),
      MagicStarterSupportReadStatus.idle ||
      MagicStarterSupportReadStatus.loading ||
      MagicStarterSupportReadStatus.loaded => const MSSkeleton(height: 160),
    };
  }

  Widget _buildArticles(List<MagicStarterSupportArticleSection> sections) {
    final List<MagicStarterSupportArticle> matches =
        _typed.runes.length < _searchFrom
        ? const <MagicStarterSupportArticle>[]
        : controller.articleSuggestions;

    return WDiv(
      className: 'flex flex-col gap-6',
      children: [
        MSInput(
          controller: _search,
          placeholder: trans('magic_starter.support.help_search_placeholder'),
          semanticLabel: trans('magic_starter.support.help_search_placeholder'),
          textInputAction: TextInputAction.search,
          fullWidth: true,
        ),
        if (matches.isNotEmpty)
          MagicStarterSupportArticleGroup(
            heading: trans('magic_starter.support.articles_label'),
            articles: [
              for (final match in matches)
                (
                  slug: match.slug,
                  question: match.question,
                  excerpt: match.excerpt,
                ),
            ],
          ),
        for (final section in sections)
          MagicStarterSupportArticleGroup(
            heading:
                section.sectionLabel ??
                section.section ??
                trans('magic_starter.support.help_no_section'),
            articles: [
              for (final article in section.articles)
                (slug: article.slug, question: article.question, excerpt: null),
            ],
          ),
      ],
    );
  }
}
