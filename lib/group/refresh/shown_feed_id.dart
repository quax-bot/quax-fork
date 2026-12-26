import 'package:flutter_triple/flutter_triple.dart';

/// Id of the main feed showing Following.
const followingFeedId = '-1';

/// The feed on screen: [followingFeedId], the id of a group, or null when no feed is on screen.
// A record, as a store cannot go back to a null state.
class ShownFeedId extends Store<({String? id})> {
  String? _homePage;
  String? _mainFeed;
  final List<({Object token, String id})> _openedGroups = [];

  ShownFeedId({this._mainFeed = followingFeedId}) : super((id: null));

  String? get id => state.id;

  /// Sets the page of the home screen on screen, by its id.
  void showHomePage(String pageId) {
    _homePage = pageId;
    _publish();
  }

  /// Sets the feed the home page shows: Following, a group, or null for For you.
  void showInMainFeed(String? id) {
    _mainFeed = id;
    _publish();
  }

  /// Puts a group opened over the home screen on screen, until [closeGroup] gets the token it returns.
  Object openGroup(String id) {
    final token = Object();
    _openedGroups.add((token: token, id: id));
    _publish();
    return token;
  }

  void closeGroup(Object token) {
    _openedGroups.removeWhere((group) => group.token == token);
    _publish();
  }

  void _publish() => update((id: _openedGroups.lastOrNull?.id ?? _homeFeedId()));

  String? _homeFeedId() {
    final page = _homePage;
    return page == null ? null : feedIdOfHomePage(page, mainFeed: _mainFeed);
  }
}

/// The feed a page of the home screen shows, if it shows one.
String? feedIdOfHomePage(String pageId, {String? mainFeed = followingFeedId}) => switch (pageId) {
  'feed' => mainFeed,
  _ when pageId.startsWith('group-') => pageId.substring('group-'.length),
  _ => null,
};
