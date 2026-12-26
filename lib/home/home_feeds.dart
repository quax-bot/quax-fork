import 'package:material_ui/material_ui.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/group/refresh/shown_feed_id.dart';

typedef FeedTabTitleBuilder = String Function(BuildContext context);

enum FeedTab { following, foryou }

class FeedTabOption {
  final FeedTab id;
  final IconData icon;
  final FeedTabTitleBuilder titleBuilder;

  FeedTabOption(this.id, this.icon, this.titleBuilder);
}

final List<FeedTabOption> feedTabs = [
  FeedTabOption(FeedTab.following, Icons.people_outline, (c) => L10n.of(c).following),
  FeedTabOption(FeedTab.foryou, Icons.auto_awesome_outlined, (c) => L10n.of(c).foryou),
];

FeedTab feedTabFromId(String? id) => FeedTab.values.firstWhere((e) => e.name == id, orElse: () => FeedTab.following);

/// The id of the feed of [tab], or null for For you, which X makes itself.
String? feedIdOfTab(FeedTab tab) => switch (tab) {
  FeedTab.following => followingFeedId,
  FeedTab.foryou => null,
};

/// A feed the home page can show, with the [id] given by [feedIdOfTab] or the one of its group.
typedef HomeFeed = ({String? id, String name, IconData icon, Color? color});

List<HomeFeed> homeFeeds(BuildContext context, List<SubscriptionGroup> groups) => [
  for (final tab in feedTabs) (id: feedIdOfTab(tab.id), name: tab.titleBuilder(context), icon: tab.icon, color: null),
  for (final group in groups) (id: group.id, name: group.name, icon: group.iconData, color: group.color),
];
