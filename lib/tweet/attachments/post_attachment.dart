import 'package:material_ui/material_ui.dart';
import 'package:quax/network/networks.dart';
import 'package:quax/post/attachment.dart';
import 'package:quax/post/post.dart';
import 'package:quax/tweet/attachment_block.dart';
import 'package:quax/tweet/attachments/link_preview_card.dart';
import 'package:quax/tweet/attachments/poll_card.dart';
import 'package:quax/tweet/attachments/readers_note.dart';
import 'package:quax/tweet/attachments/unsupported_card.dart';
import 'package:quax/tweet/attachments/x_native_card.dart';
import 'package:quax/tweet/tweet.dart';
import 'package:quax/tweet/unavailable_tweet.dart';

/// Draws an [attachment] of [post].
class PostAttachment extends StatelessWidget {
  final Post post;
  final Attachment attachment;

  /// The account whose profile shows the post.
  final String? profileId;

  const PostAttachment(this.attachment, {super.key, required this.post, this.profileId});

  @override
  Widget build(BuildContext context) {
    final network = networkOf(post.id);
    return switch (attachment) {
      Quote(:final post) when post.isUnavailable => UnavailableTweetCard(post: post, margin: attachmentMargin),
      Quote(:final post) => TweetTile(tweet: post, profileId: profileId, isQuotedTweet: true),
      final LinkPreview preview => LinkPreviewCard(preview: preview, username: post.author.handle),
      final Poll poll => PollCard(poll: poll, username: post.author.handle),
      ReadersNote(:final text) => ReadersNoteCard(text: text, network: network),
      final NativeAttachment attachment =>
        nativeCardOf(context, attachment) ?? UnsupportedCard(postUrl: network?.postUrl(post) ?? ''),
    };
  }
}
