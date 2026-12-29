import 'package:flutter_test/flutter_test.dart';
import 'package:quax/client/x_links.dart';
import 'package:quax/network/link_target.dart';
import 'package:quax/network/profile_tab.dart';

void main() {
  Future<LinkTarget?> parse(String url) => resolveXLink(Uri.parse(url));

  T opened<T extends LinkTarget>(LinkTarget? target, String reason) {
    expect(target, isA<T>(), reason: reason);
    return target as T;
  }

  group('resolveXLink()', () {
    group('profile links', () {
      test('Should read a plain profile link', () async {
        final profile = opened<ProfileLink>(await parse('https://x.com/DogsTrust'),
            'A link holding only a user name should be read as a profile link');

        expect(profile.account.handle, 'DogsTrust',
            reason: 'The profile screen loads the account from this name, so it should be the '
                'single path part of the link');
        expect(profile.tab, isNull,
            reason: 'A plain profile link names no tab, so none should be preselected');
      });

      test('Should open the matching tab for a known sub path', () async {
        final replies = opened<ProfileLink>(
            await parse('https://x.com/DogsTrust/with_replies'),
            '/with_replies names an account, so it should be read as a profile link');
        expect(replies.tab, ProfileTab.postsAndReplies,
            reason: 'X uses /with_replies for the posts and replies tab, so that tab should open');

        final media = opened<ProfileLink>(await parse('https://x.com/DogsTrust/media'),
            '/media names an account, so it should be read as a profile link');
        expect(media.tab, ProfileTab.media,
            reason: 'X uses /media for the media tab, so that tab should open');
      });

      test('Should accept a sub path QuaX cannot show but open no tab', () async {
        final profile = opened<ProfileLink>(await parse('https://x.com/DogsTrust/lists'),
            '/lists is still a valid account link, so the profile should open instead of the '
                'link being handed to the browser');

        expect(profile.tab, isNull,
            reason: 'There is no Lists tab in QuaX, so no tab should be preselected');
      });

      test('Should ignore a slash at the end of the link', () async {
        final profile = opened<ProfileLink>(await parse('https://x.com/DogsTrust/'),
            'A slash at the end does not change what the link points to, so it should still be '
                'read as a profile');

        expect(profile.account.handle, 'DogsTrust',
            reason: 'The trailing slash should not be read as an empty second path part');
      });
    });

    group('post links', () {
      test('Should read a status link', () async {
        final post = opened<PostLink>(await parse('https://x.com/DogsTrust/status/1729'),
            '/status/ is the normal shape of a link to one tweet, so it should be read as a post '
                'and not as a profile');

        expect(post.handle, 'DogsTrust',
            reason: 'The author should be read from the link, so the tweet can be shown before '
                'it finishes loading');
        expect(post.id, '1729',
            reason: 'This id is sent to the API to load the tweet, so it should be the last path '
                'part and nothing else');
        expect(post.photoNumber, isNull,
            reason: 'This link points at the tweet and not at one of its images, so no image '
                'number should be set');
        expect(post.opensMedia, isFalse,
            reason: 'Only a link ending in .jpg or .mp4 points straight at a file, so this one '
                'should not open its media');
      });

      test('Should read a topic link, which has no user name', () async {
        final post = opened<PostLink>(await parse('https://x.com/i/topics/tweet/1729'),
            'This link points at one tweet, so it should be read as a post. Reading it as '
                'anything else sends the user to the wrong screen when they tap it');

        expect(post.id, '1729',
            reason: 'The id should be the last path part, the one after "tweet"');
        expect(post.handle, isNull,
            reason: 'This kind of link carries no user name, so none should be invented. A made '
                'up one would open the wrong profile when the user taps it');
      });

      test('Should read the photo number of a media link', () async {
        final post = opened<PostLink>(
            await parse('https://x.com/DogsTrust/status/1729/photo/2'),
            'A /photo/ link still points at a tweet, so it should be read as a post');

        expect(post.photoNumber, 2,
            reason: 'This number decides which image of the tweet opens in full screen, so it '
                'should be read from the link');
      });

      test('Should remove the FxEmbed file ending and open the media', () async {
        final post = opened<PostLink>(await parse('https://x.com/DogsTrust/status/1729.jpg'),
            'The .jpg ending does not stop this from being a link to a tweet, so it should be '
                'read as a post');

        expect(post.id, '1729',
            reason: 'The id is sent to the API, so the .jpg ending should be stripped first');
        expect(post.opensMedia, isTrue,
            reason: 'This link should open the image rather than the tweet, and opensMedia is '
                'the flag that says so');
      });
    });

    group('community links', () {
      test('Should read the id of a community link', () async {
        final community = opened<CommunityLink>(
            await parse('https://x.com/i/communities/1472249315724771329'),
            '/i/communities/<id> is the address of a community');

        expect(community.id, '1472249315724771329', reason: 'The community screen loads the community from this id');
        expect(community.about, isFalse, reason: 'A plain community link opens on its posts');
      });

      test('Should open the about tab of an /about link', () async {
        final community = opened<CommunityLink>(
            await parse('https://x.com/i/communities/1472249315724771329/about'),
            'The /about page still names a community');

        expect(community.about, isTrue, reason: 'X uses /about for the rules and description of the community');
      });

      test('Should not read a community link without an id', () async {
        expect(await parse('https://x.com/i/communities/suggested'), isNull,
            reason: 'The list of suggested communities is not a community, so it should go to the browser');
      });
    });

    group('list links', () {
      test('Should read the id of a list link', () async {
        final list = opened<ListLink>(
            await parse('https://x.com/i/lists/1273859202318864390'), '/i/lists/<id> is the address of a list');

        expect(list.id, '1273859202318864390', reason: 'The list screen loads the list from this id');
        expect(list.members, isFalse, reason: 'A plain list link opens on its posts');
      });

      test('Should open the members of a /members link', () async {
        final list = opened<ListLink>(
            await parse('https://x.com/i/lists/1273859202318864390/members'), 'A /members link is still a list link');

        expect(list.members, isTrue, reason: 'On X, /members shows the accounts of the list');
      });

      test('Should not read a list link without an id', () async {
        expect(await parse('https://x.com/i/lists/create'), isNull,
            reason: '/i/lists/create makes a new list. There is no list to open, so the browser should open it');
      });
    });

    group('space links', () {
      test('Should read the id of a space link, and of its /peek page', () async {
        for (final url in ['https://x.com/i/spaces/1nxeLMgMZVEJX', 'https://x.com/i/spaces/1nxeLMgMZVEJX/peek']) {
          final space = opened<SpaceLink>(await parse(url), '$url is the address of a space');

          expect(space.id, '1nxeLMgMZVEJX', reason: 'The space screen loads the space from this id');
        }
      });

      test('Should not read a space link without an id', () async {
        expect(await parse('https://x.com/i/spaces'), isNull,
            reason: 'The list of spaces is not a space, so it should go to the browser');
      });
    });

    group('unknown links', () {
      test('Should open nothing for the site root', () async {
        expect(await parse('https://x.com/'), isNull,
            reason: 'The site root names no account and no tweet, so nothing should be opened');
      });

      test('Should open nothing for a path that is neither a profile nor a post', () async {
        expect(await parse('https://x.com/i/flow/login'), isNull,
            reason: 'An x.com path we do not handle should go to the browser rather than open an '
                'empty profile called "i"');
      });
    });

    group('hosts', () {
      test('Should read a link from a subdomain of a site that embeds posts', () async {
        final post = opened<PostLink>(await parse('https://d.fxtwitter.com/DogsTrust/status/123'),
            'Embedding sites serve the same paths as x.com on their subdomains');
        expect(post.id, '123', reason: 'The post id should be read from the path like on x.com');
      });

      test('Should not read a link from a site that only ends like one QuaX opens', () async {
        expect(await parse('https://evilfixupx.com/DogsTrust'), isNull,
            reason: 'Another site could otherwise make QuaX open what it wants as a profile or a post');
      });
    });

    // TODO(test): resolveXLink follows t.co links over the network before reading them again. Testing
    // that needs the fake http client from the mock server work, so it is not covered here.
  });

  group('The photo number of a post link', () {
    int? photoNumber(String rest) => parsePostLink(Uri.parse('https://x.com/user/status/1/$rest'))!.photoNumber;

    test('Should read the number after a "photo" part', () {
      expect(photoNumber('photo/3'), 3, reason: 'The number right after "photo" tells which photo to open');
    });

    test('Should be null when the part is not "photo"', () {
      expect(photoNumber('video/3'), isNull,
          reason: 'Only "photo" links carry an image number, so any other word should give null '
              'rather than the number that follows it');
    });

    test('Should be null when the number is missing or not a number', () {
      expect(photoNumber('photo'), isNull,
          reason: 'A link that stops too early should give null and should not throw a RangeError');
      expect(photoNumber('photo/x'), isNull, reason: 'Text that is not a number should give null rather than throw');
    });
  });

  group('parsePostLink()', () {
    test('Should read the handle and id of a quoted post permalink', () {
      final post = parsePostLink(Uri.parse('https://twitter.com/quax_tests/status/2095934459606376826'));

      expect(post?.handle, 'quax_tests',
          reason: 'The handle is needed to open the post and to search it in the Wayback Machine');
      expect(post?.id, '2095934459606376826', reason: 'The id should be the path part after /status/');
    });

    test('Should give null for a link that is not a post', () {
      expect(parsePostLink(Uri.parse('https://x.com/quax_tests')), isNull,
          reason: 'A profile link holds no post, so nothing should be read from it');
    });
  });

  group('waybackSearchUri()', () {
    test('Should list the captures of the post under its twitter.com address', () {
      expect(waybackSearchUri('quax_tests', '2095934459606376826').toString(),
          'https://web.archive.org/web/*/twitter.com/quax_tests/status/2095934459606376826*',
          reason: 'Most captures predate x.com, and the trailing star also matches the variants with a query');
    });
  });
}
