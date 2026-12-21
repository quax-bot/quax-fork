import 'dart:math';

import 'package:flutter/material.dart';

/// Height of a post, as random as real posts but the same on every layout.
double postHeight(int id) => 80 + Random(id).nextInt(420).toDouble();

/// A feed whose new posts are inserted above the old head of the list, which stays the center of the scroll view.
class Feed extends StatefulWidget {
  final ScrollController controller;
  final List<int> initial;

  const Feed({super.key, required this.controller, required this.initial});

  @override
  State<Feed> createState() => FeedState();
}

class FeedState extends State<Feed> {
  final _centerKey = UniqueKey();
  // Newest first
  List<int> newer = [];
  late List<int> older = widget.initial;

  void prepend(List<int> posts) => setState(() => newer = [...posts, ...newer]);

  /// Moves the new posts into the main list once the user is at the very top, where both layouts look the same.
  void mergeAtTop() {
    setState(() {
      older = [...newer, ...older];
      newer = [];
    });
    widget.controller.jumpTo(0);
  }

  Widget _post(int id) => Container(
        key: ValueKey('post-$id'),
        height: postHeight(id),
        margin: const EdgeInsets.only(bottom: 4),
        color: Colors.primaries[id % Colors.primaries.length],
        alignment: Alignment.center,
        child: Text('$id', style: const TextStyle(fontSize: 32, color: Colors.white)),
      );

  @override
  Widget build(BuildContext context) => CustomScrollView(
        controller: widget.controller,
        center: _centerKey,
        slivers: [
          // Built in one block, so its height is exact before it is ever shown
          SliverToBoxAdapter(child: Column(children: newer.map(_post).toList())),
          SliverList.builder(key: _centerKey, itemCount: older.length, itemBuilder: (_, i) => _post(older[i])),
        ],
      );
}

/// Scrolls to the newest post, aiming at the top as it is known on each frame: the height of posts never laid out is
/// only estimated when the animation starts.
Future<void> scrollToNewest(ScrollController controller, TickerProvider vsync,
    {Duration duration = const Duration(milliseconds: 800)}) async {
  final start = controller.offset;
  final animation = AnimationController(vsync: vsync, duration: duration);
  final curve = CurvedAnimation(parent: animation, curve: Curves.easeInOut);
  animation.addListener(() {
    final top = controller.position.minScrollExtent;
    controller.jumpTo(start + (top - start) * curve.value);
  });
  await animation.forward();
  animation.dispose();
}
