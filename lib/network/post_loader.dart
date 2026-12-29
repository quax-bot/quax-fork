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
}
