import 'package:quax/network/post_loader.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/media.dart';
import 'package:quax/utils/paging.dart';

/// A photo or a video in a grid, and the post that opens from it.
class MediaGridItem {
  final Media media;
  final String postId;
  final String handle;

  /// Its place among the media of the post.
  final int mediaIndex;

  const MediaGridItem(this.media, {required this.postId, required this.handle, required this.mediaIndex});
}

extension MediaPages on PostLoader {
  /// Its pages, for a grid of the media. X ends its media by sending the last page again, with the same cursor.
  CursorPageFetcher<String, MediaGridItem> get mediaPages => (cursor) async {
    final page = await this(cursor);
    final isRepeated = cursor != null && page.nextCursor == cursor;
    return (
      items: isRepeated ? const <MediaGridItem>[] : mediaItemsOf(page.conversations),
      nextCursor: page.withoutDeadEnd(cursor).nextCursor,
    );
  };
}

/// The media of the posts themselves, not of the ones they share or quote.
List<MediaGridItem> mediaItemsOf(Iterable<Conversation> conversations) => [
  for (final post in conversations.expand((conversation) => conversation.posts))
    for (final (index, media) in post.media.indexed)
      if (media.pictureUrl != null) MediaGridItem(media, postId: post.id, handle: post.author.handle, mediaIndex: index),
];
