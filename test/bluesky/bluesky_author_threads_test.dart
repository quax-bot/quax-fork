import 'package:flutter_test/flutter_test.dart';
import 'package:quax/bluesky/bluesky_author_threads.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/utils/json.dart';

import 'bluesky_fixtures.dart';

String _uri(String key) => 'at://did:plc:alice/app.bsky.feed.post/$key';

Json _view(String key, {String? parent, String author = 'alice'}) => {
  'uri': _uri(key),
  'author': {'did': 'did:plc:$author', 'handle': '$author.bsky.social'},
  'indexedAt': '2026-12-01T12:00:00Z',
  'record': {
    'text': key,
    'createdAt': '2026-12-01T12:00:00Z',
    if (parent != null) 'reply': {'parent': {'uri': _uri(parent)}},
  },
};

Json _post(String key) => {'post': _view(key)};

Json _reply(String key, {required Json parent, required Json root}) => {
  'post': _view(key, parent: (parent['uri'] as String).split('/').last),
  'reply': {'parent': parent, 'root': root},
};

List<List<String>> _threads(PostPage page) => [
  for (final conversation in page.conversations)
    conversation.posts.map((post) => (post.repostOf ?? post).text.plain).toList(),
];

void main() {
  final root = _view('1');

  test('Should show a thread in one piece, at the place of its latest post', () {
    final page = groupBlueskyThreads({
      'cursor': 'next',
      'feed': [
        _reply('3', parent: _view('2', parent: '1'), root: root),
        _post('other'),
        _reply('2', parent: root, root: root),
        _post('1'),
      ],
    });

    expect(_threads(page), [['1', '2', '3'], ['other']], reason: 'Each post should show once, below the one it answers');
    expect(page.nextCursor, 'next', reason: 'The profile goes on');
  });

  test('Should start a thread with its first post when some in between are on the next page', () {
    final page = groupBlueskyThreads({
      'feed': [_reply('9', parent: _view('8', parent: '7'), root: root)],
    });

    expect(_threads(page), [['1', '8', '9']], reason: 'Bluesky sends the start of the thread with each reply');
  });

  test('Should not repeat on the next page the posts shown in a thread', () async {
    answerAsBluesky({
      'app.bsky.feed.getAuthorFeed': {
        'cursor': 'next',
        'feed': [_reply('2', parent: root, root: root)],
      },
    });
    final load = blueskyAuthorThreads('did:plc:alice');
    final first = await load(null);
    answerAsBluesky({'app.bsky.feed.getAuthorFeed': {'feed': [_post('1'), _post('0')]}});

    expect(_threads(first), [['1', '2']], reason: 'The thread shows whole');
    expect(_threads(await load('next')), [['0']], reason: 'Its first post already showed');
    expect(_threads(await load(null)), [['1'], ['0']], reason: 'A profile loaded again starts over');
  });

  test('Should leave the pinned posts and the reposts alone', () {
    final page = groupBlueskyThreads({
      'feed': [
        {..._post('1'), 'reason': {r'$type': 'app.bsky.feed.defs#reasonPin'}},
        {
          'post': _view('b', author: 'bob'),
          'reason': {r'$type': 'app.bsky.feed.defs#reasonRepost', 'by': {'did': 'did:plc:alice', 'handle': 'alice'}},
        },
        _reply('2', parent: root, root: root),
      ],
    });

    expect(_threads(page), [['1'], ['b'], ['1', '2']], reason: 'The thread of a pinned post still shows at its place');
    expect(page.conversations.first.isPinned, isTrue, reason: 'The post is pinned');
  });

  test('Should show a reply to a deleted post', () {
    final deleted = {r'$type': 'app.bsky.feed.defs#notFoundPost', 'uri': _uri('1'), 'notFound': true};
    final page = groupBlueskyThreads({'feed': [_reply('2', parent: deleted, root: deleted)]});

    expect(_threads(page), [['2']], reason: 'Nothing is left of the post above');
  });
}
