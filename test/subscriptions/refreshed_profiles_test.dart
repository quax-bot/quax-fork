import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/x_timeline.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/post/attachment.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/post.dart';
import 'package:quax/subscriptions/refreshed_profiles.dart';

import '../fixtures.dart';

/// A page of the subscriptions feed of @FlutterDev and @dart_lang
PostPage _feedPage() {
  final feed =
      fixture('SearchTimeline', 'from-flutterdev-or-from-dart-lang-filter-replies-filter-retweets', unstable: true);
  return parsePostSearch(feed.body);
}

UserSubscription _subscriptionTo(Author user, {String? name, String? picture}) => UserSubscription(
    id: user.id,
    screenName: user.handle,
    name: name ?? user.name,
    profileImageUrlHttps: picture ?? user.avatarUrl,
    verified: false,
    createdAt: DateTime(2026),
    inFeed: true);

Author _firstAuthorOf(PostPage page) => authorsOf(page.conversations).first;

void main() {
  test('Should replace the picture an account changed since it was subscribed to', () {
    final author = _firstAuthorOf(_feedPage());
    final stale = _subscriptionTo(author, picture: 'https://pbs.twimg.com/profile_images/1/deleted_normal.jpg');

    final refreshed = refreshedSubscriptions([stale], [author]);

    expect(author.avatarUrl, isNotNull, reason: 'The recorded feed should send the picture of its authors');
    expect(refreshed[author.id]?.profileImageUrlHttps, author.avatarUrl,
        reason: 'The old link stops working once the account changes its picture, see #283');
  });

  test('Should replace the name an account changed since it was subscribed to', () {
    final author = _firstAuthorOf(_feedPage());

    final refreshed = refreshedSubscriptions([_subscriptionTo(author, name: 'Old name')], [author]);

    expect(refreshed[author.id]?.name, author.name, reason: 'The list should show the name the account uses now');
  });

  test('Should not save anything when the profile did not change', () {
    final page = _feedPage();
    final subscriptions = authorsOf(page.conversations).map(_subscriptionTo).toList();

    expect(refreshedSubscriptions(subscriptions, authorsOf(page.conversations)), isEmpty,
        reason: 'Every feed load goes through here, so an unchanged profile must not write to the database');
  });

  test('Should ignore the authors the user is not subscribed to', () {
    final page = _feedPage();
    final stranger = UserSubscription(
        id: '1',
        screenName: 'stranger',
        name: 'Stranger',
        profileImageUrlHttps: null,
        verified: false,
        createdAt: DateTime(2026),
        inFeed: true);

    expect(refreshedSubscriptions([stranger], authorsOf(page.conversations)), isEmpty,
        reason: 'Only the accounts in the subscriptions have a stored profile to refresh');
  });

  test('Should keep the stored picture when X sent none', () {
    final author = _firstAuthorOf(_feedPage());
    final stored = _subscriptionTo(author);
    final withoutPicture = Author(id: author.id, name: author.name, handle: author.handle);

    expect(refreshedSubscriptions([stored], [withoutPicture]), isEmpty,
        reason: 'A missing field in the answer of X says nothing about the picture of the account');
  });

  test('Should refresh the author of a reposted or quoted post as well', () {
    const picture = 'https://pbs.twimg.com/profile_images/42/new_normal.jpg';
    const other = Author(id: '42', name: 'Other', handle: 'other', avatarUrl: picture);
    final author = _firstAuthorOf(_feedPage());

    for (final (kind, post) in [
      ('repost', Post(id: '1', author: author, repostOf: const Post(id: '2', author: other))),
      ('quote', Post(id: '1', author: author, attachments: const [Quote(Post(id: '2', author: other))])),
    ]) {
      final refreshed = refreshedSubscriptions([
        _subscriptionTo(other, picture: 'old'),
      ], authorsOf([Conversation.of(post)]));

      expect(refreshed['42']?.profileImageUrlHttps, picture,
          reason: 'The author of a $kind is sent whole by X, so it is as fresh as the one who posted it');
    }
  });
}
