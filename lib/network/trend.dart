import 'package:quax/network/post_loader.dart';

/// The trends of a network.
sealed class NetworkTrends {
  const NetworkTrends();
}

class WorldTrends extends NetworkTrends {
  final Future<List<Trend>> Function() load;

  const WorldTrends(this.load);
}

/// Trends that depend on a place the user picks.
class TrendsByPlace extends NetworkTrends {
  const TrendsByPlace();
}

/// A subject people talk about on a network.
class Trend {
  final String name;
  final int? postCount;
  final TrendTarget target;

  const Trend({required this.name, required this.postCount, required this.target});
}

/// Where the posts of a trend are.
sealed class TrendTarget {
  const TrendTarget();
}

class TrendSearch extends TrendTarget {
  final String query;

  const TrendSearch(this.query);
}

/// A feed of its own, for a network whose posts seldom hold the name of the trend.
class TrendFeed extends TrendTarget {
  final PostLoader Function() posts;

  const TrendFeed(this.posts);
}
