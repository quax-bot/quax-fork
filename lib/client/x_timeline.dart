import 'package:quax/catcher/exceptions.dart';
import 'package:quax/client/x_ids.dart';
import 'package:quax/client/x_post.dart';
import 'package:quax/client/x_user.dart';
import 'package:quax/community/community.dart';
import 'package:quax/lists/x_list.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/post.dart';
import 'package:quax/utils/iterables.dart';
import 'package:quax/utils/json.dart';
import 'package:quax/utils/paging.dart';

// Reads the timelines X answers: lists of instructions, which add entries. An entry holds a post, a module of several
// posts, or the cursor of the next page.

/// Reads a TweetDetail body: the post asked for, with the ones it answers and its replies.
PostPage parsePostDetail(Json body) {
  final instructions = _instructionsOf(body['data']?['threaded_conversation_with_injections_v2']);
  return PostPage(
    _addedEntries(instructions).expand(_detailConversations).toList(),
    nextCursor: _cursorUnlessEnded(instructions),
  );
}

/// Reads a SearchTimeline body. The Media tab answers with grids of posts, and the others with a list.
PostPage parsePostSearch(Json body, {bool isMedia = false}) {
  final timeline = body['data']?['search_by_raw_query']?['search_timeline'];
  final error = XApiError.fromBody(body);
  if (timeline?['timeline'] == null) return error == null ? PostPage.empty : throw error;
  final instructions = _instructionsOf(timeline['timeline']);
  return PostPage(
    isMedia ? _gridPosts(instructions) : _foundConversations(instructions),
    nextCursor: _nextCursor(instructions),
    error: error,
  );
}

PostPage parseCommunityPosts(Json body) {
  final timeline = body['data']?['communityResults']?['result']?['ranked_community_timeline'];
  final instructions = _instructionsOf(timeline?['timeline']);
  return PostPage(_foundConversations(instructions), nextCursor: _nextCursor(instructions));
}

PostPage parseListPosts(Json body) {
  final instructions = _instructionsOf(body['data']?['list']?['tweets_timeline']?['timeline']);
  return PostPage(_timelineConversations(instructions), nextCursor: _cursorUnlessEnded(instructions));
}

PostPage parseHomePosts(Json body) {
  final instructions = _instructionsOf(body['data']?['home']?['home_timeline_urt']);
  return PostPage(_timelineConversations(instructions), nextCursor: _nextCursor(instructions));
}

/// Reads the posts of a tab of a profile. [withPinned] puts the pinned ones on top.
PostPage parseUserPosts(Json body, {required bool withPinned}) {
  final user = body['data']?['user']?['result'];
  final instructions = _instructionsOf((user?['timeline_v2'] ?? user?['timeline'])?['timeline']);
  final pinned = instructions
      .where((instruction) => withPinned && instruction['type'] == 'TimelinePinEntry')
      .expand((instruction) => _entryPosts(instruction['entry'] as Json? ?? const {}))
      .map((post) => Conversation.of(post, isPinned: true));
  return PostPage([
    ...pinned,
    ..._timelineConversations(instructions),
    ..._itemsAddedToModules(instructions).expand(_itemPosts).map(Conversation.of),
  ], nextCursor: _nextCursor(instructions));
}

/// Reads the posts asked for by their ids. X leaves out those it does not show anymore.
List<Post> parsePostsByIds(Json body) {
  final results = body['data']?['tweetResult'];
  final error = XApiError.fromBody(body);
  if (results == null && error != null) throw error;
  return jsonObjects(results)
      .map((item) => item['result'])
      .whereType<Json>()
      .map(postOfX)
      .where((post) => !post.isUnavailable)
      .toList();
}

/// Reads a Following or a Followers body.
CursorPage<String, Author> parseFollows(Json body) {
  final timeline = body['data']?['user']?['result']?['timeline'];
  // Some of these pages say that the list ends while others follow: only the cursor tells
  return (items: _authorsOf(timeline).items, nextCursor: _nextCursor(_instructionsOf(timeline?['timeline'])));
}

CursorPage<String, Author> parseListMembers(Json body) => _authorsOf(body['data']?['list']?['members_timeline']);

