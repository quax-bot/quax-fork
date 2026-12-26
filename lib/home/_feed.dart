import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:provider/provider.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/_feed_shell.dart';
import 'package:quax/group/feed_scroll_controller.dart';
import 'package:quax/group/group_model.dart';
import 'package:quax/group/group_screen.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';
import 'package:quax/home/_feed_picker.dart';
import 'package:quax/home/_for_you.dart';
import 'package:quax/home/home_feeds.dart';
import 'package:quax/tweet/paginated_tweet_list.dart';

class FeedScreen extends StatefulWidget {
  final FeedScrollController scrollController;

  const FeedScreen({super.key, required this.scrollController});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  final TweetFeedController _feedController = TweetFeedController();
  late final Disposer _stopObservingGroups;
  String? _shownId;

  @override
  void initState() {
    super.initState();
    final defaultTab = PrefService.of(context, listen: false).get<String>(optionHomeDefaultFeedTab);
    _show(feedIdOfTab(feedTabFromId(defaultTab)));
    _stopObservingGroups = context.read<GroupsModel>().observer(onState: _leaveDeletedGroup);
  }

  @override
  void dispose() {
    _stopObservingGroups();
    super.dispose();
  }

  /// Following takes the place of a group deleted while shown.
  void _leaveDeletedGroup(List<SubscriptionGroup> groups) {
    final id = _shownId;
    if (id == null || id == followingFeedId || groups.any((group) => group.id == id)) return;
    setState(() => _show(followingFeedId));
  }

  void _show(String? id) {
    _shownId = id;
    context.read<ShownFeedId?>()?.showInMainFeed(id);
  }

  @override
  Widget build(BuildContext context) => ScopedBuilder<GroupsModel, List<SubscriptionGroup>>(
    store: context.read<GroupsModel>(),
    onState: (context, groups) {
      final feeds = homeFeeds(context, groups);
      return _feed(context, feeds, feeds.firstWhere((feed) => feed.id == _shownId, orElse: () => feeds.first));
    },
  );

  Widget _feed(BuildContext context, List<HomeFeed> feeds, HomeFeed shown) {
    final id = shown.id;
    final groupId = id ?? followingFeedId;
    return GroupFeedShell(
      key: ValueKey(groupId),
      scrollController: widget.scrollController,
      groupId: groupId,
      titleBuilder: (_) => FeedPicker(feeds: feeds, shown: shown, onPicked: (feed) => setState(() => _show(feed.id))),
      actionsBuilder: (context) =>
          defaultGroupActions(context, model: context.read<GroupModel>(), showMore: id != null),
      bodyBuilder: (context) => id == null
          ? ForYouTweets(_feedController, type: 'profile', includeReplies: false, pref: PrefService.of(context))
          : SubscriptionGroupScreenContent(id: id),
    );
  }
}
