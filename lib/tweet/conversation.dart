import 'package:material_ui/material_ui.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/post.dart';
import 'package:quax/tweet/tweet.dart';

class TweetConversation extends StatelessWidget {
  final Conversation conversation;

  /// The account whose profile shows the conversation.
  final String? profileId;

  /// The post whose page this is.
  final String? openedId;
  final bool articleLoading;

  /// The photo or video shown first in the post that names the conversation.
  final int initialMediaIndex;

  const TweetConversation(
    this.conversation, {
    super.key,
    this.profileId,
    this.openedId,
    this.articleLoading = false,
    this.initialMediaIndex = 0,
  });

  /// On the page of a post, the one that starts the conversation is drawn larger than the replies.
  bool _isLarge(Post post) => openedId != null && post.replyTo?.postId == null;

  @override
  Widget build(BuildContext context) {
    final posts = conversation.posts;
    return Column(
      children: [
        for (final (index, post) in posts.indexed)
          TweetTile(
            tweet: post,
            profileId: profileId,
            isPinned: conversation.isPinned && index == 0,
            tweetOpened: openedId != null && post.id == openedId,
            large: _isLarge(post),
            articleLoading: articleLoading,
            threadConnectTop: index > 0,
            threadConnectBottom: index < posts.length - 1,
            initialMediaIndex: post.id == conversation.id ? initialMediaIndex : 0,
          ),
      ],
    );
  }
}
