import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter_miuix/miuix.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:url_launcher/url_launcher.dart';

import 'app_theme.dart';
import 'app_tokens.dart';

class AppMarkdown extends StatelessWidget {
  const AppMarkdown({super.key, required this.data, this.selectable = true});

  final String data;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final document = md.Document(extensionSet: md.ExtensionSet.gitHubFlavored);
    final content = _MarkdownContent(context.theme)
        .blocks(document.parse(withLatinBreaks(data)));
    return selectable
        ? SelectableRegion(
            selectionControls: cupertinoTextSelectionControls,
            child: content,
          )
        : content;
  }

  static bool _isLatinLetter(int c) =>
      (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);

  /// Inserts zero-width spaces between adjacent Latin letters so long English
  /// runs can wrap at any character (like CJK) instead of leaving a large
  /// trailing gap whenever a whole word does not fit the line. Link
  /// destinations, autolinks, and code spans/blocks are copied verbatim so
  /// they stay valid.
  @visibleForTesting
  static String withLatinBreaks(String source) {
    final out = StringBuffer();
    var i = 0;
    while (i < source.length) {
      if (source.startsWith('```', i)) {
        final end = source.indexOf('```', i + 3);
        final stop = end == -1 ? source.length : end + 3;
        out.write(source.substring(i, stop));
        i = stop;
        continue;
      }
      final ch = source.codeUnitAt(i);
      if (ch == 0x60) {
        // Inline code span: `...`.
        final end = source.indexOf('`', i + 1);
        final stop = end == -1 ? source.length : end + 1;
        out.write(source.substring(i, stop));
        i = stop;
        continue;
      }
      if (ch == 0x5D &&
          i + 1 < source.length &&
          source.codeUnitAt(i + 1) == 0x28) {
        // Link destination: ](...) with balanced parentheses.
        out.write('](');
        i += 2;
        var depth = 1;
        while (i < source.length && depth > 0) {
          final c = source.codeUnitAt(i);
          if (c == 0x28) {
            depth++;
          } else if (c == 0x29) {
            depth--;
          }
          out.writeCharCode(c);
          i++;
        }
        continue;
      }
      if (ch == 0x3C &&
          (source.startsWith('http', i + 1) ||
              source.startsWith('mailto:', i + 1))) {
        // Autolink: <https://...>.
        final end = source.indexOf('>', i + 1);
        if (end != -1) {
          out.write(source.substring(i, end + 1));
          i = end + 1;
          continue;
        }
      }
      out.writeCharCode(ch);
      if (i + 1 < source.length &&
          _isLatinLetter(ch) &&
          _isLatinLetter(source.codeUnitAt(i + 1))) {
        out.write('\u200B');
      }
      i++;
    }
    return out.toString();
  }
}

class _MarkdownContent {
  const _MarkdownContent(this.theme);
  final MiuixThemeData theme;

