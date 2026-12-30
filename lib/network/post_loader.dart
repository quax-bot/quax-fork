import 'package:quax/post/conversation.dart';
import 'package:quax/utils/paging.dart';

/// Loads the pages of a list of posts, the first one without cursor. It can remember the pages it gave, so each list
/// has its own.
typedef PostLoader = Future<PostPage> Function(String? cursor);

extension PostPages on PostLoader {
  /// Its pages, for a paged list of posts.
  CursorPageFetcher<String, Conversation> get pages => (cursor) async {
    final page = (await this(cursor)).withoutDeadEnd(cursor);
    return (items: page.conversations, nextCursor: page.nextCursor);
  };

  /// Its posts, [count] pages at a time put in the order of [sort], for a network that does not sort them itself.
  PostLoader sortedBy(List<Conversation> Function(Iterable<Conversation> posts) sort, {required int count}) =>
      (cursor) async {
        final page = await _joined(cursor, count);
        return PostPage(sort(page.conversations), nextCursor: page.nextCursor, error: page.error);
      };

  /// The [count] pages from [cursor] as a single one.
  Future<PostPage> _joined(String? cursor, int count) async {
    final page = (await this(cursor)).withoutDeadEnd(cursor);
    if (count == 1 || page.nextCursor == null) return page;
    final next = await _joined(page.nextCursor, count - 1);
    return PostPage(
      [...page.conversations, ...next.conversations],
      nextCursor: next.nextCursor,
      error: page.error ?? next.error,
    );
  }
}
