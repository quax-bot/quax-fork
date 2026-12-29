import 'package:flutter_test/flutter_test.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';
import 'package:quax/utils/urls.dart';

void main() {
  group('isWebLink()', () {
    test('Should accept a web link', () {
      expect(isWebLink('https://example.com/page'), isTrue, reason: 'Links of posts are meant to open in the browser');
      expect(isWebLink('HTTP://example.com'), isTrue, reason: 'The case of a scheme does not matter');
    });

    test('Should refuse a link that would launch another app', () {
      expect(isWebLink('tel:+33123456789'), isFalse,
          reason: 'A tap on a link should never start a call, or any app other than the browser');
      expect(isWebLink('intent://scan/#Intent;scheme=zxing;end'), isFalse,
          reason: 'An intent link can start any app with the data it carries');
    });

    test('Should refuse a link without a scheme', () {
      expect(isWebLink('example.com'), isFalse, reason: 'The browser cannot open a link that names no scheme');
    });
  });

  group('sharedLink()', () {
    const post = 'https://x.com/quax_tests/status/42';

    test('Should share x.com links when no site is chosen', () {
      expect(sharedLink(PrefServiceCache(defaults: {optionShareBaseUrl: ''}), post), post,
          reason: 'An empty setting means the user kept the default site');
      expect(sharedLink(PrefServiceCache(), post), post,
          reason: 'A setting never written should also fall back to x.com');
    });

    test('Should share links to the site chosen in the settings', () {
      expect(sharedLink(PrefServiceCache(defaults: {optionShareBaseUrl: 'https://fxtwitter.com'}), post),
          'https://fxtwitter.com/quax_tests/status/42', reason: 'The setting replaces x.com in every shared link');
    });

    test('Should not move a link of another network to the site chosen for X', () {
      const elsewhere = 'https://bsky.app/profile/bsky.app/post/3n2ozugncr22j';

      expect(sharedLink(PrefServiceCache(defaults: {optionShareBaseUrl: 'https://fxtwitter.com'}), elsewhere), elsewhere,
          reason: 'The site chosen only knows the posts of X');
    });
  });
}
