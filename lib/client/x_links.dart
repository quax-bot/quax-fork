import 'package:http/http.dart' as http;
import 'package:quax/client/chrome.dart';
import 'package:quax/network/account_ref.dart';
import 'package:quax/network/link_target.dart';
import 'package:quax/network/profile_tab.dart';

// The sites whose links QuaX opens, as listed in AndroidManifest.xml, with any of their subdomains
final _xHost = RegExp(r'^(?:[\w-]+\.)*(?:x\.com|twitter\.com|fxtwitter\.com|vxtwitter\.com|fixupx\.com)$');

bool isXHost(String host) => _xHost.hasMatch(host);

const _shortener = 't.co';

/// What a link of X opens. Only a shortened one sends a request.
Future<LinkTarget?> resolveXLink(Uri link) async {
  if (link.host == _shortener) {
    final destination = Uri.tryParse(await _destinationOf(link) ?? '');
    return destination == null || destination.host == _shortener ? null : RedirectLink(destination);
  }
  if (!isXHost(link.host)) return null;
  final parts = link.pathSegments.where((part) => part.isNotEmpty).toList();
  return _profileLink(parts) ?? _postLink(parts) ?? _communityLink(parts) ?? _listLink(parts) ?? _spaceLink(parts);
}

/// Reads a post link without resolving it, so not for t.co links.
PostLink? parsePostLink(Uri link) => _postLink(link.pathSegments);

/// Reads a community link of X without resolving it, so not for t.co links.
CommunityLink? parseCommunityLink(Uri link) => isXHost(link.host) ? _communityLink(link.pathSegments) : null;

/// Wayback Machine list of the captures of a post. Most predate x.com, and the trailing star also matches the
/// variants with a query.
Uri waybackSearchUri(String screenName, String id) =>
    Uri.parse('https://web.archive.org/web/*/twitter.com/$screenName/status/$id*');

/// Where a t.co link leads, or null when t.co could not be reached.
Future<String?> _destinationOf(Uri shortUrl) async {
  // Android refuses plain HTTP, and t.co answers the same over HTTPS
  final request = http.Request('GET', shortUrl.replace(scheme: 'https'))
    ..followRedirects = false
    ..headers.addAll(chromeHeaders);
  try {
    final response = await request.send();
    if (response.isRedirect || response.statusCode == 301 || response.statusCode == 302) {
      return response.headers['location'];
    }
    return response.request?.url.toString();
  } catch (_) {
    return null;
  }
}

/// The pages of a profile. QuaX opens the profile itself for those it does not have.
const _profilePages = <String, ProfileTab?>{
  'with_replies': ProfileTab.postsAndReplies,
  'media': ProfileTab.media,
  'highlights': null,
  'affiliates': null,
  'about': null,
  'topics': null,
  'lists': null,
};

// https://x.com/DogsTrust, and https://x.com/DogsTrust/media
ProfileLink? _profileLink(List<String> parts) => switch (parts) {
  [] || ['i', ...] => null,
  [final handle] => ProfileLink(AccountRef(handle: handle)),
  [final handle, final page, ...] when _profilePages.containsKey(page) => ProfileLink(
    AccountRef(handle: handle),
    tab: _profilePages[page],
  ),
  _ => null,
};

// https://x.com/DogsTrust/status/1729/photo/2, and https://x.com/i/topics/tweet/1729
PostLink? _postLink(List<String> parts) => switch (parts) {
  [final handle, 'status', final id, ...final rest] => _postLinkOf(id, rest, handle: handle),
  ['i', 'topics', 'tweet', final id, ...final rest] => _postLinkOf(id, rest),
  _ => null,
};

/// The link of a post may end with the extension of its media:
/// https://github.com/FxEmbed/FxEmbed?tab=readme-ov-file#direct-media-links
final _mediaExtension = RegExp(r'\.(?:jpg|mp4)$');

PostLink _postLinkOf(String id, List<String> rest, {String? handle}) => PostLink(
  id.replaceFirst(_mediaExtension, ''),
  handle: handle,
  opensMedia: _mediaExtension.hasMatch(id),
  photoNumber: switch (rest) {
    ['photo', final number, ...] => int.tryParse(number),
    _ => null,
  },
);

bool _isNumber(String text) => int.tryParse(text) != null;

// https://x.com/i/communities/1472249315724771329, and its /about page
CommunityLink? _communityLink(List<String> parts) => switch (parts) {
  ['i', 'communities', final id, ...final rest] when _isNumber(id) => CommunityLink(
    id,
    about: rest.firstOrNull == 'about',
  ),
  _ => null,
};

// https://x.com/i/lists/1273859202318864390, and its /members page
ListLink? _listLink(List<String> parts) => switch (parts) {
  ['i', 'lists', final id, ...final rest] when _isNumber(id) => ListLink(id, members: rest.firstOrNull == 'members'),
  _ => null,
};

// https://x.com/i/spaces/1nxeLMgMZVEJX, and its /peek page
SpaceLink? _spaceLink(List<String> parts) => switch (parts) {
  ['i', 'spaces', final id, ...] => SpaceLink(id),
  _ => null,
};
