import 'package:material_ui/material_ui.dart';
import 'package:quax/client/x_card.dart';
import 'package:quax/community/community.dart';
import 'package:quax/community/community_card.dart';
import 'package:quax/post/attachment.dart';
import 'package:quax/space/space_card.dart';
import 'package:quax/tweet/attachments/broadcast_card.dart';
import 'package:quax/tweet/attachments/grok_card.dart';
import 'package:quax/tweet/attachments/link_preview_card.dart';

/// Draws what only X has. Null when it is unknown, or lacks what it takes to be drawn.
Widget? nativeCardOf(BuildContext context, NativeAttachment attachment) => switch (attachment.kind) {
  XAttachment.broadcast => BroadcastCard.of(attachment.data),
  XAttachment.space => switch (attachment.data['id']?['string_value']) {
    final String id => SpaceCard(id: id),
    _ => null,
  },
  XAttachment.grokShare => switch (GrokShare.fromUnifiedCard(attachment.data)) {
    final share? => GrokShareCard(share: share),
    null => null,
  },
  XAttachment.community => switch (Community.fromUnifiedCard(attachment.data)) {
    final community? => CommunityCard(community: community, showBanner: showsCardPictures(context)),
    null => null,
  },
  _ => null,
};
