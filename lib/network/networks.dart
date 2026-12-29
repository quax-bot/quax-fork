import 'package:quax/bluesky/bluesky_network.dart';
import 'package:quax/client/x_network.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/mastodon/mastodon_network.dart';
import 'package:quax/network/link_target.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/post/author.dart';

/// The networks QuaX reads, in the order they are offered. A new one only has to be added here.
const List<SocialNetwork> networks = [XNetwork(), BlueskyNetwork(), MastodonNetwork()];

/// The network of [id], of an account or of a post. Null when nothing tells it, as for a post that is gone.
SocialNetwork? networkOf(String? id) => id == null ? null : networks.where((network) => network.owns(id)).firstOrNull;

/// Only X has searches, communities and lists to follow, whose ids look like those of nothing else.
SocialNetwork networkOfSubscription(Subscription subscription) =>
    (subscription is UserSubscription ? networkOf(subscription.id) : null) ?? const XNetwork();

List<SocialNetwork> get searchableNetworks => networks.where((network) => network.search != null).toList();

/// The network to search that the settings know as [key].
SocialNetwork searchableNetworkNamed(String? key) =>
    searchableNetworks.firstWhere((network) => network.key == key, orElse: () => const XNetwork());

/// The page of [author] on the web.
String? profileUrlOf(Author author) => networkOf(author.id)?.profileUrl(Profile(author: author));

/// What a link opens, and on which network.
typedef ResolvedLink = ({SocialNetwork network, LinkTarget target});

/// Null when no network knows [link], or when a shortened link leads to another one.
Future<ResolvedLink?> resolveLink(Uri link) async {
  final resolved = await _resolve(link);
  final target = resolved?.target;
  if (target is! RedirectLink) return resolved;
  final destination = await _resolve(target.destination);
  return destination?.target is RedirectLink ? null : destination;
}

Future<ResolvedLink?> _resolve(Uri link) async {
  for (final network in networks) {
    if (await network.resolve(link) case final target?) return (network: network, target: target);
  }
  return null;
}
