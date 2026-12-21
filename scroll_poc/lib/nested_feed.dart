import 'package:flutter/material.dart';
import 'package:scroll_poc/feed.dart';

/// The list of a feed as QuaX lays it out: inside a NestedScrollView under a floating app bar. The posts above the pin
/// are built in one block, so their height is exact; the pin is the center of the inner scroll view.
class NestedFeed extends StatefulWidget {
  final ScrollController outer;
  final List<int> initial;

  const NestedFeed({super.key, required this.outer, required this.initial});

  @override
  State<NestedFeed> createState() => NestedFeedState();
}

class NestedFeedState extends State<NestedFeed> with TickerProviderStateMixin {
  final nestedKey = GlobalKey<NestedScrollViewState>();
  final viewportKey = GlobalKey();
  late List<int> posts = widget.initial;
  int pin = 0;

  ScrollController get inner => nestedKey.currentState!.innerController;

  /// New posts come above the head of the list: the pin stays on the same post.
  void prepend(List<int> news) => setState(() {
        posts = [...news, ...posts];
        pin += news.length;
      });

  /// The first post whose top is on the screen, with that top, relative to the inner viewport.
  (int, double) topPost() {
    final viewport = viewportKey.currentContext!.findRenderObject() as RenderBox;
    final shown = [
      for (final (index, id) in posts.indexed)
        if (_box(id) case final box? when box.attached) (index, box.localToGlobal(Offset.zero, ancestor: viewport).dy),
    ].where((p) => p.$2 >= 0 && p.$2 < viewport.size.height).toList()
      ..sort((a, b) => a.$2.compareTo(b.$2));
    return shown.first;
  }

  final Map<int, GlobalKey> _keys = {};

  RenderBox? _box(int id) => _keys[id]?.currentContext?.findRenderObject() as RenderBox?;

  /// The posts laid out, top to bottom, with their top relative to the inner viewport.
  List<(int, double)> laidOut() {
    final viewport = viewportKey.currentContext!.findRenderObject() as RenderBox;
    return [
      for (final id in posts)
        if (_box(id) case final box? when box.attached) (id, box.localToGlobal(Offset.zero, ancestor: viewport).dy),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
  }

  /// Moves the pin on the post at the top, in the same call as the jump that keeps it at the same pixel.
  void reanchorOnTop() {
    final (index, y) = topPost();
    setState(() => pin = index);
    inner.jumpTo(-y);
  }

  Widget _post(int id) => Container(
        key: _keys.putIfAbsent(id, GlobalKey.new),
        height: postHeight(id),
        margin: const EdgeInsets.only(bottom: 4),
        color: Colors.primaries[id % Colors.primaries.length],
        alignment: Alignment.center,
        child: Text('$id', style: const TextStyle(fontSize: 32, color: Colors.white)),
      );

  @override
  Widget build(BuildContext context) => NestedScrollView(
        key: nestedKey,
        controller: widget.outer,
        floatHeaderSlivers: true,
        headerSliverBuilder: (context, _) => [
          const SliverAppBar(title: Text('Feed'), floating: true, snap: true),
        ],
        body: CustomScrollView(
          key: viewportKey,
          // A new key at each move of the pin: the old list would keep the offsets of its children, and correct the scroll
          center: ValueKey('pin-$pin'),
          slivers: [
            SliverToBoxAdapter(child: Column(children: posts.take(pin).map(_post).toList())),
            SliverList.builder(
              key: ValueKey('pin-$pin'),
              itemCount: posts.length - pin,
              itemBuilder: (_, i) => _post(posts[pin + i]),
            ),
          ],
        ),
      );
}

