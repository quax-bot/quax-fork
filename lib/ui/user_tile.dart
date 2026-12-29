import 'package:material_ui/material_ui.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/network/network_badge.dart';
import 'package:quax/network/networks.dart';
import 'package:quax/profile/profile_arguments.dart';
import 'package:quax/subscriptions/follow_button.dart';
import 'package:quax/ui/user_avatar.dart';
import 'package:skeletonizer/skeletonizer.dart';

class UserTile extends StatelessWidget {
  final UserSubscription user;

  const UserTile({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.0)),
      leading: UserAvatar(uri: user.profileImageUrlHttps),
      title: Row(
        children: [
          Flexible(child: Text(user.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
          if (user.verified) const SizedBox(width: 6),
          if (user.verified) Icon(Icons.verified, size: 14, color: Theme.of(context).colorScheme.primary)
        ],
      ),
      subtitle: Row(
        children: [
          Flexible(child: Text(user.author.shownHandle ?? '', maxLines: 1, overflow: TextOverflow.ellipsis)),
          NetworkBadge(networkOf(user.id)),
        ],
      ),
      trailing: FollowButton(subscription: user),
      onTap: () => openProfile(context, ProfileScreenArguments.of(user.author)),
    );
  }
}

/// A made-up [UserTile], to draw as a skeleton.
class UserTileSkeleton extends StatelessWidget {
  const UserTileSkeleton({super.key});

  @override
  Widget build(BuildContext context) => UserTile(
    user: UserSubscription(
      id: '',
      screenName: BoneMock.name,
      name: BoneMock.name,
      profileImageUrlHttps: null,
      verified: false,
      createdAt: DateTime.now(),
      inFeed: false,
    ),
  );
}
