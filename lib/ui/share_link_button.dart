import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/ui/pills.dart';
import 'package:quax/utils/urls.dart';
import 'package:share_plus/share_plus.dart';

/// Shares a link to a page.
class ShareLinkButton extends StatelessWidget {
  final String Function(BuildContext context) _linkIn;

  /// Shares the page of X at [path], such as `/i/lists/1`, on the domain chosen in the settings.
  ShareLinkButton({super.key, required String path})
    : _linkIn = ((context) => '${shareBaseUrlOf(PrefService.of(context))}$path');

  /// Shares [link] as it is.
  ShareLinkButton.to(String link, {super.key}) : _linkIn = ((_) => link);

  @override
  Widget build(BuildContext context) {
    final link = _linkIn(context);
    return DiscButton(
      icon: Icons.ios_share,
      label: L10n.of(context).share,
      onPressed: () => SharePlus.instance.share(ShareParams(text: link)),
    );
  }
}
