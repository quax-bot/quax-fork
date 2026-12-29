import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/x_feed_chunk.dart';
import 'package:quax/client/x_timeline.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/post.dart';

import '../fixtures.dart';

Iterable<Post> _tweetsOf(PostPage page) => page.conversations.expand((conversation) => conversation.posts);

/// A page of the subscriptions feed of @FlutterDev and @dart_lang holding posts of both, over a closed period: the
/// latest posts can all come from one of them
PostPage _feedPage() {
  final feed = fixture('SearchTimeline', 'from-flutterdev-or-from-dart-lang-until-2026-06-01', unstable: true);
  return fixturesOf('SearchTimeline')
      .where((page) => page.sourceUrl == feed.sourceUrl)
      .map((page) => parsePostSearch(page.body))
      .firstWhere((page) => _tweetsOf(page).map((tweet) => tweet.author.id).toSet().length > 1);
}

UserSubscription _subscription(String id, String screenName) => UserSubscription(
    id: id,
    screenName: screenName,
    name: screenName,
    profileImageUrlHttps: null,
    verified: false,
    createdAt: DateTime(2026),
    inFeed: true);

/// The subscriptions of the authors of [page], with their handles changed by [handle]
List<SearchableSubscription> _authorsOf(PostPage page, {String Function(String screenName)? handle}) {
  final authors = {for (final tweet in _tweetsOf(page)) tweet.author.id: tweet.author.handle};
  return authors.entries.map((author) => _subscription(author.key, (handle ?? (name) => name)(author.value))).toList();
}

bool _hasUnrelatedPosts(PostPage page, List<SearchableSubscription> subscriptions) =>
    SharedSearchFeedChunk(subscriptions, (includeReplies: true, includeReposts: true)).hasUnrelatedPosts(page);

void main() {
  test('Should not flag a feed where every post comes from a subscription', () {
    final page = _feedPage();

    expect(_tweetsOf(page), isNotEmpty, reason: 'The recorded feed should hold posts to check');
    expect(_hasUnrelatedPosts(page, _authorsOf(page)), isFalse,
        reason: 'Posts of the subscriptions are what the feed is made of');
  });

  test('Should not flag a subscription whose handle was stored with another casing', () {
    final page = _feedPage();

    expect(_hasUnrelatedPosts(page, _authorsOf(page, handle: (name) => name.toLowerCase())), isFalse,
        reason: 'X handles are case-insensitive, so the casing stored at subscription time does not matter');
  });

  test('Should not flag an account that renamed itself since it was subscribed to', () {
    final page = _feedPage();

    expect(_hasUnrelatedPosts(page, _authorsOf(page, handle: (name) => 'old_$name')), isFalse,
        reason: 'The account is the same, only its stored handle is stale');
  });

  test('Should not check a chunk holding a keyword subscription', () {
    final page = _feedPage();
    final oneAuthor = _authorsOf(page).take(1).toList();
    final keyword = SearchSubscription(id: 'flutter', createdAt: DateTime(2026));

    expect(_hasUnrelatedPosts(page, oneAuthor), isTrue,
        reason: 'Without the keyword, the posts of the other author do not belong to the chunk');
    expect(_hasUnrelatedPosts(page, [...oneAuthor, keyword]), isFalse,
        reason: 'A keyword matches posts from anyone, so any author can legitimately show up');
  });

  test('Should flag a post from someone the user is not subscribed to', () {
    final page = _feedPage();
    final subscriptions = _authorsOf(page);
    const stranger = Author(id: '1', name: 'Stranger', handle: 'stranger');
    final withStranger = PostPage([
      ...page.conversations,
      Conversation.of(const Post(id: '2', author: stranger)),
    ]);

    expect(_hasUnrelatedPosts(withStranger, subscriptions), isTrue,
        reason: 'A post from an account outside the subscriptions is the bug of X the warning is about');
  });
}
