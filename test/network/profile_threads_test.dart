import 'package:flutter_test/flutter_test.dart';
import 'package:quax/network/profile_threads.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/post.dart';

Post _post(String id, {String? answers, String author = 'alice'}) => Post(
  id: id,
  author: Author(id: author, handle: author, name: author),
  replyTo: answers == null ? null : ReplyTo(postId: answers, handle: 'someone'),
);

PostsInContext _page(List<Post> posts, {Map<String, List<Post>> above = const {}, String? next}) =>
    (page: PostPage(posts.map(Conversation.of).toList(), nextCursor: next), above: above);

List<List<String>> _threads(PostPage page) => [
  for (final conversation in page.conversations) conversation.posts.map((post) => post.id).toList(),
];

void main() {
  test('Should show a thread in one piece, at the place of its latest post', () {
    final page = linkThreads(
      _page([_post('3', answers: '2'), _post('other'), _post('2', answers: '1'), _post('1')], next: 'next'),
    );

    expect(_threads(page), [['1', '2', '3'], ['other']], reason: 'Each post should show once, below the one it answers');
    expect(page.nextCursor, 'next', reason: 'The profile goes on');
  });

  test('Should show above each reply the post of someone else it answers', () {
    final question = _post('question', author: 'bob');
    final page = linkThreads(
      _page(
        [_post('b', answers: 'question'), _post('a', answers: 'question')],
        above: {'a': [question], 'b': [question]},
      ),
    );

    expect(_threads(page), [['question', 'b'], ['question', 'a']], reason: 'A reply makes no sense without it');
  });

  test('Should start a thread with its first post when some in between are missing', () {
    final page = linkThreads(
      _page([_post('9', answers: '8')], above: {'9': [_post('1'), _post('8', answers: '7')]}),
    );

    expect(_threads(page), [['1', '8', '9']], reason: 'X shows the start of the thread too');
  });

  test('Should show alone a reply whose post above is not known', () {
    expect(_threads(linkThreads(_page([_post('2', answers: '1')]))), [['2']], reason: 'The post above was deleted');
  });

  test('Should leave the pinned posts and the reposts alone', () {
    final repost = Post(id: 'repost', author: _post('').author, repostOf: _post('b', author: 'bob'));
    final posts = _page([repost, _post('2', answers: '1')]).page.conversations;
    final page = linkThreads((
      page: PostPage([Conversation.of(_post('1'), isPinned: true), ...posts]),
      above: const {},
    ));

    expect(_threads(page), [['1'], ['repost'], ['1', '2']], reason: 'The thread of a pinned post shows at its place');
    expect(page.conversations.first.isPinned, isTrue, reason: 'The post is pinned');
  });

  test('Should not repeat on the next pages the posts shown in a thread', () async {
    final pages = {
      null: _page([_post('3', answers: '2')], above: {'3': [_post('1'), _post('2', answers: '1')]}, next: 'second'),
      'second': _page([_post('2', answers: '1'), _post('1')], next: 'third'),
      'third': _page([_post('0')]),
    };
    final load = profileThreads((cursor) async => pages[cursor]!);

    expect(_threads(await load(null)), [['1', '2', '3']], reason: 'The thread shows whole');
    expect(_threads(await load('second')), [['0']], reason: 'A page with nothing new should not end the profile');
    expect(_threads(await load(null)), [['1', '2', '3']], reason: 'A profile loaded again starts over');
  });
}
