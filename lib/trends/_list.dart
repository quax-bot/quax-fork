import 'package:dart_twitter_api/twitter_api.dart' show Trends;
import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/client/x_network.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/network/trend.dart';
import 'package:quax/search/search_query.dart';
import 'package:quax/trends/trend_tile.dart';
import 'package:quax/trends/trends_model.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/skeleton_builder.dart';

class TrendsList extends StatefulWidget {
  final ScrollController scrollController;

  const TrendsList({super.key, required this.scrollController});

  @override
  State<TrendsList> createState() => _TrendsListState();
}

class _TrendsListState extends State<TrendsList> {
  @override
  Widget build(BuildContext context) {
    var model = context.read<TrendsModel>();

    return SkeletonBuilder<TrendsModel, List<Trends>>(
      store: model,
      onError: (context, e) => TripleBuilder<UserTrendLocationModel, UserTrendLocations>(
        store: context.read<UserTrendLocationModel>(),
        builder: (context, triple) {
          return FullPageErrorWidget(
            error: e,
            stackTrace: null,
            prefix: (l10n) =>
                l10n.unable_to_load_the_trends_for_widget_place_name(triple.state.active.name ?? ''),
            onRetry: () => model.loadTrends(),
          );
        },
      ),
      onLoading: (_) => const TrendsSkeleton(),
      onState: (context, state) {
        if (state.isEmpty) {
          // TODO: Empty state
          return Container();
        }

        var trends = state[0].trends;
        if (trends == null) {
          return Text(
            L10n.of(context).there_were_no_trends_returned_this_is_unexpected_please_report_as_a_bug_if_possible,
          );
        }

        return RefreshIndicator(
            onRefresh: () async {
              model.loadTrends();
            },
            child: ListView.builder(
              controller: widget.scrollController,
              itemCount: trends.length,
              itemBuilder: (context, index) {
                final trend = trends[index];
                return TrendTile(
                  network: const XNetwork(),
                  rank: index + 1,
                  trend: Trend(
                    name: trend.name ?? '',
                    postCount: trend.tweetVolume,
                    search: SearchQuery(Uri.decodeQueryComponent(trend.query ?? '')),
                  ),
                );
              },
            ));
      },
    );
  }
}
