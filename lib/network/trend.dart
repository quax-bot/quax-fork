import 'package:quax/search/search_query.dart';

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

/// A subject people talk about on a network, with the search it opens.
class Trend {
  final String name;
  final int? postCount;
  final SearchQuery search;

  const Trend({required this.name, required this.postCount, required this.search});
}
