import 'package:quax/post/post_text.dart';
import 'package:quax/utils/json.dart';

/// Who writes posts: an account of a social network.
class Author {
  final String id;
  final String name;

  /// The name that finds the account on its network, without @. Empty when its network has none.
  final String handle;
  final String? avatarUrl;
  final bool verified;
  final DateTime? joinedAt;

  const Author({
    required this.id,
    required this.name,
    required this.handle,
    this.avatarUrl,
    this.verified = false,
    this.joinedAt,
  });

  /// The handle as it is shown. Null when there is none.
  String? get shownHandle => handle.isEmpty ? null : '@$handle';

  static const unknown = Author(id: '', name: '', handle: '');

  factory Author.fromJson(Json json) => Author(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    handle: json['handle'] as String? ?? '',
    avatarUrl: json['avatarUrl'] as String?,
    verified: json['verified'] as bool? ?? false,
    joinedAt: DateTime.tryParse(json['joinedAt'] as String? ?? ''),
  );

  Json toJson() => withoutNulls({
    'id': id,
    'name': name,
    'handle': handle,
    'avatarUrl': avatarUrl,
    'verified': verified,
    'joinedAt': joinedAt?.toIso8601String(),
  });
}

/// The page of an account. What its network does not tell is null.
class Profile {
  final Author author;
  final PostText bio;
  final String? location;
  final LinkPart? website;
  final String? bannerUrl;
  final int? following;
  final int? followers;

  /// Whether the account chooses who follows it.
  final bool isProtected;

  /// Whether the network shows none of its posts.
  final bool postsHidden;
  final bool sensitive;

  /// Its page on the web, when its handle does not tell it.
  final String? url;

  const Profile({
    required this.author,
    this.bio = PostText.empty,
    this.location,
    this.website,
    this.bannerUrl,
    this.following,
    this.followers,
    this.isProtected = false,
    this.postsHidden = false,
    this.sensitive = false,
    this.url,
  });
}
