import 'dart:async' show unawaited;
import 'dart:convert' show LineSplitter;

import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:markdown/markdown.dart' as md;

import '../../theme/magic_starter_tokens.dart';

/// The Markdown body of a help article, drawn with Wind.
///
/// HTML typed into the Markdown is drawn as the literal text it is, never as
/// HTML. A link opens only when it is `http` or `https` with a host (handed to
/// the system) or an in-app path starting with a single `/`; any other link
/// reads as plain text. An image loads only from an `http` or `https` url with
/// a host, and reads as its alt text otherwise.
///
/// A link inside a paragraph is read as a link and taps, but takes no keyboard
/// focus: Flutter gives focus to widgets, never to a part of a text.
class MagicStarterSupportArticleBody extends StatefulWidget {
  const MagicStarterSupportArticleBody(this.markdown, {super.key});

  final String markdown;

  @override
  State<MagicStarterSupportArticleBody> createState() =>
      _MagicStarterSupportArticleBodyState();
}

class _MagicStarterSupportArticleBodyState
    extends State<MagicStarterSupportArticleBody> {
  static const Set<String> _blockTags = <String>{
    'blockquote',
    'div',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'hr',
    'li',
    'ol',
    'p',
    'pre',
    'section',
    'table',
    'ul',
  };

  late List<md.Node> _nodes;

  @override
  void initState() {
    super.initState();
    _nodes = _parse();
  }

  @override
  void didUpdateWidget(MagicStarterSupportArticleBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.markdown != widget.markdown) _nodes = _parse();
  }

  @override
  Widget build(BuildContext context) {
    return WDiv(
      className: 'w-full flex flex-col gap-3',
      children: _blocks(_nodes, 'text-base text-fg'),
    );
  }

  /// The brand as text ([MagicStarterTokens.role]), on its own shades when the
  /// host gives no colour of its own to follow.
  String get _linkColour {
    final String brand = MagicStarterTokens.role(
      WindTheme.maybeDataOf(context),
      'text-primary',
    );

    return brand == 'text-primary'
        ? 'text-primary-600 dark:text-primary-400'
        : brand;
  }

  List<md.Node> _parse() {
    return md.Document(
      extensionSet: md.ExtensionSet.gitHubFlavored,
      // The nodes become widgets, not HTML, so their text stays unescaped.
      encodeHtml: false,
    ).parseLines(const LineSplitter().convert(widget.markdown));
  }

  /// [nodes] as widgets: each block element by its tag, and every stretch of
  /// inline nodes between them as one paragraph in [className].
  List<Widget> _blocks(List<md.Node> nodes, String className) {
    final List<Widget> blocks = <Widget>[];
    final List<md.Node> run = <md.Node>[];

    void endRun() {
      blocks.addAll(_paragraph(run, className));
      run.clear();
    }

    for (final md.Node node in nodes) {
      if (node is md.Element && _blockTags.contains(node.tag)) {
        endRun();
        blocks.add(_block(node, className));
      } else {
        run.add(node);
      }
    }
    endRun();

    return blocks;
  }

  Widget _block(md.Element element, String className) {
    final List<md.Node> children = element.children ?? const <md.Node>[];

    return switch (element.tag) {
      'h1' => _heading(children, '$className text-xl font-bold'),
      'h2' => _heading(children, '$className text-lg font-semibold'),
      'h3' ||
      'h4' ||
      'h5' ||
      'h6' => _heading(children, '$className font-semibold'),
      'ul' || 'ol' => _list(element, className),
      'pre' => WDiv(
        className: 'w-full rounded-lg bg-surface-container-high p-3',
        child: WText(
          element.textContent.trimRight(),
          className: 'font-mono text-sm text-fg',
        ),
      ),
      'blockquote' => WDiv(
        className:
            'w-full flex flex-col gap-2 pl-3 border-l-4 border-color-border',
        children: _blocks(children, className),
      ),
      'hr' => const WDiv(className: 'w-full border-t border-color-border'),
      'table' => _table(element, className),
      _ => _column(_blocks(children, className)),
    };
  }

  Widget _column(List<Widget> children) {
    return WDiv(className: 'w-full flex flex-col gap-2', children: children);
  }

  Widget _heading(List<md.Node> children, String className) {
    return Semantics(
      header: true,
      child: _column(_blocks(children, className)),
    );
  }

  Widget _list(md.Element list, String className) {
    int number = int.tryParse(list.attributes['start'] ?? '') ?? 1;

    return _column([
      for (final md.Element item in list.children!.whereType<md.Element>())
        WDiv(
          className: 'w-full flex flex-row items-start gap-2',
          children: [
            WText(
              list.tag == 'ol' ? '${number++}.' : '•',
              className: 'text-base text-fg',
            ),
            WDiv(
              className: 'flex-1 min-w-0 flex flex-col gap-2',
              children: _blocks(item.children ?? const <md.Node>[], className),
            ),
          ],
        ),
    ]);
  }

  /// The columns share the width evenly and their text wraps, so a wide table
  /// stays inside a phone.
  Widget _table(md.Element table, String className) {
    final String heading = '$className font-semibold';

    return Table(
      defaultVerticalAlignment: TableCellVerticalAlignment.intrinsicHeight,
      children: [
        // `thead` and `tbody`, each holding its rows.
        for (final md.Element group in table.children!.whereType<md.Element>())
          for (final md.Element row in group.children!.whereType<md.Element>())
            TableRow(
              children: [
                for (final md.Element cell
                    in row.children!.whereType<md.Element>())
                  WDiv(
                    className: 'p-2 border-b border-color-border',
                    child: _column(
                      _blocks(
                        cell.children ?? const <md.Node>[],
                        cell.tag == 'th' ? heading : className,
                      ),
                    ),
                  ),
              ],
            ),
      ],
    );
  }

  /// Inline [nodes] as one paragraph, broken where an image sits, which takes a
  /// line of its own. Nothing for a run that holds only white space.
  List<Widget> _paragraph(List<md.Node> nodes, String className) {
    final List<Widget> blocks = <Widget>[];
    List<WSpan> spans = <WSpan>[];

    void endText() {
      if (spans.any((span) => span.text.trim().isNotEmpty)) {
        blocks.add(WText.rich(spans, className: className));
      }
      spans = <WSpan>[];
    }

    // [inline] holds the classes of every inline element around the node, so a
    // bold link or a code span inside a link keeps both looks.
    void walk(md.Node node, String inline, VoidCallback? link) {
      void write(String text) {
        spans.add(WSpan(text, className: inline, onTap: link));
      }

      if (node is! md.Element) {
        write(node.textContent.replaceAll('\n', ' '));
        return;
      }

      String childClassName = inline;
      VoidCallback? childLink = link;

      switch (node.tag) {
        case 'br':
          write('\n');
        case 'input':
          write(node.attributes['checked'] == null ? '☐ ' : '☑ ');
        case 'img':
          final String src = node.attributes['src'] ?? '';
          final String alt = node.attributes['alt'] ?? '';
          if (!_isWebUrl(src)) {
            write(alt);
          } else {
            endText();
            blocks.add(_image(src, alt, link));
          }
        case 'a':
          final VoidCallback? open = _opener(node.attributes['href'] ?? '');
          if (open != null) {
            childLink = open;
            childClassName = '$inline $_linkColour underline';
          }
        case 'em':
          childClassName = '$inline italic';
        case 'strong':
          childClassName = '$inline font-semibold';
        case 'del':
          childClassName = '$inline line-through';
        case 'code':
          childClassName = '$inline font-mono bg-surface-container-high';
      }

      for (final md.Node child in node.children ?? const <md.Node>[]) {
        walk(child, childClassName, childLink);
      }
    }

    for (final md.Node node in nodes) {
      walk(node, '', null);
    }
    endText();

    return blocks;
  }

  Widget _image(String src, String alt, VoidCallback? onTap) {
    final Widget image = WImage(
      src: src,
      alt: alt,
      className: 'w-full object-contain',
      errorBuilder: (_, _, _) => WText(alt, className: 'text-sm text-fg-muted'),
    );

    return onTap == null ? image : WAnchor(onTap: onTap, child: image);
  }

  static bool _isWebUrl(String url) {
    final Uri? uri = Uri.tryParse(url);

    return uri != null &&
        uri.host.isNotEmpty &&
        (uri.isScheme('http') || uri.isScheme('https'));
  }

  /// What a tap on a link to [href] does, or null for a link that is not
  /// opened.
  VoidCallback? _opener(String href) {
    if (_isWebUrl(href)) return () => unawaited(_launch(href));

    // `//host` names another site, not a path of this app.
    if (href.startsWith('/') && !href.startsWith('//')) {
      return () => MagicRoute.to(href);
    }

    return null;
  }

  Future<void> _launch(String url) async {
    if (await Launch.url(url)) return;

    Magic.error(
      trans('magic_starter.titles.support'),
      trans('magic_starter.support.article_open_error'),
    );
  }
}
