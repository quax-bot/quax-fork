import 'package:flutter_test/flutter_test.dart';
import 'package:quax/bluesky/bluesky_client.dart';

import 'bluesky_fixtures.dart';

Map<String, dynamic> _reply(String key, String repliedDid) => {
  'uri': 'at://did:plc:bob/app.bsky.feed.post/$key',
  'author': {'did': 'did:plc:bob', 'handle': 'bob.bsky.social'},
  'record': {
    'text': 'Sure',
    'reply': {
      'parent': {'uri': 'at://$repliedDid/app.bsky.feed.post/1'},
    },
  },
};

void main() {
  final search = {
    'posts': [_reply('2', 'did:plc:alice'), _reply('3', 'did:plc:alice')],
  };

  test('Should tell whom the replies found answer', () async {
    final sent = answerAsBluesky({
      blueskySearchMethod: search,
      'app.bsky.actor.getProfiles': {
        'profiles': [
          {'did': 'did:plc:alice', 'handle': 'alice.bsky.social'},
        ],
      },
    });
    final page = await Bluesky.searchLatestPosts(['did:plc:bob'], includeReplies: true);
    final reply = page.conversations.first.posts.first;

    expect(reply.replyTo?.handle, 'alice.bsky.social', reason: 'The post shows whom it answers');
    expect(reply.replyTo?.postId, 'at://did:plc:alice/app.bsky.feed.post/1', reason: 'It opens the post answered');
    expect(sent, hasLength(2), reason: 'An account answered twice should be asked for once');
  });

  test('Should keep the replies when Bluesky does not tell whom they answer', () async {
    answerAsBluesky({blueskySearchMethod: search});
    final page = await Bluesky.searchLatestPosts(['did:plc:bob'], includeReplies: true);

    expect(page.conversations, hasLength(2), reason: 'The posts matter more than whom they answer');
  });
}
