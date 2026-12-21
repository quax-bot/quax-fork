import 'package:quax/client/client.dart';
import 'package:quax/group/feed_cache.dart';
import 'package:quax/utils/iterables.dart';

/// Past this count, the pill says "20+".
const maxPillCount = 20;

/// Where the list of a feed stands in a chunk: the cursor of its next page, and its oldest post loaded.
typedef ChunkPosition = ({String? cursor, DateTime? oldest});

/// The list of a feed on screen, built from the cache of its chunks, and what it does not show yet.
class ShownFeed {
  /// The posts on screen, newest first.
  final List<TweetChain> shown;

  /// The posts loaded but older than the frontier, shown once the pages above them are.
  final List<TweetChain> held;

  final Set<String> hashes;

  /// The chunks already loaded, with the next page of the list in each: the refresh does not move them.
  final Map<String, ChunkPosition> positions;

  /// The posts first pages added to the cache since the list was built, and that it does not show.
  final Set<String> newIds;

  /// Grows at each rebuild, so that a next page asked before one is dropped.
  final int generation;

  const ShownFeed({
    this.shown = const [],
    this.held = const [],
    this.hashes = const {},
    this.positions = const {},
    this.newIds = const {},
    this.generation = 0,
  });

  /// The number of new posts the pill tells, 0 when it hides.
  int get pillCount => newIds.length;

  /// The chunk whose next page comes next: the one with the newest frontier.
  String? get nextPageChunk =>
      _withNextPage.sorted((a, b) => _compareTimes(b.value.oldest, a.value.oldest)).firstOrNull?.key;

  bool get hasMore => nextPageChunk != null;

  /// The list built again from the [cache] of the chunks.
  ShownFeed rebuild(Map<String, List<CachedPage>> cache) {
    final cached = {for (final hash in hashes) hash: cache[hash] ?? const <CachedPage>[]};
    final positions = {
      for (final entry in cached.entries.where((entry) => entry.value.isNotEmpty))
        entry.key: (cursor: entry.value.last.cursor, oldest: _oldestOf(entry.value.expand((page) => page.chains))),
    };
    final posts = sortChainsNewestFirst(unseenChains(cached.values.expand((pages) => pages.expand((p) => p.chains))));
    return _split(posts, positions, generation: generation + 1, newIds: const {});
  }

  /// Notes the posts a write added to the cache of [hash]. Only first pages count for the pill.
  ShownFeed onChunkStored(ChunkStored event) {
    if (event.kind != ChunkStoredKind.firstPage || !hashes.contains(event.hash)) return this;
    final known = {...shown.map((chain) => chain.id), ...held.map((chain) => chain.id)};
    return _copy(newIds: {...newIds, ...event.addedIds.where((id) => !known.contains(id))});
  }

  /// Adds the next [page] of [hash], unless the list was built again since it was asked at [askedAt].
  ShownFeed applyNextPage(String hash, TweetStatus page, {required int askedAt}) {
    final position = positions[hash];
    if (askedAt != generation || position == null) return this;
    final oldest = [position.oldest, _oldestOf(page.chains)].nonNulls.sorted((a, b) => a.compareTo(b)).firstOrNull;
    final cursor = page.chains.isEmpty ? null : page.cursorBottom;
    final posts = sortChainsNewestFirst(unseenChains([...held, ...page.chains], shown));
    final next = _split(
      posts,
      {...positions, hash: (cursor: cursor, oldest: oldest)},
      generation: generation,
      newIds: newIds,
    );
    return next._copy(shown: [...shown, ...next.shown]);
  }

  /// Follows the chunks the feed is made of now: the posts of a chunk gone stay, and those it held back show.
  ShownFeed withChunks(Set<String> hashes) {
    final kept = Map.fromEntries(positions.entries.where((entry) => hashes.contains(entry.key)));
    // A chunk gone may have set the frontier: the posts it held back show
    final released = _copy(hashes: hashes)._split(held, kept, generation: generation, newIds: newIds);
    return released._copy(shown: [...shown, ...released.shown]);
  }

  /// Shows the [posts] not older than the frontier, and holds the others.
  ShownFeed _split(
    List<TweetChain> posts,
    Map<String, ChunkPosition> positions, {
    required int generation,
    required Set<String> newIds,
  }) {
    final frontier = _frontierOf(positions);
    bool showable(TweetChain chain) => frontier == null || !_isBefore(_timeOf(chain), frontier);
    return ShownFeed(
      shown: posts.where(showable).toList(),
      held: posts.where((chain) => !showable(chain)).toList(),
      hashes: hashes,
      positions: positions,
      newIds: newIds,
      generation: generation,
    );
  }

  Iterable<MapEntry<String, ChunkPosition>> get _withNextPage =>
      positions.entries.where((entry) => entry.value.cursor != null);

  ShownFeed _copy({
    List<TweetChain>? shown,
    Set<String>? hashes,
    Map<String, ChunkPosition>? positions,
    Set<String>? newIds,
  }) => ShownFeed(
    shown: shown ?? this.shown,
    held: held,
    hashes: hashes ?? this.hashes,
    positions: positions ?? this.positions,
    newIds: newIds ?? this.newIds,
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

DateTime? _oldestOf(Iterable<TweetChain> chains) =>
    chains.map(_timeOf).nonNulls.sorted((a, b) => a.compareTo(b)).firstOrNull;

DateTime? _timeOf(TweetChain chain) => chain.tweets.firstOrNull?.createdAt;

/// Whether a post of [time] is older than [frontier]. A post without date never is.
bool _isBefore(DateTime? time, DateTime frontier) => time != null && time.isBefore(frontier);

int _compareTimes(DateTime? a, DateTime? b) => (a ?? DateTime(0)).compareTo(b ?? DateTime(0));
