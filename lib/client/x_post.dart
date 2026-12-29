import 'package:quax/client/x_article.dart';
import 'package:quax/client/x_card.dart';
import 'package:quax/client/x_date.dart';
import 'package:quax/client/x_links.dart';
import 'package:quax/client/x_media.dart';
import 'package:quax/client/x_text.dart';
import 'package:quax/client/x_user.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/post/article.dart';
import 'package:quax/post/attachment.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/post.dart';
import 'package:quax/post/post_text.dart';
import 'package:quax/utils/json.dart';

/// Reads a post X answered.
Post postOfX(Json result) {
  final tweet = unwrappedTweet(result);
  final legacy = tweet['legacy'];
  // A suspended, deleted or hidden post has no content
  if (tweet['tombstone'] case final Json tombstone) return unavailableOfX(tombstone);
  if (legacy is! Json) return unavailableOfX(tweet);

  final note = tweet['note_tweet']?['note_tweet_results']?['result'];
  final article = tweet['article']?['article_results']?['result'] ?? tweet['article']?['article'];
  return _postOf(
    legacy,
    author: authorOfX(tweet['core']?['user_results']?['result']),
    // X wraps some reposts too
    reposted: legacy['retweeted_status_result']?['result'],
    quoted: tweet['quoted_status_result']?['result'],
    read: postOfX,
    noteText: note?['text'] as String?,
    noteEntities: note?['entity_set'],
    card: legacy['card'] ?? tweet['card']?['legacy'],
    note: _readersNoteOf(tweet['birdwatch_pivot']?['subtitle']),
    article: article is Json ? articleOfX(article) : null,
    views: int.tryParse('${tweet['views']?['count']}'),
    communityId: tweet['community_results']?['result']?['id_str'] as String?,
    isPreview: isSubscriberPreview(result),
  );
}

/// Reads a post as QuaX saved it when it only knew X.
Post savedPostOfX(Json tweet) => tweet['isTombstone'] == true
    ? Post.unavailable(tweet['id_str'] as String? ?? '', reason: PostText.plain(tweet['text'] as String? ?? ''))
    : _postOf(
        tweet,
        author: authorOfX(tweet['user']),
        reposted: tweet['retweetedStatusWithCard'],
        quoted: tweet['quotedStatusWithCard'],
        read: savedPostOfX,
        noteText: tweet['noteText'] as String?,
        noteEntities: tweet['noteEntities'],
        card: tweet['card'],
        article: tweet['article'] is Json ? savedArticleOfX(tweet['article'] as Json) : null,
        views: tweet['viewCount'] as int?,
        communityId: tweet['communityId'] as String?,
        isPreview: tweet['isSubscriberPreview'] == true,
      );

/// Whether X only gives the start of a post, as the rest is for the subscribers of its author.
bool isSubscriberPreview(Json result) => result['__typename'] == 'TweetPreviewDisplay';

/// The post inside what X wraps around it, such as who can reply to it.
Json unwrappedTweet(Json result) => switch (result['tweet']) {
  final Json preview when isSubscriberPreview(result) => _withPreviewAsLegacy(preview),
  final Json tweet => tweet,
  _ => result,
};

/// Reads the notice X shows in place of a post.
Post unavailableOfX(Json notice) {
  final text = notice['text'];
  final reason = notice['richText']?['text'] ?? (text is Json ? text['text'] : null);
  return Post.unavailable(
    '',
    reason: PostText.plain(switch (reason) {
      final String reason => reason.replaceFirst(' Learn more', ''),
      _ when notice['reason'] == 'ExclusiveTweet' => L10n.current.subscribers_only_post_of_author,
      _ => '',
    }),
  );
}

