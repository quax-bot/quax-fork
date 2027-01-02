import 'package:flutter_test/flutter_test.dart';
import 'package:quax/mastodon/mastodon_client.dart';
import 'package:quax/mastodon/mastodon_network.dart';
import 'package:quax/network/profile_tab.dart';
import 'package:quax/post/author.dart';
import 'package:quax/utils/json.dart';

import 'mastodon_fixtures.dart';

Json _status(String id, {String? answers, String author = '1'}) => {
  'id': id,
  'account': {'id': author, 'acct': 'user$author'},
  'content': '<p>$id</p>',
  'in_reply_to_id': answers,
  'in_reply_to_account_id': answers == null ? null : '2',
};

void main() {
  const alice = Author(id: 'mastodon:1', handle: 'alice@mastodon.social', name: 'Alice');
  final posts = [_status('30', answers: '10'), _status('21', answers: '20'), _status('20')];

  setUp(Mastodon.forgetQuota);

  Future<List<List<String>>> repliesShown(Object? answered, {void Function(List<Uri> sent)? check}) async {
    final sent = answerAsMastodon(
      (uri) => switch (uri) {
        _ when uri.path.endsWith('/v1/statuses') => answered,
        _ when uri.queryParameters['pinned'] == 'true' => <Json>[],
        _ => posts,
      },
    );
    final page = await const MastodonNetwork().profilePosts(alice, ProfileTab.postsAndReplies)(null);
    check?.call(sent);
    return [for (final thread in page.conversations) thread.posts.map((post) => post.text.plain).toList()];
  }

  test('Should ask at once for the posts answered that the page does not hold', () async {
    final threads = await repliesShown([_status('10', author: '2')], check: (sent) {
      final asked = sent.where((uri) => uri.path.endsWith('/v1/statuses'));
      expect(asked.single.queryParametersAll['id[]'], ['10'], reason: 'The page already holds the post 20');
    });
    expect(threads, [['10', '30'], ['20', '21']], reason: 'Each reply shows below the post it answers');
  });

  test('Should still show the replies when the posts they answer fail to load', () async {
    final threads = await repliesShown(null);
    expect(threads, [['30'], ['20', '21']], reason: 'The profile should not fail for them');
  });
}
