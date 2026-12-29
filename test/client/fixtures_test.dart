import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/x_profile.dart';
import 'package:quax/client/x_timeline.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/conversation.dart';
import 'package:quax/post/post.dart';

import '../fixtures.dart';

/// Every tweet in a timeline, threads flattened.
List<Post> allTweets(PostPage status) =>
    status.conversations.expand((conversation) => conversation.posts).toList();

/// The check that matters most across every fixture: X stopped sending a
/// `legacy` block on users, and the code used to skip the author silently when
/// it was missing. A tweet without an author renders blank, without an error.
void expectEveryTweetHasAnAuthor(List<Post> tweets, Fixture fixture) {
  final orphans = tweets
      .where((tweet) => !tweet.isUnavailable)
      .where((tweet) => tweet.author.handle.isEmpty)
      .map((tweet) => tweet.id)
      .toList();
  expect(orphans, isEmpty,
      reason: 'Every tweet should carry its author. ${orphans.length} of ${tweets.length} '
          'have none, so they would render with no name and no avatar. '
          'Fixture: ${fixture.path}');
}

void main() {
  // parseProfile words its errors through L10n, so the delegate has to be
  // loaded before any of them can be raised.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await L10n.load(const Locale('en'));
  });

  group('UserByScreenName', () {
    for (final fixture in fixturesOf('UserByScreenName')) {
      test(fixture.scenario, () {
        Profile? profile;
        TwitterError? error;
        try {
          profile = parseProfile(fixture.body, fixture.sourceUrl);
        } on TwitterError catch (thrown) {
          error = thrown;
        }

        if (profile == null) {
          // A profile that cannot be read must say why. Silence here shows as a
          // blank screen with no explanation.
          expect(error?.code, anyOf(50, 63, -1),
              reason: 'An unreadable profile should raise a known error: 50 not found, '
                  '63 suspended, -1 otherwise unavailable');
          return;
        }

        final author = profile.author;
        expect(author.id, isNotEmpty,
            reason: 'The profile should keep its numeric id, which every later request needs');
        expect(author.handle, isNotEmpty,
            reason: 'The profile should keep its handle, which titles the screen');
        expect(author.name, isNotEmpty,
            reason: 'The profile should keep its display name');
        expect(author.joinedAt, isNotNull,
            reason: 'The join date should parse from the X date format');
        expect(author.avatarUrl, isNotNull,
            reason: 'The avatar URL should be read, now that it moved out of the legacy block');
        expect(profile.followers, isNotNull,
            reason: 'The follower count should be read from relationship_counts');
        expect(profile.following, isNotNull,
            reason: 'The count of followed accounts should be read from relationship_counts');
      });
    }
  });

  group('Unavailable posts', () {
    test('Should keep a deleted post opened directly as an unavailable post', () {
      final fixture = fixturesOf('TweetDetail').firstWhere((f) => f.path.endsWith('2095934459606376826.json'));
      final conversations = parsePostDetail(fixture.body).conversations;

      expect(conversations.map((one) => one.id), ['2095934459606376826'],
          reason: 'X sends an empty entry for the opened post, which should still be listed, '
              'otherwise the screen says the user has no posts');
      expect(conversations.single.posts.single.isUnavailable, isTrue,
          reason: 'The empty entry should show as an unavailable post');
    });
  });

  group('Next replies', () {
    test('Should not ask for more replies when X ends the conversation at the bottom', () {
      final status = parsePostDetail(fixture('TweetDetail', '2095915984624275852').body);

      expect(status.nextCursor, isNull,
          reason: 'X still sends a Bottom cursor under a short thread, which the website never follows');
    });

    test('Should ask for more replies when X leaves the bottom of the conversation open', () {
      final status = parsePostDetail(fixture('TweetDetail', '2026390853309063292').body);

      expect(status.nextCursor, isNotNull, reason: 'A post with many replies goes on, as the website loads its page 2');
    });
  });

  group('TweetDetail', () {
    for (final fixture in fixturesOf('TweetDetail')) {
      test(fixture.scenario, () {
        final tweets = allTweets(parsePostDetail(fixture.body));
        expect(tweets, isNotEmpty,
            reason: 'Opening a tweet should yield at least the tweet itself');
        expectEveryTweetHasAnAuthor(tweets, fixture);
      });
    }
  });

  for (final operation in ['UserOriginalsTimeline', 'UserTweetsAndReplies', 'UserVideoTimeline', 'UserPhotoTimeline']) {
    group(operation, () {
      for (final fixture in fixturesOf(operation)) {
        test(fixture.scenario, () {
          final tweets = allTweets(parseUserPosts(fixture.body, withPinned: true));
          final hasTweets = jsonEncode(fixture.body).contains('"__typename":"Tweet"');

          expect(tweets.isNotEmpty, hasTweets,
              reason: 'A profile timeline should yield its tweets, and none when X sends none. Fixture: ${fixture.path}');
          expectEveryTweetHasAnAuthor(tweets, fixture);
        });
      }
    });
  }

  group('SearchTimeline', () {
    // An error X answered instead of a timeline is checked in x_api_error_test.dart
    for (final fixture in fixturesOf('SearchTimeline').where((fixture) => fixture.body['errors'] == null)) {
      test(fixture.scenario, () {
        // The People tab answers under another root, and the parser returns an
        // empty status rather than throwing. That is the behaviour under test.
        expectEveryTweetHasAnAuthor(allTweets(parsePostSearch(fixture.body)), fixture);
      });
    }
  });

  for (final operation in ['Following', 'Followers']) {
    group(operation, () {
      for (final fixture in fixturesOf(operation)) {
        test(fixture.scenario, () {
          final page = parseFollows(fixture.body);
          final recorded = '"itemType":"TimelineUser"'.allMatches(jsonEncode(fixture.body)).length;

          expect(page.items, hasLength(recorded),
              reason: 'Each account in the list should be read with its handle. '
                  'They used to be dropped whole when the legacy block went missing.');
        });
      }
    });
  }
}
