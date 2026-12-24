import 'dart:async' show unawaited;
import 'dart:convert' show LineSplitter;

import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter/widgets.dart';
import 'package:magic/magic.dart';
import 'package:markdown/markdown.dart' as md;

/// The Markdown body of a help article, drawn with Wind.
///
/// HTML typed into the Markdown is drawn as the literal text it is, never as
/// HTML. A link opens only when it is `http` or `https` with a host (handed to
/// the system) or an in-app path starting with a single `/`; any other link
/// reads as plain text. An image loads only from an `http` or `https` url with
/// a host, and reads as its alt text otherwise.
///
/// A paragraph is a native [Text.rich] rather than `WText.rich`, because a
/// `WSpan` takes no tap and a link has to be tappable inside its sentence.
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

  /// One per link drawn, kept so a rebuild does not drop a tap in progress.
  final Map<md.Element, TapGestureRecognizer> _recognizers =
      <md.Element, TapGestureRecognizer>{};

  @override
  void initState() {
    super.initState();
    _nodes = _parse();
  }

  @override
  void didUpdateWidget(MagicStarterSupportArticleBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.markdown == widget.markdown) return;

    _disposeRecognizers();
    _nodes = _parse();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WDiv(
      className: 'w-full flex flex-col gap-3',
      children: _blocks(_nodes, _style('text-base text-fg')),
    );
  }

  List<md.Node> _parse() {
    return md.Document(
      extensionSet: md.ExtensionSet.gitHubFlavored,
      // The nodes become widgets, not HTML, so their text stays unescaped.
      encodeHtml: false,
    ).parseLines(const LineSplitter().convert(widget.markdown));
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers.values) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  TextStyle _style(String className) =>
      WindParser.parse(className, context).toTextStyle();

  /// [nodes] as widgets: each block element by its tag, and every stretch of
  /// inline nodes between them as one paragraph.
  List<Widget> _blocks(List<md.Node> nodes, TextStyle style) {
    final List<Widget> blocks = <Widget>[];
    final List<md.Node> run = <md.Node>[];

    void endRun() {
      blocks.addAll(_paragraph(run, style));
      run.clear();
    }

    for (final md.Node node in nodes) {
      if (node is md.Element && _blockTags.contains(node.tag)) {
        endRun();
        blocks.add(_block(node, style));
      } else {
        run.add(node);
      }
    }
    endRun();

    return blocks;
  }

  Widget _block(md.Element element, TextStyle style) {
    final List<md.Node> children = element.children ?? const <md.Node>[];

    return switch (element.tag) {
      'h1' => _heading(children, style.merge(_style('text-xl font-bold'))),
      'h2' => _heading(children, style.merge(_style('text-lg font-semibold'))),
      'h3' ||
      'h4' ||
      'h5' ||
      'h6' => _heading(children, style.merge(_style('font-semibold'))),
      'ul' || 'ol' => _list(element, style),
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
        children: _blocks(children, style),
      ),
      'hr' => const WDiv(className: 'w-full border-t border-color-border'),
      'table' => _table(element, style),
      _ => _column(_blocks(children, style)),
    };
  }

  Widget _column(List<Widget> children) {
    return WDiv(className: 'w-full flex flex-col gap-2', children: children);
  }

  Widget _heading(List<md.Node> children, TextStyle style) {
    return Semantics(header: true, child: _column(_blocks(children, style)));
  }

  Widget _list(md.Element list, TextStyle style) {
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
              children: _blocks(item.children ?? const <md.Node>[], style),
            ),
          ],
        ),
    ]);
  }

  /// The columns share the width evenly and their text wraps, so a wide table
  /// stays inside a phone.
  Widget _table(md.Element table, TextStyle style) {
    final TextStyle heading = style.merge(_style('font-semibold'));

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
                        cell.tag == 'th' ? heading : style,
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
  List<Widget> _paragraph(List<md.Node> nodes, TextStyle style) {
    final List<Widget> blocks = <Widget>[];
    List<InlineSpan> spans = <InlineSpan>[];

    void endText() {
      if (spans.any((span) => span.toPlainText().trim().isNotEmpty)) {
        blocks.add(Text.rich(TextSpan(children: spans), style: style));
      }
      spans = <InlineSpan>[];
    }

    void walk(md.Node node, TextStyle inline, TapGestureRecognizer? link) {
      void write(String text) {
        spans.add(TextSpan(text: text, style: inline, recognizer: link));
      }

      if (node is! md.Element) {
        write(node.textContent.replaceAll('\n', ' '));
        return;
      }

      TextStyle childStyle = inline;
      TapGestureRecognizer? childLink = link;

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
            blocks.add(_image(src, alt, link?.onTap));
          }
        case 'a':
          final VoidCallback? open = _opener(node.attributes['href'] ?? '');
          if (open != null) {
            childLink = _recognizers.putIfAbsent(
              node,
              () => TapGestureRecognizer()..onTap = open,
            );
            childStyle = inline.merge(
              _style('text-primary-600 dark:text-primary-400 underline'),
            );
          }
        case 'em':
          childStyle = inline.merge(_style('italic'));
        case 'strong':
          childStyle = inline.merge(_style('font-semibold'));
        case 'del':
          childStyle = inline.merge(_style('line-through'));
        case 'code':
          childStyle = inline.merge(
            _style('font-mono').copyWith(
              backgroundColor: WindParser.parse(
                'bg-surface-container-high',
                context,
              ).decoration?.color,
            ),
          );
      }

      for (final md.Node child in node.children ?? const <md.Node>[]) {
        walk(child, childStyle, childLink);
      }
    }

    for (final md.Node node in nodes) {
      walk(node, const TextStyle(), null);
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
