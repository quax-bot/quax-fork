import 'package:quax/post/media.dart';
import 'package:quax/post/post.dart';
import 'package:quax/post/post_text.dart';
import 'package:quax/utils/json.dart';

/// What a post holds under its text and its media.
sealed class Attachment {
  const Attachment();

  Json toJson();

  static Attachment? fromJson(Json json) => switch (json) {
    {'type': 'quote', 'post': final Json post} => Quote(Post.fromJson(post)),
    {'type': 'link', 'url': final String url} => LinkPreview._fromJson(json, url),
    {'type': 'poll'} => Poll._fromJson(json),
    {'type': 'note', 'text': final List<dynamic> text} => ReadersNote(PostText.fromJson(text)),
    {'type': 'native', 'kind': final String kind, 'data': final Json data} => NativeAttachment(
      kind,
      data,
      url: json['url'] as String?,
    ),
    _ => null,
  };
}

/// A post shown inside another one.
class Quote extends Attachment {
  final Post post;

  const Quote(this.post);

  @override
  Json toJson() => {'type': 'quote', 'post': post.toJson()};
}

/// The preview of a page. It shows the photo it has, while a video or several photos play in it.
class LinkPreview extends Attachment {
  final String url;
  final String title;
  final String? description;
  final String? site;
  final List<Media> media;

  /// Whether its picture is a small square beside the title.
  final bool isSmall;

  const LinkPreview({
    required this.url,
    required this.title,
    this.description,
    this.site,
    this.media = const [],
    this.isSmall = false,
  });

  LinkPreview._fromJson(Json json, this.url)
    : title = json['title'] as String? ?? url,
      description = json['description'] as String?,
      site = json['site'] as String?,
      media = Media.listFromJson(json['media']),
      isSmall = json['small'] as bool? ?? false;

  @override
  Json toJson() => withoutNulls({
    'type': 'link',
    'url': url,
    'title': title,
    'description': description,
    'site': site,
    if (media.isNotEmpty) 'media': media.map((item) => item.toJson()).toList(),
    if (isSmall) 'small': true,
  });
}

/// A choice of a poll. Its network can hide the votes until the end.
typedef PollChoice = ({String label, int? votes, Photo? picture});

/// A poll. It can stay open forever.
class Poll extends Attachment {
  final List<PollChoice> choices;
  final DateTime? endsAt;

  /// How many people voted, when each one can pick several choices.
  final int? voters;

  const Poll(this.choices, {this.endsAt, this.voters});

  Poll._fromJson(Json json)
    : choices = [
        for (final choice in jsonObjects(json['choices']))
          (
            label: choice['label'] as String? ?? '',
            votes: choice['votes'] as int?,
            picture: switch (Media.fromJson(choice['picture'])) {
              final Photo photo => photo,
              _ => null,
            },
          ),
      ],
      endsAt = DateTime.tryParse(json['endsAt'] as String? ?? ''),
      voters = json['voters'] as int?;

  /// How many people the share of each choice is counted on. Null while the votes are hidden.
  int? get total => choices.any((choice) => choice.votes == null)
      ? null
      : voters ?? choices.fold(0, (sum, choice) => sum! + choice.votes!);

  @override
  Json toJson() => withoutNulls({
    'type': 'poll',
    'choices': [
      for (final (:label, :votes, :picture) in choices)
        withoutNulls({'label': label, 'votes': votes, 'picture': picture?.toJson()}),
    ],
    'endsAt': endsAt?.toIso8601String(),
    'voters': voters,
  });
}

/// What readers added to give the post some context.
class ReadersNote extends Attachment {
  final PostText text;

  const ReadersNote(this.text);

  @override
  Json toJson() => {'type': 'note', 'text': text.toJson()};
}

/// What only X has, as it sent it. [url] is the page it shows.
class NativeAttachment extends Attachment {
  final String kind;
  final Json data;
  final String? url;

  const NativeAttachment(this.kind, this.data, {this.url});

  @override
  Json toJson() => withoutNulls({'type': 'native', 'kind': kind, 'data': data, 'url': url});
}
