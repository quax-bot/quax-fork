import 'package:quax/group/feed_cache.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/conversation_order.dart';
import 'package:quax/utils/iterables.dart';

/// Where the list of a feed stands in a chunk: the cursor of its next page, and its oldest post loaded.
typedef ChunkPosition = ({String? cursor, DateTime? oldest});

/// The list of a feed on screen, built from the cache of its chunks, and what it does not show yet.
class ShownFeed {
  /// The posts on screen, newest first.
  final List<Conversation> shown;

  /// The posts loaded but older than the frontier, shown once the pages above them are.
  final List<Conversation> held;

  final Set<String> hashes;

  /// The chunks already loaded, with the next page of the list in each: the refresh does not move them.
  final Map<String, ChunkPosition> positions;

  /// Grows at each rebuild, so that a next page asked before one is dropped.
  final int generation;

  const ShownFeed({
    this.shown = const [],
    this.held = const [],
    this.hashes = const {},
    this.positions = const {},
    this.generation = 0,
  });

  /// The chunk whose next page comes next: the one with the newest frontier.
  String? get nextPageChunk =>
      _withNextPage.sorted((a, b) => compareDates(b.value.oldest, a.value.oldest)).firstOrNull?.key;

  bool get hasMore => nextPageChunk != null;

  /// The list built again from the [cache] of the chunks.
  ShownFeed rebuild(Map<String, List<CachedPage>> cache) {
    final cached = {for (final hash in hashes) hash: cache[hash] ?? const <CachedPage>[]};
    final positions = {
      for (final entry in cached.entries.where((entry) => entry.value.isNotEmpty))
        entry.key: (cursor: entry.value.last.cursor, oldest: _oldestOf(entry.value.expand((page) => page.conversations))),
    };
    final posts = sortNewestFirst(unseenConversations(cached.values.expand((pages) => pages.expand((page) => page.conversations))));
    return _split(posts, positions, generation: generation + 1);
  }

  /// Adds the next [page] of [hash], unless the list was built again since it was asked at [askedAt].
  ShownFeed applyNextPage(String hash, PostPage page, {required int askedAt}) {
    final position = positions[hash];
    if (askedAt != generation || position == null) return this;
    final oldest = [position.oldest, _oldestOf(page.conversations)].nonNulls.sorted((a, b) => a.compareTo(b)).firstOrNull;
    final posts = sortNewestFirst(unseenConversations([...held, ...page.conversations], shown));
    final next = _split(
      posts,
      {...positions, hash: (cursor: page.nextCursor, oldest: oldest)},
      generation: generation,
    );
    return next._copy(shown: [...shown, ...next.shown]);
  }

  /// Follows the chunks the feed is made of now: the posts of a chunk gone stay, and those it held back show.
  ShownFeed withChunks(Set<String> hashes) {
    final kept = Map.fromEntries(positions.entries.where((entry) => hashes.contains(entry.key)));
    // A chunk gone may have set the frontier: the posts it held back show
    final released = _copy(hashes: hashes)._split(held, kept, generation: generation);
    return released._copy(shown: [...shown, ...released.shown]);
  }

  /// Shows the [posts] not older than the frontier, and holds the others.
  ShownFeed _split(
    List<Conversation> posts,
    Map<String, ChunkPosition> positions, {
    required int generation,
  }) {
    final frontier = _frontierOf(positions);
    bool showable(Conversation conversation) => frontier == null || !_isBefore(dateOf(conversation), frontier);
    return ShownFeed(
      shown: posts.where(showable).toList(),
      held: posts.where((conversation) => !showable(conversation)).toList(),
      hashes: hashes,
      positions: positions,
      generation: generation,
    );
  }

  Iterable<MapEntry<String, ChunkPosition>> get _withNextPage =>
      positions.entries.where((entry) => entry.value.cursor != null);

  ShownFeed _copy({
    List<Conversation>? shown,
    Set<String>? hashes,
    Map<String, ChunkPosition>? positions,
  }) => ShownFeed(
    shown: shown ?? this.shown,
    held: held,
    hashes: hashes ?? this.hashes,
    positions: positions ?? this.positions,
    generation: generation,
  );
}

/// The newest frontier among the chunks that still have pages: no post older than it shows.
DateTime? _frontierOf(Map<String, ChunkPosition> positions) => positions.values
    .where((position) => position.cursor != null)
    .map((position) => position.oldest)
    .nonNulls
    .sorted((a, b) => b.compareTo(a))
    .firstOrNull;

DateTime? _oldestOf(Iterable<Conversation> conversations) =>
    conversations.map(dateOf).nonNulls.sorted((a, b) => a.compareTo(b)).firstOrNull;

/// Whether a post of [time] is older than [frontier]. A post without date never is.
bool _isBefore(DateTime? time, DateTime frontier) => time != null && time.isBefore(frontier);