  Widget blocks(List<md.Node> nodes, {int depth = 0}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < nodes.length; i++) ...[
        if (i > 0) const SizedBox(height: AppSpacing.md),
        _block(nodes[i], depth),
      ],
    ],
  );

  Widget _block(md.Node node, int depth) {
    if (node is! md.Element) return Text(node.textContent);
    final children = node.children ?? const <md.Node>[];
    final styles = theme.textStyles;
    final colors = theme.colors;
    switch (node.tag) {
      case 'hr':
        return const MiuixHorizontalDivider();
      case 'blockquote':
        return MiuixCard(
          insideMargin: MiuixBasicComponentDefaults.insideMargin,
          child: blocks(children, depth: depth + 1),
        );
      case 'pre':
        return MiuixCard(
          insideMargin: MiuixBasicComponentDefaults.insideMargin,
          child: Text(
            node.textContent.trimRight(),
            style: styles.body2.copyWith(fontFamily: 'monospace'),
          ),
        );
      case 'ul':
      case 'ol':
        final start = int.tryParse(node.attributes['start'] ?? '') ?? 1;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < children.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 28,
                      child: Text(
                        node.tag == 'ol'
                            ? '${start + i}.'
                            : ['•', '◦', '▪'][depth.clamp(0, 2)],
                        textAlign: TextAlign.center,
                        style: styles.body1,
                      ),
                    ),
                    Expanded(
                      child: blocks(
                        children[i] is md.Element
                            ? _listItemContent(children[i] as md.Element)
                            : [children[i]],
                        depth: depth + 1,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      case 'table':
        final rows = [
          for (final section in children.whereType<md.Element>())
            ...?section.children?.whereType<md.Element>(),
        ];
        return Table(
          border: TableBorder.all(color: colors.dividerLine),
          children: [
            for (final row in rows)
              TableRow(
                children: [
                  for (final cell
                      in (row.children ?? const []).whereType<md.Element>())
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      child: _paragraph(
                        cell.children ?? const [],
                        styles.body2.copyWith(
                          fontWeight: cell.tag == 'th' ? FontWeight.w600 : null,
                        ),
                      ),
                    ),
                ],
              ),
          ],
        );
      default:
        return _paragraph(children, switch (node.tag) {
          'h1' => styles.title2,
          'h2' => styles.title3,
          'h3' || 'h4' || 'h5' || 'h6' => styles.title4,
          _ => styles.paragraph,
        });
    }
  }

  List<md.Node> _listItemContent(md.Element item) {
    final blocks = <md.Node>[];
    final inline = <md.Node>[];
    for (final child in item.children ?? const <md.Node>[]) {
      if (child is md.Element &&
          const {'p', 'ul', 'ol', 'pre', 'blockquote'}.contains(child.tag)) {
        if (inline.isNotEmpty) {
          blocks.add(md.Element('p', List.of(inline)));
          inline.clear();
        }
        blocks.add(child);
      } else {
        inline.add(child);
      }
    }
    if (inline.isNotEmpty) blocks.add(md.Element('p', inline));
    return blocks;
  }

  Widget _paragraph(List<md.Node> nodes, TextStyle style) =>
      Text.rich(TextSpan(children: nodes.map(_inline).toList(), style: style));

  InlineSpan _inline(md.Node node) {
    if (node is! md.Element) return TextSpan(text: node.textContent);
    final colors = theme.colors;
    final children = node.children ?? const <md.Node>[];
    switch (node.tag) {
      case 'a':
        final uri = Uri.tryParse(node.attributes['href'] ?? '');
        final link =
            uri != null &&
            const {'https', 'http', 'mailto'}.contains(uri.scheme);
        if (!link) return TextSpan(text: node.textContent);
        return WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: MiuixPressable(
            semanticLabel: node.textContent,
            onPressed: () =>
                unawaited(launchUrl(uri, mode: LaunchMode.externalApplication)),
            child: Text(
              node.textContent,
              style: TextStyle(
                color: colors.primary,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        );
      case 'br':
        return const TextSpan(text: '\n');
      case 'code':
        return TextSpan(
          text: node.textContent,
          style: TextStyle(
            fontFamily: 'monospace',
            backgroundColor: colors.secondaryContainer,
          ),
        );
      case 'img':
        final uri = Uri.tryParse(node.attributes['src'] ?? '');
        if (uri != null && const {'https', 'http'}.contains(uri.scheme)) {
          return WidgetSpan(
            child: Image.network(
              uri.toString(),
              semanticLabel: node.attributes['alt'],
              errorBuilder: (_, _, _) => Text(node.attributes['alt'] ?? ''),
            ),
          );
        }
        return TextSpan(text: node.attributes['alt']);
      default:
        return TextSpan(
          children: children.map(_inline).toList(),
          style: switch (node.tag) {
            'strong' => const TextStyle(fontWeight: FontWeight.w700),
            'em' => const TextStyle(fontStyle: FontStyle.italic),
            'del' => const TextStyle(decoration: TextDecoration.lineThrough),
            _ => null,
          },
        );
    }
  }
}
