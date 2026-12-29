import 'package:quax/database/entities.dart';
import 'package:quax/post/attachment.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/post.dart';

/// The accounts that wrote the posts of [conversations], and the posts they share or quote.
Iterable<Author> authorsOf(Iterable<Conversation> conversations) => conversations
    .expand((conversation) => conversation.posts)
    .expand(_authorsOfPost)
    .where((author) => author.id.isNotEmpty && author.name.isNotEmpty);

Iterable<Author> _authorsOfPost(Post post) => [
  post.author,
  if (post.repostOf case final reposted?) ..._authorsOfPost(reposted),
  for (final quote in post.attachments.whereType<Quote>()) ..._authorsOfPost(quote.post),
];

/// The user subscriptions whose name or picture differ from what their network just sent, by id.
Map<String, UserSubscription> refreshedSubscriptions(List<Subscription> subscriptions, Iterable<Author> authors) {
  final authorsById = {for (final author in authors) author.id: author};
  return {
    for (final subscription in subscriptions.whereType<UserSubscription>())
      if (authorsById[subscription.id] case final author?)
        if (subscription.copyWith(name: author.name, profileImageUrlHttps: author.avatarUrl)
            case final refreshed when _profileChanged(subscription, refreshed))
          subscription.id: refreshed,
  };
}

bool _profileChanged(UserSubscription stored, UserSubscription refreshed) =>
    stored.name != refreshed.name || stored.profileImageUrlHttps != refreshed.profileImageUrlHttps;