CursorPage<String, Author> parseListFollowers(Json body) => _authorsOf(body['data']?['list']?['subscribers_timeline']);

CursorPage<String, Author> parseUserSearch(Json body) =>
    _authorsOf(body['data']?['search_by_raw_query']?['search_timeline']);

CursorPage<String, Author> parseCommunityMembers(Json body) {
  final slice = body['data']?['communityResults']?['result']?['members_slice'];
  return (
    items: _shownAuthors(jsonObjects(slice?['items_results']).map((item) => item['result'])),
    nextCursor: slice?['slice_info']?['next_cursor'] as String?,
  );
}

CursorPage<String, Community> parseCommunitySearch(Json body) {
  final slice = body['data']?['communities_search_slice'];
  return (
    items: jsonObjects(slice?['items_results'])
        .map((item) => Community.fromResult(item['result']))
        .nonNulls
        .toList(growable: false),
    nextCursor: slice?['slice_info']?['next_cursor'] as String?,
  );
}

/// Reads the Lists tab of a search. The first page puts the lists in a module. The next pages add theirs to it.
CursorPage<String, XList> parseListSearch(Json body) {
  final instructions = _instructionsOf(body['data']?['search_by_raw_query']?['search_timeline']?['timeline']);
  return (
    items: [
      ..._addedEntries(instructions).expand((entry) => jsonObjects(entry['content']?['items'])),
      ..._itemsAddedToModules(instructions),
    ].map((item) => XList.fromResult(item['item']?['itemContent']?['list'])).nonNulls.toList(growable: false),
    nextCursor: _cursorUnlessEnded(instructions),
  );
}

/// The accounts that can be shown. One needs a handle to be opened and a name to be shown.
List<Author> _shownAuthors(Iterable<dynamic> users) => users
    .whereType<Json>()
    .map(authorOfX)
    .where((author) => author.id.isNotEmpty && author.handle.isNotEmpty && author.name.isNotEmpty)
    .toList(growable: false);

CursorPage<String, Author> _authorsOf(dynamic timeline) {
  final instructions = _instructionsOf(timeline?['timeline']);
  return (
    items: _shownAuthors(
      _addedEntries(instructions).map((entry) => entry['content']?['itemContent']?['user_results']?['result']),
    ),
    nextCursor: _cursorUnlessEnded(instructions),
  );
}

List<Json> _instructionsOf(dynamic timeline) => jsonObjects(timeline?['instructions']).toList();

Iterable<Json> _addedEntries(List<Json> instructions) => instructions
    .where((instruction) => instruction['type'] == 'TimelineAddEntries')
    .expand((instruction) => jsonObjects(instruction['entries']));

Iterable<Json> _itemsAddedToModules(List<Json> instructions) => instructions
    .where((instruction) => instruction['type'] == 'TimelineAddToModule')
    .expand((instruction) => jsonObjects(instruction['moduleItems']));

String? _nextCursor(List<Json> instructions) => _addedEntries(instructions)
    .followedBy(instructions.map((instruction) => instruction['entry']).whereType<Json>())
    .map((entry) => entry['content'])
    .map((content) => content?['itemContent']?['cursorType'] == null ? content : content['itemContent'])
    .where((content) => content?['cursorType'] == 'Bottom')
    .firstOrNull?['value'] as String?;

/// X still hands a Bottom cursor when nothing follows, but then ends the timeline at the bottom too, and the website
/// does not ask for the next page.
String? _cursorUnlessEnded(List<Json> instructions) {
  final hasEnded = instructions.any((it) => it['type'] == 'TimelineTerminateTimeline' && it['direction'] == 'Bottom');
  return hasEnded ? null : _nextCursor(instructions);
}

/// The post of an entry or of an item of a module. X sends an empty result for a post it cannot show.
Json? _postResultOf(dynamic content) {
  final result = _resultOf(content);
  return _postIdOf(result) == null ? null : result as Json;
}

dynamic _resultOf(dynamic content) =>
    content?['itemContent']?['tweet_results']?['result'] ??
    content?['content']?['tweetResult']?['result'] ??
    content?['content']?['tweet_results']?['result'];

