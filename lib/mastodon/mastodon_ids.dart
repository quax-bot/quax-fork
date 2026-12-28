// Mastodon numbers its accounts and posts like X does, so QuaX gives their ids a prefix. A server has its own number for
// each of them, even for those of the other servers: these are the ids of [mastodonServer].

/// The server everything is read from. It knows the accounts of the other servers that someone follows there, so also
/// those of Threads and Pixelfed.
const mastodonServer = 'mastodon.social';

const _prefix = 'mastodon:';
const _postPrefix = 'mastodon:post:';

/// Whether [actor], an account id or a handle, is one of Mastodon. Its handles name a server, as `user@server`.
bool isMastodonActor(String actor) => actor.startsWith(_prefix) && !isMastodonPost(actor) || actor.indexOf('@') > 0;

bool isMastodonPost(String id) => id.startsWith(_postPrefix);

String mastodonAccountId(String number) => '$_prefix$number';

String mastodonPostId(String number) => '$_postPrefix$number';

/// The number [id] has on the server.
String mastodonNumber(String id) => id.split(':').last;

/// The whole handle of [account]: the server leaves its own name out.
String mastodonHandle(String account) => account.contains('@') ? account : '$account@$mastodonServer';

String mastodonProfileUrl(String handle) => 'https://$mastodonServer/@$handle';

String mastodonPostUrl(String handle, String id) => '${mastodonProfileUrl(handle)}/${mastodonNumber(id)}';
