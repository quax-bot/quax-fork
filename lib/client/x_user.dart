import 'package:quax/client/x_date.dart';
import 'package:quax/client/x_text.dart';
import 'package:quax/post/author.dart';
import 'package:quax/utils/json.dart';

/// Reads an account in either of the two shapes X uses, or as QuaX saved it when it only knew X.
Author authorOfX(dynamic user) {
  if (user is! Json) return Author.unknown;
  final legacy = _legacyOf(user);
  return Author(
    id: legacy['id_str'] as String? ?? '',
    name: legacy['name'] as String? ?? '',
    handle: legacy['screen_name'] as String? ?? '',
    avatarUrl: legacy['profile_image_url_https'] as String?,
    verified: legacy['verified_type'] == 'Business' || (legacy['is_blue_verified'] ?? legacy['verified']) == true,
    joinedAt: dateOfX(legacy['created_at']),
  );
}

/// Reads the page of an account.
Profile profileOfX(Json user) {
  final legacy = _legacyOf(user);
  final links = legacy['entities'];
  final isProtected = legacy['protected'] == true;
  final isFollowed = user['relationship_perspectives']?['following'] ?? user['legacy']?['following'];
  return Profile(
    author: authorOfX(user),
    bio: textOfX(legacy['description'] as String? ?? '', links?['description']),
    location: legacy['location'] as String?,
    website: jsonObjects(links?['url']?['urls'])
        .where((link) => link['url'] == legacy['url'])
        .map(linkOfX).nonNulls.firstOrNull,
    bannerUrl: legacy['profile_banner_url'] as String?,
    following: legacy['friends_count'] as int?,
    followers: legacy['followers_count'] as int?,
    isProtected: isProtected,
    postsHidden: isProtected && isFollowed != true,
    sensitive: legacy['possibly_sensitive'] == true,
  );
}

/// X moves the fields of an account out of `legacy` one by one: an answer may have each in either place, or in both.
Json _legacyOf(Json user) => {
  ...user['legacy'] as Json? ?? const {},
  ...withoutNulls({
    'id_str': user['rest_id'] ?? user['id_str'],
    'name': user['core']?['name'] ?? user['name'],
    'screen_name': user['core']?['screen_name'] ?? user['screen_name'],
    'created_at': user['core']?['created_at'] ?? user['created_at'],
    'location': _filled(user['location'] is Json ? user['location']['location'] : null),
    'url': _filled(user['website']?['url']),
    'description': user['profile_bio']?['description'],
    'entities': user['profile_bio']?['entities'],
    'protected': user['privacy']?['protected'],
    'verified': user['verification']?['verified'] ?? user['verified'],
    'verified_type': user['verification']?['verified_type'],
    'is_blue_verified': user['is_blue_verified'],
    'followers_count': user['relationship_counts']?['followers'],
    'friends_count': user['relationship_counts']?['following'],
    'profile_banner_url': _filled(user['banner']?['image_url']),
    'profile_image_url_https': _filled(user['avatar']?['image_url']) ?? user['profile_image_url_https'],
    'possibly_sensitive': user['possibly_sensitive'],
  }),
};

dynamic _filled(dynamic text) => text == '' ? null : text;
