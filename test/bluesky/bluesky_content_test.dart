import 'package:flutter_test/flutter_test.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/media.dart';
import 'package:quax/post/post.dart';
import 'package:quax/post/post_text.dart';
import 'package:quax/utils/json.dart';
import 'package:quax/bluesky/bluesky_parser.dart';
import 'package:quax/tweet/attachment_block.dart';
import 'package:quax/tweet/_media.dart';
import 'package:quax/tweet/tweet.dart';
import 'package:quax/tweet/unavailable_tweet.dart';

import '../tweet/pump_tweets.dart';
import 'bluesky_fixtures.dart';

/// The conversations of a thread recorded as in tool/record/bluesky_links.json, and the place of the opened post in them.
({List<Conversation> conversations, int opened}) _thread(String name) {
  final body = blueskyFixture(name);
  final conversations = parseBlueskyThread(body).conversations;
  return (conversations: conversations, opened: conversations.indexWhere((conversation) => conversation.id == body['thread']['post']['uri']));
}

Conversation _openedConversation(String name) {
  final (:conversations, :opened) = _thread(name);
  return conversations[opened];
}

Post _opened(String name) => _openedConversation(name).posts.single;

List<String> _mediaTypes(Post post) => [
  for (final media in post.media)
    switch (media) {
      Photo() => 'photo',
      Video(isGif: true) => 'gif',
      Video() => 'video',
    },
];

void main() {
  for (final (name, type) in [
    ('images', 'photo'),
    ('gallery', 'photo'),
    ('quote_gallery', 'photo'),
    ('quote_video', 'video'),
  ]) {
    testWidgets('Should show the media of $name', (tester) async {
      expect(_mediaTypes(_opened(name)), allOf(isNotEmpty, everyElement(type)), reason: 'Each media keeps its type');

      await pumpChains(tester, [_openedConversation(name)]);

      expect(find.byType(TweetMedia), findsWidgets, reason: 'The media of the post should show');
    });
  }

  test('Should tell a GIF from a video', () {
    expect(_mediaTypes(_opened('gif')), ['gif'], reason: 'A GIF loops by itself, without controls');
  });

  for (final name in ['link_article', 'link_publication', 'quote_link']) {
    testWidgets('Should show the card of $name', (tester) async {
      await pumpChains(tester, [_openedConversation(name)]);

      expect(find.byType(LinkCard), findsWidgets, reason: 'The link should show as a card');
    });
  }

  for (final name in ['quote', 'quote_gallery', 'quote_video', 'quote_link']) {
    testWidgets('Should show the quoted post of $name', (tester) async {
      await pumpChains(tester, [_openedConversation(name)]);

      expect(find.byWidgetPredicate((widget) => widget is TweetTile && widget.isQuotedTweet), findsWidgets,
          reason: 'The quoted post should show inside the other one');
    });
  }

  for (final name in ['quote_deleted', 'quote_blocked', 'quote_detached']) {
    testWidgets('Should say that the post is unavailable for $name', (tester) async {
      await pumpChains(tester, [_openedConversation(name)]);

      expect(find.byType(UnavailableTweetCard), findsOneWidget, reason: 'The post should not seem to quote nothing');
    });
  }

  for (final (name, path) in [
    ('shared_feed', RegExp(r'^/profile/did:plc:\w+/feed/\w+$')),
    ('shared_list', RegExp(r'^/profile/did:plc:\w+/lists/\w+$')),
    ('shared_starter_pack', RegExp(r'^/starter-pack/did:plc:\w+/\w+$')),
    ('shared_labeler', RegExp(r'^/profile/did:plc:\w+$')),
  ]) {
    testWidgets('Should show a card for $name', (tester) async {
      await pumpChains(tester, [_openedConversation(name)]);

      final card = tester.widget<LinkCard>(find.byType(LinkCard));
      expect(card.title, isNotEmpty, reason: 'The card should name what is shared');
      expect(Uri.parse(card.url!).path, matches(path), reason: 'The card should open the page of the Bluesky website');
    });
  }

  test('Should link a mention and a hashtag', () {
    expect(_opened('mention').text.parts.whereType<MentionPart>().map((mention) => mention.id),
        allOf(isNotEmpty, everyElement(startsWith('did:'))), reason: 'A mention opens the profile by its id');
    expect(_opened('hashtag').text.parts.whereType<TagPart>().map((tag) => tag.text), contains(startsWith('#')),
        reason: 'A hashtag can be tapped');
  });

  testWidgets('Should say that the post a reply answers was deleted', (tester) async {
    final (:conversations, :opened) = _thread('reply_to_deleted');

    expect(conversations[opened].posts.single.replyTo?.postId, startsWith('at://'),
        reason: 'It stays a reply, not the start of a conversation');

    await pumpChains(tester, conversations.sublist(0, opened));

    expect(find.byType(UnavailableTweetCard), findsOneWidget, reason: 'The deleted post keeps its place above');
  });

  test('Should show first what the author of a post went on to say', () {
    final body = blueskyFixture('thread_of_author');
    final root = body['thread'] as Json;
    for (final reply in jsonObjects(root['replies'])) {
      final isAuthor = reply['post']['author']['did'] == root['post']['author']['did'];
      reply['post']['likeCount'] = isAuthor ? 0 : 1000;
    }
    final conversations = parseBlueskyThread(body).conversations;
    final opened = conversations.indexWhere((conversation) => conversation.id == root['post']['uri']);
    final authors = conversations.skip(opened + 1).map((conversation) => conversation.posts.first.author.id).toList();
    final author = conversations[opened].posts.single.author.id;

    expect(authors.length, greaterThan(1), reason: 'Others replied too');
    expect(authors.first, author, reason: 'The thread of the author comes before the other replies, like on X');
  });

  test('Should read the link of a profile', () {
    final website = parseBlueskyProfile(blueskyFixture('profile_links')).website;

    expect(website?.url, startsWith('https://'), reason: 'The profile page shows and opens it like on X');
  });
}
