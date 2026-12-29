import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/network/trend.dart';
import 'package:quax/trends/trend_tile.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/skeleton_builder.dart';

class NetworkTrendsModel extends Store<List<Trend>> {
  final Future<List<Trend>> Function() _load;

  NetworkTrendsModel(this._load) : super([]);

  Future<void> load() => execute(_load);
}

/// The trends of a network where they are the same everywhere in the world.
class NetworkTrendsList extends StatefulWidget {
  final SocialNetwork network;
  final Future<List<Trend>> Function() load;
  final ScrollController scrollController;

  const NetworkTrendsList({super.key, required this.network, required this.load, required this.scrollController});

  @override
  State<NetworkTrendsList> createState() => _NetworkTrendsListState();
}

class _NetworkTrendsListState extends State<NetworkTrendsList> {
  late final _model = NetworkTrendsModel(widget.load);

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

  @override
  Widget build(BuildContext context) => SkeletonBuilder<NetworkTrendsModel, List<Trend>>(
    store: _model,
    onLoading: (_) => const TrendsSkeleton(),
    onError: (context, error) => FullPageErrorWidget(
      error: error,
      stackTrace: null,
      prefix: (l10n) => l10n.unable_to_load_the_trends_for_widget_place_name(widget.network.nameIn(l10n)),
      onRetry: _model.load,
    ),
    onState: (context, trends) => RefreshIndicator(
      onRefresh: _model.load,
      child: ListView.builder(
        controller: widget.scrollController,
        itemCount: trends.length,
        itemBuilder: (context, index) => TrendTile(network: widget.network, rank: index + 1, trend: trends[index]),
      ),
    ),
  );
}
