import 'package:dart_twitter_api/twitter_api.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart';
import 'package:quax/mastodon/mastodon_ids.dart';
import 'package:quax/network/network_json.dart';

/// The text of a post or a description, which Mastodon sends as HTML, with the entities X uses for its links.
typedef MastodonText = ({String text, List<Url> links, List<UserMention> mentions});

/// Reads [html], whose links to an account of [mentions] open its profile.
MastodonText readMastodonHtml(String html, {dynamic mentions}) {
  final reader = _HtmlReader({for (final mention in jsonObjects(mentions)) mention['url']: mention});
  parseFragment(html).nodes.forEach(reader.read);
  return (text: reader.text.toString().trimRight(), links: reader.links, mentions: reader.mentions);
}

class _HtmlReader {
  final Map<dynamic, Json> accounts;
  final text = StringBuffer();
  final links = <Url>[];
  final mentions = <UserMention>[];

  _HtmlReader(this.accounts);

  void read(Node node) {
    if (node is Text) {
      text.write(node.data);
    } else if (node is Element) {
      _readElement(node);
    }
  }

  void _readElement(Element element) {
    switch (element.localName) {
      case 'br':
        text.write('\n');
      // The link to the quoted post, for the apps that do not show it
      case 'p' when element.classes.contains('quote-inline'):
        break;
      case 'p' || 'ul' || 'ol' || 'blockquote' || 'pre':
        _startBlock('\n\n');
        element.nodes.forEach(read);
      case 'li':
        _startBlock('\n');
        text.write('• ');
        element.nodes.forEach(read);
      case 'a':
        _readLink(element);
      default:
        element.nodes.forEach(read);
    }
  }

  void _startBlock(String gap) {
    final written = text.toString();
    if (written.isEmpty) return;
    final missing = gap.length - (written.length - written.trimRight().length);
    if (missing > 0) text.write('\n' * missing);
  }

  void _readLink(Element link) {
    final url = link.attributes['href'];
    final account = accounts[url];
    final start = text.toString().runes.length;
    // The text holds the whole link, as a copy of the post should
    final isTag = link.classes.contains('hashtag');
    text.write(account != null || isTag || url == null ? link.text : url);
    final indices = [start, text.toString().runes.length];
    if (account != null) {
      mentions.add(
        UserMention()
          ..idStr = mastodonAccountId('${account['id']}')
          ..screenName = mastodonHandle(account['acct'] as String? ?? '')
          ..indices = indices,
      );
    } else if (url != null) {
      links.add(linkEntity(_shownText(link), url, indices));
    }
  }

  /// Mastodon hides the start and the end of the long links.
  String _shownText(Element link) => link.nodes.map((node) {
    if (node is! Element) return node.text ?? '';
    if (node.classes.contains('invisible')) return '';
    return node.classes.contains('ellipsis') ? '${node.text}…' : node.text;
  }).join();
}

/// [name] without the pictures its server draws in place of codes such as `:heart:`.
String withoutCustomEmojis(String name, dynamic emojis) => jsonObjects(emojis)
    .fold(name, (shown, emoji) => shown.replaceAll(':${emoji['shortcode']}:', ''))
    .replaceAll(RegExp(' +'), ' ')
    .trim();
