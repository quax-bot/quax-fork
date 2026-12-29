import 'package:material_ui/material_ui.dart';
import 'package:quax/client/x_links.dart';
import 'package:quax/client/x_network.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/post.dart';
import 'package:quax/tweet/attachment_block.dart';
import 'package:quax/ui/link_style.dart';
import 'package:quax/utils/urls.dart';

/// Stands for a post that its network does not show. The captures of a post of X can be searched in the Wayback Machine
/// when its author is known.
class UnavailableTweetCard extends StatelessWidget {
  /// The post, whose text is the reason its network gives, if any.
  final Post post;
  final EdgeInsetsGeometry margin;

  const UnavailableTweetCard({
    super.key,
    required this.post,
    this.margin = const EdgeInsets.all(12),
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final Post(:id, :text, author: Author(:handle)) = post;

    return AttachmentBlock(
      margin: margin,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Icon(Icons.hide_source, size: 18, color: muted),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [
                Text(l10n.tweet_unavailable, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                Text(
                  text.isBlank ? l10n.tweet_unavailable_no_reason : text.plain,
                  style: TextStyle(fontSize: 13, height: 1.35, color: muted),
                ),
                if (handle.isNotEmpty && const XNetwork().owns(id))
                  TextButton(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: () => openUri(context, waybackSearchUri(handle, id).toString()),
                    child: Text(l10n.search_web_archive, style: linkStyle(context).copyWith(fontSize: 13)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
