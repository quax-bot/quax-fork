import 'package:flutter_test/flutter_test.dart';
import 'package:quax/bluesky/bluesky_network.dart';
import 'package:quax/network/profile_tab.dart';
import 'package:quax/post/author.dart';
import 'package:quax/utils/json.dart';

import 'bluesky_fixtures.dart';

String _uri(String key) => 'at://did:plc:alice/app.bsky.feed.post/$key';

Json _view(String key, {String? answers}) => {
  'uri': _uri(key),
  'author': {'did': 'did:plc:alice', 'handle': 'alice.bsky.social'},
  'record': {
    'text': key,
    if (answers != null) 'reply': {'parent': {'uri': _uri(answers)}},
  },
};

void main() {
  const alice = Author(id: 'did:plc:alice', handle: 'alice.bsky.social', name: 'Alice');
  final deleted = {r'$type': 'app.bsky.feed.defs#notFoundPost', 'uri': _uri('gone'), 'notFound': true};

  Future<List<List<String>>> threadsOf(ProfileTab tab, {required Json root, required Json parent}) async {
    answerAsBluesky({
      'app.bsky.feed.getAuthorFeed': {
        'feed': [
          {'post': _view('9', answers: '8'), 'reply': {'root': root, 'parent': parent}},
        ],
      },
    });
    final page = await const BlueskyNetwork().profilePosts(alice, tab)(null);
    return [for (final thread in page.conversations) thread.posts.map((post) => post.text.plain).toList()];
  }

  for (final tab in [ProfileTab.posts, ProfileTab.postsAndReplies]) {
    test('Should show above a reply the posts Bluesky sends with it, in the tab ${tab.name}', () async {
      final threads = await threadsOf(tab, root: _view('1'), parent: _view('8', answers: '7'));
      expect(threads, [['1', '8', '9']], reason: 'The start of the thread and the post above come with each reply');
    });
  }

  test('Should show a reply to a deleted post', () async {
    final threads = await threadsOf(ProfileTab.postsAndReplies, root: deleted, parent: deleted);
    expect(threads, [['9']], reason: 'Nothing is left of the post above');
  });
}