String? _postIdOf(dynamic result) => (result?['rest_id'] ?? result?['tweet']?['rest_id']) as String?;

bool _isAd(dynamic content, dynamic entryId) =>
    '$entryId'.contains('promoted') || content?['itemContent']?['promotedMetadata'] != null;

Iterable<Post> _itemPosts(Json item) =>
    [if (!_isAd(item['item'], item['entryId'])) ?_postResultOf(item['item'])].map(postOfX);

Iterable<Post> _entryPosts(Json entry) => [?_postResultOf(entry['content'])].map(postOfX);

/// Reads an entry of a thread. A deleted post comes without a content nor a reason.
Iterable<Conversation> _detailConversations(Json entry) {
  final entryId = entry['entryId'] as String? ?? '';
  final thread = RegExp('^(tweet|conversationthread)-').firstMatch(entryId);
  if (thread == null) return const [];
  final id = entryId.substring(thread.end);
  if (thread[1] == 'conversationthread') return [_repliesOf(id, jsonObjects(entry['content']?['items']))];
  final result = entry['content']?['itemContent']?['tweet_results']?['result'];
  return [
    Conversation(
      id: id,
      posts: _postIdOf(result) == null
          ? [unavailableOfX(result?['tombstone'] as Json? ?? const {})]
          : [postOfX(result as Json)],
    ),
  ];
}

/// The posts of a profile, of a list or of the home page, and the threads around some of them.
List<Conversation> _timelineConversations(List<Json> instructions) =>
    _addedEntries(instructions).expand((entry) {
      final entryId = entry['entryId'] as String? ?? '';
      final thread = RegExp(r'^(profile-(originals-)?|list-)conversation-').firstMatch(entryId);
      final items = jsonObjects(entry['content']?['items']);
      return switch (entryId) {
        _ when thread != null => [_threadOf(entryId.substring(thread.end), items)],
        _ when entryId.startsWith('tweet-') => _entryPosts(entry).map(Conversation.of),
        _ when entryId.startsWith(RegExp('profile-(photo-)?grid-')) => items.expand(_itemPosts).map(Conversation.of),
        _ => const <Conversation>[],
      };
    }).toList();

Conversation _threadOf(String id, Iterable<Json> items) =>
    Conversation(id: id, posts: _inThreadOrder(items.expand(_itemPosts)));

/// The replies of a thread. X shows a notice without id in place of one it hides.
Conversation _repliesOf(String id, Iterable<Json> items) => Conversation(
  id: id,
  posts: [
    for (final item in items)
      if (!_isAd(item['item'], item['entryId']))
        if (_resultOf(item['item']) case final Json result) postOfX(result),
  ],
);

/// The posts X found, with those of a same thread together, from the newest thread to the oldest.
List<Conversation> _foundConversations(List<Json> instructions) {
  final results = _addedEntries(instructions)
      .where((entry) => '${entry['entryId']}'.startsWith('tweet') && !_isAd(entry['content'], null))
      .map((entry) => _postResultOf(entry['content']))
      .nonNulls;
  final found = {for (final result in results) _postIdOf(result): result};
  return [
    for (final MapEntry(key: id, value: results) in found.values.groupBy(_threadIdOf).entries.sorted(
      (a, b) => compareXIds(b.key, a.key),
    ))
      Conversation(id: id, posts: _inThreadOrder(results.map(postOfX))),
  ];
}

String _threadIdOf(Json result) =>
    (unwrappedTweet(result)['legacy']?['conversation_id_str'] ?? _postIdOf(result)) as String;

List<Post> _inThreadOrder(Iterable<Post> posts) => posts.toList()..sort((a, b) => compareXIds(a.id, b.id));

List<Conversation> _gridPosts(List<Json> instructions) => [
  ..._addedEntries(instructions)
      .where((entry) => entry['content']?['entryType'] == 'TimelineTimelineModule')
      .expand((entry) => jsonObjects(entry['content']?['items'])),
  ..._itemsAddedToModules(instructions),
].expand(_itemPosts).map(Conversation.of).toList();
