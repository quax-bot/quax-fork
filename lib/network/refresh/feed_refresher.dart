import 'package:quax/network/feed_chunk.dart';
import 'package:quax/network/refresh/refresh_errors.dart';
import 'package:quax/post/conversation.dart';

/// When its network last answered a chunk, and when it was last asked for. A chunk without times was never asked for.
typedef RefreshTimes = ({DateTime? refreshedAt, DateTime attemptedAt});

/// The chunks of the feeds, by feed.
typedef ChunksByFeed = Map<String, List<FeedChunk>>;

/// Each chunk of [feeds] by its hash, once.
Map<String, FeedChunk> chunksByHash(ChunksByFeed feeds) => {
  for (final chunk in feeds.values.expand((chunks) => chunks)) chunk.hash: chunk,
};

/// A chunk not refreshed nor tried for this long is late.
const lateAfter = Duration(minutes: 10);

/// Whether a chunk with [times] should be refreshed now. A chunk that just failed waits like one just refreshed.
bool isLate(RefreshTimes? times, DateTime now) => times == null || !_isRecent(times.attemptedAt, now);

/// Whether [time] is less than [lateAfter] ago. A time in the future comes from a clock set back.
bool _isRecent(DateTime time, DateTime now) => !time.isAfter(now) && now.difference(time) < lateAfter;

/// How a network refreshes its chunks of the feeds: which ones to ask for, when, and as whom. It only knows the chunks
/// of its own network.
abstract class FeedRefresher {
  final FeedRefreshHost host;

  const FeedRefresher(this.host);

  /// Called once, before anything else.
  void start() {}

  /// Called with the chunks of the network, at first and each time the feeds change.
  void feedsRead(ChunksByFeed feeds) {}

  void appShown() {}

  void appHidden() {}

  /// The user touched the screen.
  void userActive() {}

  /// A feed shows while [FeedRefreshHost.isRunning], by itself or with the app: refreshes it if it is late.
  void feedShown();

  /// The user pulled a feed made of [chunks], one at least. Returns once the posts are in the cache, telling whether
  /// something answered.
  Future<bool> pull(Map<String, FeedChunk> chunks);

  /// Sends the request of [failure] again. Returns null when there is nothing left to ask.
  Future<bool>? retry(RefreshFailure failure);

  /// Whether [hash] may still load, so that the screen waits for it.
  bool canLoad(String hash) => true;

  /// Whether the network needs an account of the user, so that the errors of the accounts matter to its chunks.
  bool get needsAccount => false;

  /// How many accounts of the user it sends its requests with.
  int get accountCount => 0;

  /// The error that tells that an account is needed.
  Object? get missingAccount => null;

  void destroy() {}
}

/// What the refreshers of all the networks share.
abstract interface class FeedRefreshHost {
  /// Whether the app is on screen, and its feeds are known.
  bool get isRunning;

  DateTime now();

  /// The feed on screen, if any.
  String? get shownFeedId;

  /// When each chunk was refreshed, by hash.
  Map<String, RefreshTimes> get times;

  /// The requests on their way by chunk, telling whether the network answered.
  Map<String, Future<bool>> get requests;

  RefreshErrors get errors;

  /// Runs [request], the only one of [chunk] until it ends.
  Future<bool> run(FeedChunk chunk, Future<bool> Function() request);

  /// Notes the answer to [chunk], and stores its posts.
  Future<void> noteAnswer(FeedChunk chunk, PostPage page);

  /// Notes that the network did not answer [chunk], which then goes behind the others, unless it only asked to wait.
  void noteAttempt(FeedChunk chunk, Object error);

  /// Tells the screens what changed.
  void publish();
}
