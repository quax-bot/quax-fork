import 'package:quax/client/x_user.dart';
import 'package:quax/post/author.dart';
import 'package:quax/utils/json.dart';

/// A list of accounts made by someone on X. Its posts are the posts of its members.
class XList {
  final String id;
  final String name;
  final String? description;
  final int memberCount;
  final int followerCount;
  final String? bannerUrl;
  /// The account that made it. Null when X did not say.
  final Author? owner;
  final List<String> followerAvatarUrls;

  const XList({
    required this.id,
    required this.name,
    this.description,
    this.memberCount = 0,
    this.followerCount = 0,
    this.bannerUrl,
    this.owner,
    this.followerAvatarUrls = const [],
  });

  /// Reads a ListByRestId body. Null when X sent no list.
  static XList? fromGraphql(Map<String, dynamic> body) => fromResult(body['data']?['list']);

  /// Reads the list of a ListByRestId body or of a search result. Null when it has no id.
  static XList? fromResult(dynamic result) {
    if (result is! Map<String, dynamic>) return null;
    final id = result['id_str'] as String?;
    if (id == null) return null;

    final description = result['description'] as String?;
    return XList(
      id: id,
      name: result['name'] as String? ?? '',
      description: description == null || description.isEmpty ? null : description,
      memberCount: result['member_count'] as int? ?? 0,
      followerCount: result['subscriber_count'] as int? ?? 0,
      bannerUrl: _bannerUrl(result),
      owner: _ownerOf(result['user_results']?['result']),
      followerAvatarUrls: _avatarUrls(result['facepile_urls']),
    );
  }

  static Author? _ownerOf(dynamic result) {
    final owner = result is Json ? authorOfX(result) : Author.unknown;
    return owner.id.isEmpty || owner.handle.isEmpty ? null : owner;
  }

  /// The photos of a few followers. X sends tiny ones, so this asks for the normal size, which stays sharp.
  static List<String> _avatarUrls(dynamic urls) => (urls is List ? urls : const [])
      .whereType<String>()
      .map((url) => url.replaceFirst('_mini.', '_normal.'))
      .toList(growable: false);

  static String? _bannerUrl(Map<String, dynamic> result) =>
      (result['custom_banner_media'] ?? result['default_banner_media'])?['media_info']?['original_img_url'] as String?;
}
