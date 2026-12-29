import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';
import 'package:url_launcher/url_launcher_string.dart';

const _channel = MethodChannel('browser_resolver');

Future<void> openInDefaultBrowser(String url) async {
  final packageName = await _channel.invokeMethod<String>('getDefaultBrowser');
  final intent = AndroidIntent(
    action: 'android.intent.action.VIEW',
    data: url,
    package: packageName,
  );
  await intent.launch();
}

const _xSite = 'https://x.com';

/// The link to share for [url]: a page of X is shared on the site chosen in the settings.
String sharedLink(BasePrefService prefs, String url) {
  final chosen = prefs.get<String>(optionShareBaseUrl) ?? '';
  return chosen.isEmpty || !url.startsWith('$_xSite/') ? url : url.replaceFirst(_xSite, chosen);
}

/// Whether [uri] opens a web page. A link of a post, or of a post from an imported backup, could otherwise launch any
/// app that handles its scheme
bool isWebLink(String uri) => const {'http', 'https'}.contains(Uri.tryParse(uri)?.scheme.toLowerCase());

/// Opens [uri] in the browser, unless it is no web link
Future<void> openUri(BuildContext context, String uri) async {
  if (!isWebLink(uri)) {
    return;
  }
  final embedded = PrefService.of(context).get(optionOpenLinksInEmbeddedBrowser) == true;
  await launchUrlString(
    uri,
    mode: embedded ? LaunchMode.inAppBrowserView : LaunchMode.externalApplication,
  );
}
