// Bluesky accounts and posts live next to those of the other networks, in the same models and tables. What tells them
// apart is their ids: `did:plc:…` for an account and `at://did:plc:…/app.bsky.feed.post/…` for a post.

bool isBlueskyId(String id) => id.startsWith('did:') || id.startsWith('at://');

/// [actor] is an account id or a handle.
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
