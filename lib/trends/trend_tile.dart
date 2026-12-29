import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/network/trend.dart';
import 'package:quax/search/search_arguments.dart';
import 'package:quax/trends/trend_feed_screen.dart';
import 'package:quax/ui/locale_fallback.dart';
import 'package:quax/ui/skeleton.dart';
import 'package:skeletonizer/skeletonizer.dart';

const _nameStyle = TextStyle(fontSize: 15);

/// A trend of a network, with its place in the list.
class TrendTile extends StatelessWidget {
  final SocialNetwork network;
  final int rank;
  final Trend trend;

  const TrendTile({super.key, required this.network, required this.rank, required this.trend});

  void _open(BuildContext context) => switch (trend.target) {
    TrendSearch(:final query) => openSearch(
      context,
      SearchArguments(network, null, query: query),
    ),
    TrendFeed(:final posts) => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TrendFeedScreen(name: trend.name, load: posts())),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final count = trend.postCount;
    return ListTile(
      dense: true,
      leading: Text('$rank'),
      title: Text(trend.name, style: _nameStyle),
      subtitle: count == null
          ? null
          : Text(L10n.of(context).tweets_number(count, NumberFormat.compact(locale: formattingLocale()).format(count))),
      onTap: () => _open(context),
    );
  }
}

class TrendsSkeleton extends StatelessWidget {
  const TrendsSkeleton({super.key});

  @override
  Widget build(BuildContext context) => SkeletonPage(
    ListTile(
      dense: true,
      leading: const Text('00'),
      title: Text(BoneMock.title, style: _nameStyle),
      subtitle: Text(BoneMock.time),
    ),
  );
}
