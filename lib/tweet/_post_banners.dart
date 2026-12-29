import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/post/post.dart';
import 'package:quax/profile/profile_arguments.dart';
import 'package:quax/status_arguments.dart';
import 'package:quax/tweet/tweet_card_style.dart';
import 'package:quax/ui/dates.dart';

const _badgeIconSize = 14.0;

class RepostBanner extends StatelessWidget {
  final Post repost;

  const RepostBanner({super.key, required this.repost});

  @override
  Widget build(BuildContext context) => PostBanner(
    icon: Icons.repeat,
    onTap: () => openProfile(context, ProfileScreenArguments.of(repost.author)),
    children: [
      TextSpan(
        text: L10n.of(context).this_tweet_user_name_retweeted(repost.author.name, switch (repost.createdAt) {
          final date? => createRelativeDate(date),
          null => '',
        }),
      ),
    ],
  );
}

class ReplyBanner extends StatelessWidget {
  final Post reply;

  const ReplyBanner({super.key, required this.reply});

  void _openRepliedTweet(BuildContext context) {
    final replyToId = reply.replyTo?.postId;
    if (replyToId == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(L10n.of(context).sorry_the_replied_tweet_could_not_be_found)));
      return;
    }
    openStatus(context, StatusScreenArguments(id: replyToId, handle: reply.replyTo?.handle));
  }

  @override
  Widget build(BuildContext context) => PostBanner(
    icon: Icons.reply,
    onTap: () => _openRepliedTweet(context),
    children: [
      TextSpan(text: '${L10n.of(context).replying_to} '),
      TextSpan(text: '@${reply.replyTo?.handle}', style: const TextStyle(fontWeight: FontWeight.bold)),
    ],
  );
}

/// A line above a post, with [icon] over the avatar.
class PostBanner extends StatelessWidget {
  final Function()? onTap;
  final IconData icon;
  final Iterable<InlineSpan> children;

  const PostBanner({super.key, this.onTap, required this.icon, required this.children});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      child: InkWell(
        onTap: onTap,
        child: Container(
          alignment: AlignmentDirectional.centerStart,
          padding: const EdgeInsetsDirectional.only(start: postTextStart - postAvatarGap - _badgeIconSize, end: postSideGap),
          child: RichText(
            text: TextSpan(style: theme.textTheme.bodySmall!.copyWith(color: color), children: [
              WidgetSpan(
                  child: Icon(icon, size: _badgeIconSize, color: color),
                  alignment: PlaceholderAlignment.middle),
              const WidgetSpan(child: SizedBox(width: postAvatarGap)),
              ...children
            ]),
          ),
        ),
      ),
    );
  }
}
