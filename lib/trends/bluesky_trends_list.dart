import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/bluesky/bluesky_client.dart';
import 'package:quax/bluesky/bluesky_feed_screen.dart';
import 'package:quax/bluesky/bluesky_trend.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/trends/trend_tile.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/skeleton_builder.dart';

class BlueskyTrendsModel extends Store<List<BlueskyTrend>> {
  BlueskyTrendsModel() : super([]);

  Future<void> load() => execute(Bluesky.getTrends);
}

/// The trends of Bluesky, the same everywhere in the world.
class BlueskyTrendsList extends StatefulWidget {
  final ScrollController scrollController;

  const BlueskyTrendsList({super.key, required this.scrollController});

  @override
  State<BlueskyTrendsList> createState() => _BlueskyTrendsListState();
}

class _BlueskyTrendsListState extends State<BlueskyTrendsList> {
  final _model = BlueskyTrendsModel();

  @override
  void initState() {
    super.initState();
    _model.load();
  }

  @override
  void dispose() {
    _model.destroy();
    super.dispose();
  }

  void _open(BlueskyTrend trend) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => BlueskyFeedScreen(name: trend.name, uri: trend.feedUri)),
  );

  @override
  Widget build(BuildContext context) => SkeletonBuilder<BlueskyTrendsModel, List<BlueskyTrend>>(
    store: _model,
    onLoading: (_) => const TrendsSkeleton(),
    onError: (context, error) => FullPageErrorWidget(
      error: error,
      stackTrace: null,
      prefix: (l10n) => l10n.unable_to_load_the_trends_for_widget_place_name(L10n.of(context).bluesky),
      onRetry: _model.load,
    ),
    onState: (context, trends) => RefreshIndicator(
      onRefresh: _model.load,
      child: ListView.builder(
        controller: widget.scrollController,
        itemCount: trends.length,
        itemBuilder: (context, index) => TrendTile(
          rank: index + 1,
          name: trends[index].name,
          postCount: trends[index].postCount,
          onTap: () => _open(trends[index]),
        ),
      ),
    ),
  );
}
