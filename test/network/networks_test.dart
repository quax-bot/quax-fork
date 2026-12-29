import 'package:flutter_test/flutter_test.dart';
import 'package:quax/network/link_target.dart';
import 'package:quax/network/networks.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/post.dart';

const _authors = [
  Author(id: '783214', handle: 'x', name: 'X'),
  Author(id: 'did:plc:z72i7hdynmk6r22z27h6tvur', handle: 'bsky.app', name: 'Bluesky'),
  Author(id: 'mastodon:13179', handle: 'Mastodon@mastodon.social', name: 'Mastodon'),
];

final _posts = [
  Post(id: '20', author: _authors[0]),
  Post(id: 'at://did:plc:z72i7hdynmk6r22z27h6tvur/app.bsky.feed.post/3l6oveex3ii2l', author: _authors[1]),
  Post(id: 'mastodon:post:1', author: _authors[2], url: 'https://mastodon.social/@Mastodon/1'),
];

void main() {
  for (final (index, network) in networks.indexed) {
    group(network.key, () {
      test('Should be the only network to own its ids', () {
        for (final id in [_authors[index].id, _posts[index].id]) {
          expect(
            networks.where((other) => other.owns(id)).toList(),
            [network],
            reason: 'The id $id alone tells which network to ask',
          );
        }
      });

      test('Should open the profiles it shares', () async {
        final link = Uri.parse(network.profileUrl(Profile(author: _authors[index])));
        final resolved = await resolveLink(link);

        expect(resolved?.network, network, reason: '$link is a link of this network');
        expect(resolved?.target, isA<ProfileLink>(), reason: 'The link to a profile opens it');
      });

      test('Should open the posts it shares', () async {
        final link = Uri.parse(network.postUrl(_posts[index]));
        final resolved = await resolveLink(link);

        expect(resolved?.network, network, reason: '$link is a link of this network');
        expect(resolved?.target, isA<PostLink>(), reason: 'The link to a post opens it');
      });

      test('Should have a tab to open its searches on', () {
        expect(network.search?.tabs, isNot(isEmpty), reason: 'A search opens on the first tab');
      });
    });
  }

  test('Should have keys that tell the networks apart', () {
    expect(networks.map((network) => network.key).toSet(), hasLength(networks.length), reason: 'The settings store them');
  });

  test('Should open nothing for a link no network knows', () async {
    expect(await resolveLink(Uri.parse('https://example.org/@someone/1')), isNull, reason: 'The browser opens it');
  });
}
