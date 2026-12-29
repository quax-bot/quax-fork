import 'package:html/dom.dart';
import 'package:html/parser.dart';
import 'package:quax/mastodon/mastodon_ids.dart';
import 'package:quax/post/post_text.dart';
import 'package:quax/utils/json.dart';

/// Reads the text of a post or a description, which Mastodon sends as HTML. Its links to an account of [mentions] open
/// its profile.
PostText readMastodonHtml(String html, {dynamic mentions}) {
  final reader = _HtmlReader({for (final mention in jsonObjects(mentions)) mention['url']: mention});
  parseFragment(html).nodes.forEach(reader.read);
  return reader.text;
}

class _HtmlReader {
  final Map<dynamic, Json> accounts;
  final _parts = <TextPart>[];

  /// The line breaks to write before the next text, so that none ends the text.
  int _pendingBreaks = 0;

  _HtmlReader(this.accounts);

  PostText get text => PostText(_joined(_parts));

  void read(Node node) {
    if (node is Text) {
      if (node.data.isNotEmpty) _add(PlainPart(node.data));
    } else if (node is Element) {
      _readElement(node);
    }
  }

  void _add(TextPart part) {
    if (_pendingBreaks > 0) _parts.add(PlainPart('\n' * _pendingBreaks));
    _pendingBreaks = 0;
    _parts.add(part);
  }

  void _readElement(Element element) {
    switch (element.localName) {
      case 'br':
        _pendingBreaks++;
      // The link to the quoted post, for the apps that do not show it
      case 'p' when element.classes.contains('quote-inline'):
        break;
      case 'p' || 'ul' || 'ol' || 'blockquote' || 'pre':
        _startBlock(2);
        element.nodes.forEach(read);
      case 'li':
        _startBlock(1);
        _add(const PlainPart('• '));
        element.nodes.forEach(read);
      case 'a':
        _add(_linkPart(element));
      default:
        element.nodes.forEach(read);
    }
  }

  void _startBlock(int breaks) {
    if (_parts.isNotEmpty && _pendingBreaks < breaks) _pendingBreaks = breaks;
  }

  TextPart _linkPart(Element link) {
    final url = link.attributes['href'];
    final account = accounts[url];
    if (account != null) {
      return MentionPart(
        mastodonHandle(account['acct'] as String? ?? ''),
        id: mastodonAccountId('${account['id']}'),
      );
    }
    if (link.classes.contains('hashtag')) return TagPart(link.text.replaceFirst('#', ''));
    return url == null ? PlainPart(link.text) : LinkPart(_shownText(link), url);
  }

  /// Mastodon hides the start and the end of the long links.
  String _shownText(Element link) => link.nodes.map((node) {
    if (node is! Element) return node.text ?? '';
    if (node.classes.contains('invisible')) return '';
    return node.classes.contains('ellipsis') ? '${node.text}…' : node.text;
  }).join();
}

/// [parts] with the plain ones that follow each other made one.
List<TextPart> _joined(List<TextPart> parts) => parts.fold([], (joined, part) {
  final last = joined.lastOrNull;
  if (last is PlainPart && part is PlainPart) joined.removeLast();
  return joined..add(last is PlainPart && part is PlainPart ? PlainPart(last.text + part.text) : part);
});

/// [name] without the pictures its server draws in place of codes such as `:heart:`.
String withoutCustomEmojis(String name, dynamic emojis) => jsonObjects(emojis)
    .fold(name, (shown, emoji) => shown.replaceAll(':${emoji['shortcode']}:', ''))
    .replaceAll(RegExp(' +'), ' ')
    .trim();
