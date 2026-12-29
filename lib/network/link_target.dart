import 'package:quax/network/account_ref.dart';
import 'package:quax/network/profile_tab.dart';

/// What a link to a social network opens in QuaX.
sealed class LinkTarget {
  const LinkTarget();
}

class ProfileLink extends LinkTarget {
  final AccountRef account;
  final ProfileTab? tab;

  const ProfileLink(this.account, {this.tab});
}

class PostLink extends LinkTarget {
  final String id;

  /// The handle of the author, when the link tells it.
  final String? handle;

  /// The photo to open, counted from 1.
  final int? photoNumber;

  /// Whether to open its media full screen.
  final bool opensMedia;

  const PostLink(this.id, {this.handle, this.photoNumber, this.opensMedia = false});
}

class CommunityLink extends LinkTarget {
  final String id;
  final bool about;

  const CommunityLink(this.id, {this.about = false});
}

class ListLink extends LinkTarget {
  final String id;
  final bool members;

  const ListLink(this.id, {this.members = false});
}

class SpaceLink extends LinkTarget {
  final String id;

  const SpaceLink(this.id);
}

/// A shortened link: what it leads to may be on any network, or on none.
class RedirectLink extends LinkTarget {
  final Uri destination;

  const RedirectLink(this.destination);
}
