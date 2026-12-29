import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/tweet/attachment_block.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/utils/urls.dart';

/// Stands for what QuaX cannot draw in the post at [postUrl].
class UnsupportedCard extends StatelessWidget {
  final String postUrl;

  const UnsupportedCard({super.key, required this.postUrl});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return StatusCard(
      margin: attachmentMargin,
      icon: Icons.web_asset_off_outlined,
      title: l10n.unsupported_card_title,
      details: l10n.unsupported_card,
      actions: [
        TextButton(onPressed: () => openInDefaultBrowser(postUrl), child: Text(l10n.open_in_browser)),
        FilledButton(
          onPressed: () => reportBug(
            context,
            prefix: (l10n) => l10n.unsupported_card_title,
            error: 'Unsupported card on $postUrl',
            stackTrace: null,
          ),
          child: Text(l10n.report),
        ),
      ],
    );
  }
}
