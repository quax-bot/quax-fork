import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/x_post.dart';
import 'package:quax/post/attachment.dart';
import 'package:quax/post/post.dart';
import 'package:quax/post/post_text.dart';
import 'package:quax/post/shown_text.dart';

import '../fixtures.dart';
import '../tweet/card_fixtures.dart';

const _summaryCardTweet = '2095921351106146703';

// A recorded post sharing a space, as AudioSpaceById sends it along with the space
Post _spaceTweet() => postOfX(fixturesOf('AudioSpaceById')
    .map((recorded) => recorded.body['data']?['audioSpace']?['metadata']?['tweet_results']?['result'])
    .whereType<Map<String, dynamic>>()
    .firstWhere((post) => (post['legacy']?['entities']?['urls'] as List? ?? const [])
        .any((url) => '${url['expanded_url']}'.contains('/i/spaces/'))));

Post _postWith(List<TextPart> parts, List<Attachment> attachments) =>
    Post(id: '1', text: PostText(parts), attachments: attachments);

String _shownText(Post post) => shownTextOf(post).plain;

LinkPart _linkOf(Post post, String url) =>
    post.text.parts.whereType<LinkPart>().firstWhere((link) => link.url.contains(url));

void main() {
  final grok = detailTweet(grokShareTweet);
  final summary = detailTweet(_summaryCardTweet);
  final space = _spaceTweet();
  final spaceLink = _linkOf(space, '/i/spaces/');

  test('Should drop the link of a Grok share when a card shows it', () {
    expect(_shownText(grok), isNot(contains('grok/share')),
        reason: 'The conversation is in the card, so its link should not be repeated in the text');
  });

  test('Should keep the link of a Grok share when no card shows it', () {
    expect(_shownText(_postWith(grok.text.parts, const [])), contains('x.com/i/grok/share/'),
        reason: 'Without a card, the link is the only way to reach the conversation');
  });

  test('Should not leave the line break before the link of a Grok share once dropped', () {
    expect(_shownText(detailTweet(shortGrokShareTweet)), 'I discussed with Grok today !',
        reason: 'The line break before the dropped link would show as an empty line above the card');
  });

  test('Should keep any other link, even with a card', () {
    expect(_shownText(_postWith(summary.text.parts, grok.attachments)), contains('flutter.dev'),
        reason: 'Only the links to what the card shows are dropped');
  });

  test('Should drop the link that ends a post when its card is a preview of it', () {
    final parts = [const PlainPart('Read this '), _linkOf(summary, 'flutter.dev')];

    expect(_shownText(_postWith(parts, summary.attachments)), 'Read this',
        reason: 'The preview below the text already leads there');
    expect(_shownText(_postWith(parts, const [NativeAttachment('brand_new_card', {})])), contains('flutter.dev'),
        reason: 'A card that is no preview may not open the link, which would be lost');
  });

  test('Should keep a link in the middle of the text, even with its preview below', () {
    expect(summary.attachments.whereType<LinkPreview>(), isNotEmpty, reason: 'The recorded post shows a preview');
    expect(_shownText(summary), contains('flutter.dev'), reason: 'Dropping it would leave a hole in the sentence');
  });

  test('Should drop the link of a space when its card shows it', () {
    expect(spaceLink.url, startsWith('https://x.com/i/spaces/'), reason: 'The recorded post links to its space');
    expect(_shownText(space), isNot(contains('/i/spaces/')),
        reason: 'The space is in the card, so its link should not be repeated in the text');
  });

  test('Should not leave the line breaks after a dropped link that opens the text', () {
    // As https://x.com/ByBenre/status/2114010308008366271 shares its space
    final post = _postWith([spaceLink, const PlainPart("\n\nC'est tout de suite !")], space.attachments);

    expect(_shownText(post), "C'est tout de suite !",
        reason: 'The line breaks after the dropped link would show as empty lines above the text');
  });

  test('Should keep the link of a space when the card shows another link', () {
    const another = NativeAttachment('audiospace', {}, url: 'https://x.com/i/spaces/another');

    expect(_shownText(_postWith(space.text.parts, const [another])), contains('/i/spaces/'),
        reason: 'No card shows this space, so its link is the only way to it');
  });

  test('Should keep a single gap where a dropped link stood between two paragraphs', () {
    final parts = [const PlainPart('Live now\n\n'), spaceLink, const PlainPart('\n\n#tag')];

    expect(_shownText(_postWith(parts, space.attachments)), 'Live now\n\n#tag',
        reason: 'The gaps before and after the link would show as two empty paragraphs');
  });

  test('Should keep a single gap where a dropped link stood before a hashtag', () {
    final parts = [const PlainPart('Live now\n\n'), spaceLink, const PlainPart('\n\n'), const TagPart('tag')];

    expect(_shownText(_postWith(parts, space.attachments)), 'Live now\n\n#tag',
        reason: 'A hashtag after the gap should not bring the empty paragraphs back');
  });

  test('Should show no text when the post is only the link its card shows', () {
    expect(_shownText(_postWith([spaceLink], space.attachments)), isEmpty,
        reason: 'The card says it all, so the post should not keep an empty line above it');
  });
}
