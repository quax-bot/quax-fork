import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/network/networks.dart';
import 'package:quax/network/post_loader.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/media.dart';
import 'package:quax/profile/media_grid/media_grid.dart';
import 'package:quax/profile/media_grid/media_grid_item.dart';
import 'package:quax/utils/paging.dart';

/// The photos of the posts of [author] that [load] gives, or their videos.
class ProfileMediaGrid extends StatefulWidget {
  final Author author;
  final PostLoader load;
  final bool photos;

  const ProfileMediaGrid({super.key, required this.author, required this.load, required this.photos});

  @override
  State<ProfileMediaGrid> createState() => _ProfileMediaGridState();
}

class _ProfileMediaGridState extends State<ProfileMediaGrid> {
  late final _paging = CursorPagingController<String, MediaGridItem>(
    (cursor) async {
      final page = await widget.load.mediaPages(cursor);
      return (
        items: page.items.where((item) => (item.media is Photo) == widget.photos).toList(),
        nextCursor: page.nextCursor,
      );
    },
  );

  @override
  void dispose() {
    _paging.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return MediaGrid(
      controller: _paging.pagingController,
      firstPageErrorPrefix: (l10n) => l10n.unable_to_load_the_tweets,
      newPageErrorPrefix: (l10n) => l10n.unable_to_load_the_next_page_of_tweets,
      profileUrl: profileUrlOf(widget.author),
      emptyMessage: widget.photos ? l10n.no_photos : l10n.no_videos,
    );
  }
}
