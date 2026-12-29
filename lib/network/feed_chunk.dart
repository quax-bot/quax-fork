import 'package:crypto/crypto.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/post/conversation.dart';

/// A part of a feed. It loads on its own and has its own cache.
abstract class FeedChunk {
  const FeedChunk();

  SocialNetwork get network;

  /// What the chunk asks for. The same key finds the same posts.
  String get key;

  /// The key of its cache.
  String get hash => sha1.convert(key.codeUnits).toString();

  /// The subscriptions it loads, as the user knows them.
  String get label;

  /// Asks its network for the page at [cursor], the first one without, and does not store it.
  Future<PostPage> load(String? cursor);

  /// Whether [page] holds posts of accounts the chunk did not ask for.
  bool hasUnrelatedPosts(PostPage page) => false;
}
