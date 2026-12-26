import 'package:material_ui/material_ui.dart';
import 'package:quax/client/client.dart';
import 'package:quax/tweet/tweet.dart';
import 'package:quax/utils/iterables.dart';

class TweetConversation extends StatefulWidget {
  final String id;
  final String? username;
  final bool isPinned;
  final List<TweetWithCard> tweets;

  /// The post whose page this is, drawn larger than the others.
  final String? openedId;
  final bool articleLoading;
  final int initialMediaIndex;

  const TweetConversation(
      {super.key,
      required this.id,
      required this.username,
      required this.isPinned,
      required this.tweets,
      this.openedId,
      this.articleLoading = false,
      this.initialMediaIndex = 0});

  @override
  State<TweetConversation> createState() => _TweetConversationState();
}

class _TweetConversationState extends State<TweetConversation> {
  bool _isOpened(TweetWithCard tweet) => widget.openedId != null && tweet.idStr == widget.openedId;

  @override
  Widget build(BuildContext context) {
    if (widget.tweets.length == 1) {
      return TweetTile(
          tweet: widget.tweets.first,
          currentUsername: widget.username,
          isPinned: widget.isPinned,
          tweetOpened: _isOpened(widget.tweets.first),
          articleLoading: widget.articleLoading,
          initialMediaIndex: widget.initialMediaIndex);
    }

    var tiles = <Widget>[];
    var tweets = widget.tweets.sorted((a, b) => a.idStr!.compareTo(b.idStr!)).toList(growable: false);

    for (var i = 0; i < tweets.length; i++) {
      tiles.add(TweetTile(
          tweet: tweets[i],
          currentUsername: widget.username,
          isPinned: widget.isPinned && i == 0,
          tweetOpened: _isOpened(tweets[i]),
          addSeparator: i == tweets.length - 1 || _isOpened(tweets[i]),
          // The line stops at the opened post, whose text takes its place
          threadConnectTop: i > 0 && !_isOpened(tweets[i - 1]),
          threadConnectBottom: i < tweets.length - 1,
          initialMediaIndex: tweets[i].idStr == widget.id ? widget.initialMediaIndex : 0));
    }

    return Column(children: tiles);
  }
}