/// Reads the [legacy] fields, the same in every shape of a post, with those each shape holds elsewhere.
Post _postOf(
  Json legacy, {
  required Author author,
  required dynamic reposted,
  required dynamic quoted,
  required Post Function(Json json) read,
  required String? noteText,
  required dynamic noteEntities,
  required dynamic card,
  ReadersNote? note,
  required Article? article,
  required int? views,
  required String? communityId,
  required bool isPreview,
}) {
  final id = legacy['id_str'] as String? ?? '';
  final createdAt = dateOfX(legacy['created_at']);
  if (reposted is Json) return Post(id: id, author: author, createdAt: createdAt, repostOf: read(reposted));

  final links = [legacy['entities']?['urls'], noteEntities?['urls']].expand(jsonObjects);
  return Post(
    id: id,
    author: author,
    createdAt: createdAt,
    text: _textOf(legacy, noteText, noteEntities),
    media: jsonObjects(legacy['extended_entities']?['media']).map(mediaOfX).nonNulls.toList(),
    attachments: [
      if (legacy['is_quote_status'] == true) _quoteOf(legacy, quoted is Json ? read(quoted) : null),
      if (card is Json) ?cardOfX(card, (link) => _targetOf(link, links)),
      ?note,
    ],
    article: article,
    replyTo: _repliedOf(legacy),
    counts: PostCounts(
      replies: legacy['reply_count'] as int?,
      reposts: legacy['retweet_count'] as int?,
      quotes: legacy['quote_count'] as int?,
      likes: legacy['favorite_count'] as int?,
      views: views,
    ),
    language: legacy['lang'] as String?,
    sensitive: legacy['possibly_sensitive'] == true,
    isPreview: isPreview,
    communityId: communityId,
  );
}

PostText _textOf(Json legacy, String? noteText, dynamic noteEntities) {
  // The text only links to the media
  if (legacy['display_text_range'] case [_, 0]) return PostText.empty;
  final entities = legacy['entities'];
  return noteText == null
      ? textOfX((legacy['full_text'] ?? legacy['text']) as String? ?? '', entities)
      : textOfX(noteText, noteEntities ?? entities, isEscaped: false);
}

/// The page that [link], shortened by X, leads to.
String? _targetOf(String? link, Iterable<Json> links) =>
    links.where((candidate) => candidate['url'] == link).firstOrNull?['expanded_url'] as String? ?? link;

/// A quoted post X does not show keeps what the link to it tells.
Quote _quoteOf(Json legacy, Post? quoted) {
  if (quoted != null && !quoted.isUnavailable) return Quote(quoted);
  final permalink = Uri.tryParse(legacy['quoted_status_permalink']?['expanded'] as String? ?? '');
  final handle = permalink == null ? null : parsePostLink(permalink)?.handle;
  return Quote(
    Post.unavailable(
      legacy['quoted_status_id_str'] as String? ?? '',
      reason: quoted?.text ?? PostText.empty,
      author: Author(id: '', name: '', handle: handle ?? ''),
    ),
  );
}

ReplyTo? _repliedOf(Json legacy) {
  final id = legacy['in_reply_to_status_id_str'] as String?;
  final handle = legacy['in_reply_to_screen_name'] as String?;
  return id == null && handle == null
      ? null
      : ReplyTo(postId: id, handle: handle);
}

/// Reads the note readers added. X gives its links and hashtags in a shape of their own.
ReadersNote? _readersNoteOf(dynamic note) {
  if (note is! Json) return null;
  final text = note['text'] as String? ?? '';
  final ranges = <TextRange>[
    for (final entity in jsonObjects(note['entities']))
      if ((entity['fromIndex'], entity['toIndex']) case (final int start, final int end))
        if (_notePart(text, start, end, entity['ref']) case final part?) (start: start, end: end, part: part),
  ];
  return ReadersNote(cutText(text, ranges));
}

TextPart? _notePart(String text, int start, int end, dynamic ref) => switch (ref) {
  {'url': final String url} => LinkPart(String.fromCharCodes(text.runes.skip(start).take(end - start)), url),
  {'type': 'TimelineRichTextHashtag', 'text': final String tag} => TagPart(tag),
  _ => null,
};

/// The link X cut at the end of a preview: X tells nothing of it, so it has no address to show.
final _cutLinkAtEnd = RegExp(r'(?:^|\s+|(?<=\())ht(?:tps?(?::/{0,2}\S*)?|tp?)?…$');

/// X sends the preview of a post with its fields one level up.
Json _withPreviewAsLegacy(Json preview) => {
  ...preview,
  'views': preview['view_count'],
  'legacy': {
    for (final field in const ['entities', 'created_at', 'favorite_count', 'quote_count', 'reply_count', 'retweet_count'])
      field: preview[field],
    'id_str': preview['rest_id'],
    'conversation_id_str': preview['rest_id'],
    'full_text': (preview['text'] as String? ?? '').replaceFirst(_cutLinkAtEnd, '…'),
    'in_reply_to_status_id_str': preview['reply_to_results']?['rest_id'],
  },
};
