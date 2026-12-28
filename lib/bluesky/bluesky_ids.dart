// Bluesky accounts and posts live next to those of X, in the same models and tables. What tells them apart is their
// ids: `did:plc:…` for an account and `at://did:plc:…/app.bsky.feed.post/…` for a post, where X only has numbers.

/// Whether [actor], an account id or a handle, is one of Bluesky. Its handles are domain names: X allows no dot, and
/// those of Mastodon hold an @.
bool isBlueskyActor(String? actor) =>
    actor != null && (actor.startsWith('did:') || actor.contains('.') && !actor.contains('@'));

bool isBlueskyPost(String? id) => id != null && id.startsWith('at://');

String blueskyProfileUrl(String actor) => 'https://bsky.app/profile/$actor';

String blueskyPostUrl(String actor, String id) => '${blueskyProfileUrl(actor)}/post/${id.split('/').last}';

String blueskyPostId(String did, String recordKey) => 'at://$did/app.bsky.feed.post/$recordKey';

/// The account that wrote the post [id].
String? blueskyAuthorOf(String id) => id.split('/').elementAtOrNull(2);

/// The page of what the record [uri] holds. [kind] is how the links of Bluesky name it.
String? blueskySharedUrl(String uri, String kind) {
  final parts = uri.split('/');
  if (parts.length != 5) return null;
  final [_, _, did, _, key] = parts;
  return switch (kind) {
    'starter-pack' => 'https://bsky.app/starter-pack/$did/$key',
    'labeler' => blueskyProfileUrl(did),
    _ => '${blueskyProfileUrl(did)}/$kind/$key',
  };
}
