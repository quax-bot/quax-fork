import 'package:logging/logging.dart';
import 'package:quax/bluesky/bluesky_client.dart';
import 'package:quax/client/client.dart';
import 'package:quax/utils/iterables.dart';

final _log = Logger('BlueskyReplies');

/// Fills in whom the replies of [page] answer, as a search only gives the id of their account.
Future<TweetStatus> withRepliedAccounts(TweetStatus page) async {
  final replies = page.chains
      .expand((chain) => chain.tweets)
      .where((tweet) => tweet.inReplyToUserIdStr != null && tweet.inReplyToScreenName == null)
      .toList();
  final handles = await _handlesOf(replies.map((reply) => reply.inReplyToUserIdStr!).toSet());
  for (final reply in replies) {
    reply.inReplyToScreenName = handles[reply.inReplyToUserIdStr];
  }
  return page;
}

Future<Map<String?, String?>> _handlesOf(Set<String> ids) async {
  try {
    final found = await Future.wait(ids.toList().slices(maxBlueskyProfiles).map(Bluesky.getUsers));
    return {for (final user in found.expand((users) => users)) user.idStr: user.screenName};
  } catch (error, stackTrace) {
    // The posts matter more than whom they answer
    _log.warning('Could not find whom the replies answer', error, stackTrace);
    return const {};
  }
}
