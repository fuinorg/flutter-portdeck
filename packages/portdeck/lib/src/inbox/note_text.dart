/// The text of a notification.
library;

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:portdeck_api/portlet.dart';

import '../menu/icons.g.dart';

/// Draws Markdown with links and icons. HTML stands there as it is written, and in place of a picture its description, so the text
/// of a portlet cannot load anything and cannot look like a button.
class NoteText extends StatefulWidget {
  const NoteText({super.key, required this.text, required this.portal});
  final String text;
  final PortalLink portal;

  @override
  State<NoteText> createState() => _NoteTextState();
}

class _NoteTextState extends State<NoteText> {
  static final _link = RegExp(r'(?<!!)\[([^\]]*)\]\(([^)\s]+)\)');

  /// Kinds of address no portlet opens.
  final _dead = <String>{};

  @override
  void initState() {
    super.initState();
    _ask();
  }

  @override
  void didUpdateWidget(NoteText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _ask();
  }

  static Address? _address(String target) => webAddress(target) == null ? Address.tryParse(target) : null;

  /// A link that leads nowhere is not offered.
  void _ask() {
    final kinds = {for (final match in _link.allMatches(widget.text)) ?_address(match[2]!)?.kind};
    for (final kind in kinds) {
      widget.portal.canOpen(kind).then((can) {
        if (mounted && !can) setState(() => _dead.add(kind));
      });
    }
  }

  String get _offered => widget.text.replaceAllMapped(_link, (match) {
    final target = match[2]!, address = _address(target);
    final leads = webAddress(target) != null || (address != null && !_dead.contains(address.kind));
    return leads ? match[0]! : match[1]!;
  });

  void _follow(String? target) {
    if (target == null) return;
    if (webAddress(target) case final url?) return widget.portal.browse(url);
    if (_address(target) case final address?) widget.portal.open(address);
  }

  @override
  Widget build(BuildContext context) => MarkdownBody(
    data: _offered,
    onTapLink: (_, target, _) => _follow(target),
    imageBuilder: (_, _, description) => Text(description ?? ''),
    inlineSyntaxes: [_IconSyntax()],
    builders: {'icon': _IconBuilder()},
    styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(textScaler: MediaQuery.textScalerOf(context)),
  );
}

/// The first paragraph of a Markdown text in plain words, for where nothing else can be shown.
String firstWords(String text) {
  final blocks = md.Document(encodeHtml: false).parse(text).whereType<md.Element>();
  // A table is a paragraph here.
  final first = blocks.where((each) => each.tag == 'p' && !each.textContent.startsWith('|')).firstOrNull;
  return (first?.textContent ?? '')
      .replaceAllMapped(RegExp(':([a-z0-9_]+):'), (match) => portalIcons.containsKey(match[1]) ? '' : match[0]!)
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// `:warning:`, for names of the list alone.
class _IconSyntax extends md.InlineSyntax {
  _IconSyntax() : super(r':([a-z0-9_]+):');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final name = match[1]!;
    parser.addNode(portalIcons.containsKey(name) ? md.Element.text('icon', name) : md.Text(match[0]!));
    return true;
  }
}

class _IconBuilder extends MarkdownElementBuilder {
  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferred,
    TextStyle? parent,
  ) => Icon(portalIcons[element.textContent], size: 18, semanticLabel: element.textContent);
}
