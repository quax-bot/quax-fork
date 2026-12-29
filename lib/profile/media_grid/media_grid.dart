import 'package:extended_image/extended_image.dart';
import 'package:flutter/scheduler.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/constants.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/post/media.dart';
import 'package:quax/profile/media_grid/gif_playback_gate.dart';
import 'package:quax/profile/media_grid/media_grid_content.dart';
import 'package:quax/profile/media_grid/media_grid_item.dart';
import 'package:quax/profile/media_grid/media_grid_skeleton.dart';
import 'package:quax/status_arguments.dart';
import 'package:quax/tweet/_media.dart';
import 'package:quax/tweet/video_controller_pool.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/paged_results.dart';
import 'package:quax/ui/skeleton.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:visibility_detector/visibility_detector.dart';

class MediaGrid extends StatefulWidget {
  final PagingController<int, MediaGridItem> controller;
  final ErrorPrefix firstPageErrorPrefix;
  final ErrorPrefix newPageErrorPrefix;
  final String emptyMessage;

  final String? profileUrl;

  const MediaGrid({
    super.key,
    required this.controller,
    required this.firstPageErrorPrefix,
    required this.newPageErrorPrefix,
    required this.emptyMessage,
    this.profileUrl,
  });

  @override
  State<MediaGrid> createState() => _MediaGridState();
}

class _MediaGridState extends State<MediaGrid> with AutomaticKeepAliveClientMixin<MediaGrid> {
  @override
  bool get wantKeepAlive => true;

  late final GifPlaybackGate _gifGate;

  @override
  void initState() {
    super.initState();
    _gifGate = GifPlaybackGate(maxConcurrent: context.read<VideoControllerPool>().maxSize);
  }

  @override
  void dispose() {
    _gifGate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    var columns = PrefService.of(context).get<int>(optionMediaGridColumns) ?? 3;

    return RefreshIndicator(
      onRefresh: () async => widget.controller.refresh(),
      child: PagingListener<int, MediaGridItem>(
        controller: widget.controller,
        builder: (context, state, fetchNextPage) => FadeFromSkeleton(
          loading: state.status == PagingStatus.loadingFirstPage,
          child: PagedMasonryGridView<int, MediaGridItem>.count(
            state: state,
            fetchNextPage: fetchNextPage,
            padding: EdgeInsets.fromLTRB(2, 2, 2, 2 + MediaQuery.paddingOf(context).bottom),
            crossAxisCount: columns,
            mainAxisSpacing: 2,
            crossAxisSpacing: 2,
            addAutomaticKeepAlives: false,
            showNewPageErrorIndicatorAsGridChild: false,
            builderDelegate: pagedBuilderDelegate(
              itemBuilder: (context, item, index) => _MediaGridTile(item: item, gifGate: _gifGate),
              firstPageSkeleton: const SkeletonPage(MediaGridSkeleton(), count: 1),
              newPageSkeleton: const AspectRatio(aspectRatio: 1, child: LoadingSkeleton(child: Bone(uniRadius: 8))),
              firstPageErrorPrefix: widget.firstPageErrorPrefix,
              newPageErrorPrefix: widget.newPageErrorPrefix,
              profileUrl: widget.profileUrl,
              onRetry: fetchNextPage,
              empty: Center(child: Text(widget.emptyMessage)),
            ),
          ),
        ),
      ),
    );
  }
}

class _MediaGridTile extends StatefulWidget {
  final MediaGridItem item;
  final GifPlaybackGate gifGate;

  const _MediaGridTile({required this.item, required this.gifGate});

  @override
  State<_MediaGridTile> createState() => _MediaGridTileState();
}

class _MediaGridTileState extends State<_MediaGridTile> {
  bool _showMedia = false;

  @override
  void initState() {
    super.initState();

    var disableAutoload = PrefService.of(context, listen: false).get<bool>(optionMediaDisableAutoload) ?? false;
    if (disableAutoload) {
      cachedImageExists(widget.item.media.pictureUrl!).then((value) {
        if (mounted) {
          setState(() {
            _showMedia = value;
          });
        }
      });
    } else {
      _showMedia = true;
    }
  }

  String _semanticLabel(MediaGridItem item) {
    return item.media.description ?? switch (item.media) {
      Photo() => L10n.of(context).image,
      Video(isGif: true) => 'GIF',
      Video() => L10n.of(context).video,
    };
  }

  void _openTweet() {
    openStatus(
      context,
      StatusScreenArguments(
        id: widget.item.postId,
        handle: widget.item.handle,
        initialMediaIndex: widget.item.mediaIndex,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;

    Widget body;
    if (_showMedia) {
      body = Semantics(
        button: true,
        label: _semanticLabel(item),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _openTweet,
          child: switch (item.media) {
            Video(isGif: true) => _GifGridCell(item: item, gate: widget.gifGate),
            _ => MediaGridContent(item),
          },
        ),
      );
    } else {
      body = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _showMedia = true),
        child: Container(
          color: Colors.black26,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(8),
          child: Text(
            L10n.of(context).tap_to_show_getMediaType_item_type(mediaTypeOf(item.media)),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return AspectRatio(
      aspectRatio: item.media.aspectRatio ?? 1,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: body,
      ),
    );
  }
}

/// A grid GIF cell that animates only while the shared [GifPlaybackGate] grants
/// it one of the limited playback slots; otherwise it shows a static thumbnail.
class _GifGridCell extends StatefulWidget {
  final MediaGridItem item;
  final GifPlaybackGate gate;

  const _GifGridCell({required this.item, required this.gate});

  @override
  State<_GifGridCell> createState() => _GifGridCellState();
}

class _GifGridCellState extends State<_GifGridCell> {
  final Key _visibilityKey = UniqueKey();

  @override
  void initState() {
    super.initState();
    widget.gate.addListener(_onGrantsChanged);
  }

  void _onGrantsChanged() {
    if (!mounted) return;
    // The gate can notify from another cell's dispose(), i.e. while the tree is
    // locked during the build/finalize phase — calling setState() then throws.
    // Defer the rebuild to after the frame in that case.
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  @override
  void dispose() {
    widget.gate.removeListener(_onGrantsChanged);
    widget.gate.forget(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return VisibilityDetector(
      key: _visibilityKey,
      onVisibilityChanged: (info) => widget.gate.report(this, info.visibleFraction),
      child: MediaGridContent(widget.item, playsGif: widget.gate.isGranted(this)),
    );
  }
}
