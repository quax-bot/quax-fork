import 'package:quax/post/article.dart';
import 'package:quax/post/attachment.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/media.dart';
import 'package:quax/post/post_text.dart';
import 'package:quax/utils/json.dart';

/// A post, whatever its social network. The prefix of its [id] tells which one.
class Post {
  final String id;
  final Author author;
  final DateTime? createdAt;
  final PostText text;

  /// What the author warns about before showing the rest.
  final String? warning;
  final List<Media> media;
  final List<Attachment> attachments;
  final Article? article;
  final ReplyTo? replyTo;

  /// The post this one shares again, which is the one to show.
  final Post? repostOf;
  final PostCounts counts;
  final String? language;
  final bool sensitive;

  /// Whether the network only shows it as a notice, whose reason may be its [text].
  final bool isUnavailable;

  /// Whether the rest is for the subscribers of its author.
  final bool isPreview;

  /// The community it was posted in.
  final String? communityId;

  /// Its page on the web, when nothing else in the post tells it.
  final String? url;

  const Post({
    required this.id,
    this.author = Author.unknown,
    this.createdAt,
    this.text = PostText.empty,
    this.warning,
    this.media = const [],
    this.attachments = const [],
    this.article,
    this.replyTo,
    this.repostOf,
    this.counts = const PostCounts(),
    this.language,
    this.sensitive = false,
    this.isUnavailable = false,
    this.isPreview = false,
    this.communityId,
    this.url,
  });

  const Post.unavailable(String id, {PostText reason = PostText.empty, Author author = Author.unknown})
    : this(id: id, author: author, text: reason, isUnavailable: true);

  factory Post.fromJson(Json json) => Post(
    id: json['id'] as String? ?? '',
    author: json['author'] is Json ? Author.fromJson(json['author'] as Json) : Author.unknown,
    createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
    text: PostText.fromJson(json['text'] as List<dynamic>? ?? const []),
    warning: json['warning'] as String?,
    media: Media.listFromJson(json['media']),
    attachments: jsonObjects(json['attachments']).map(Attachment.fromJson).nonNulls.toList(),
    article: json['article'] is Json ? Article.fromJson(json['article'] as Json) : null,
    replyTo: json['replyTo'] is Json ? ReplyTo.fromJson(json['replyTo'] as Json) : null,
    repostOf: json['repostOf'] is Json ? Post.fromJson(json['repostOf'] as Json) : null,
    counts: PostCounts.fromJson(json['counts'] as Json? ?? const {}),
    language: json['language'] as String?,
    sensitive: json['sensitive'] as bool? ?? false,
    isUnavailable: json['unavailable'] as bool? ?? false,
    isPreview: json['preview'] as bool? ?? false,
    communityId: json['communityId'] as String?,
    url: json['url'] as String?,
  );

  Json toJson() => withoutNulls({
    'id': id,
    'author': author.toJson(),
    'createdAt': createdAt?.toIso8601String(),
    'text': text.toJson(),
    'warning': warning,
    if (media.isNotEmpty) 'media': media.map((item) => item.toJson()).toList(),
    if (attachments.isNotEmpty) 'attachments': attachments.map((attachment) => attachment.toJson()).toList(),
    'article': article?.toJson(),
    'replyTo': replyTo?.toJson(),
    'repostOf': repostOf?.toJson(),
    'counts': counts.toJson(),
    'language': language,
    if (sensitive) 'sensitive': true,
    if (isUnavailable) 'unavailable': true,
    if (isPreview) 'preview': true,
    'communityId': communityId,
    'url': url,
  });

  /// The post to show: the one shared again, or this one.
  Post get shown => repostOf ?? this;
}

/// The post another one answers. A deleted one may have no id, nor a known author.
class ReplyTo {
  final String? postId;
  final String? handle;

  const ReplyTo({this.postId, this.handle});

  ReplyTo.fromJson(Json json)
    : this(
        postId: json['postId'] as String?,
        handle: json['handle'] as String?,
      );

  Json toJson() => withoutNulls({'postId': postId, 'handle': handle});
}

/// How many times people reacted to a post. What its network does not count is null.
class PostCounts {
  final int? replies;
  final int? reposts;
  final int? quotes;
  final int? likes;
  final int? views;

  const PostCounts({this.replies, this.reposts, this.quotes, this.likes, this.views});

  PostCounts.fromJson(Json json)
    : this(
        replies: json['replies'] as int?,
        reposts: json['reposts'] as int?,
        quotes: json['quotes'] as int?,
        likes: json['likes'] as int?,
        views: json['views'] as int?,
      );

  Json toJson() =>
      withoutNulls({'replies': replies, 'reposts': reposts, 'quotes': quotes, 'likes': likes, 'views': views});
}
