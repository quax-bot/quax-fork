import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/ui/pills.dart';
import 'package:quax/utils/urls.dart';
import 'package:share_plus/share_plus.dart';

/// Shares the link to a page, on the site chosen in the settings if it is one of X.
class ShareLinkButton extends StatelessWidget {
  final String url;

  const ShareLinkButton(this.url, {super.key});

  @override
  Widget build(BuildContext context) {
    final link = sharedLink(PrefService.of(context), url);
    return DiscButton(
      icon: Icons.ios_share,
      label: L10n.of(context).share,
      onPressed: () => SharePlus.instance.share(ShareParams(text: link)),
    );
  }
}
