// Bluesky accounts and posts live next to those of X, in the same models and tables. What tells them apart is their
// ids: `did:plc:…` for an account and `at://did:plc:…/app.bsky.feed.post/…` for a post, where X only has numbers.

/// Whether [actor], an account id or a handle, is one of Bluesky. Its handles are domain names, and X allows no dot.
bool isBlueskyActor(String? actor) => actor != null && (actor.startsWith('did:') || actor.contains('.'));

bool isBlueskyPost(String? id) => id != null && id.startsWith('at://');

String blueskyProfileUrl(String actor) => 'https://bsky.app/profile/$actor';

String blueskyPostUrl(String actor, String id) => '${blueskyProfileUrl(actor)}/post/${id.split('/').last}';

String blueskyPostId(String did, String recordKey) => 'at://$did/app.bsky.feed.post/$recordKey';
