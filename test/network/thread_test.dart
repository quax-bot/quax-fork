import 'package:flutter_test/flutter_test.dart';
import 'package:quax/network/thread.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/post.dart';

Post _post(String id, {String by = 'author', String? to, int likes = 0}) => Post(
  id: id,
  author: Author(id: by, handle: by, name: by),
  replyTo: to == null ? null : ReplyTo(postId: to),
  counts: PostCounts(likes: likes),
);

List<List<String>> _idsOf(Iterable<Post> answers, {Iterable<Post> ancestors = const []}) => threadOf(
  _post('opened'),
  ancestors: ancestors,
  answers: answers,
).conversations.map((conversation) => conversation.posts.map((post) => post.id).toList()).toList();

void main() {
  test('Should show the posts it answers above the opened one', () {
    expect(_idsOf(const [], ancestors: [_post('first'), _post('second')]), [
      ['first'],
      ['second'],
      ['opened'],
    ], reason: 'A thread reads from the first post to the opened one');
  });

  test('Should show what the author went on to say before the most liked replies', () {
    final answers = [
      _post('few', by: 'a', to: 'opened', likes: 1),
      _post('many', by: 'b', to: 'opened', likes: 9),
      _post('more', to: 'opened'),
    ];
    expect(_idsOf(answers).skip(1), [
      ['more'],
      ['many'],
      ['few'],
    ], reason: 'The rest of the thread comes first, whatever its likes');
  });

  test('Should keep together the posts an author wrote one under the other', () {
    final answers = [
      _post('reply', by: 'a', to: 'opened'),
      _post('next', by: 'a', to: 'reply'),
      _post('other', by: 'b', to: 'reply'),
    ];
    expect(_idsOf(answers).skip(1), [
      ['reply', 'next'],
    ], reason: 'The answers of others to a reply show once it is opened');
  });
}
