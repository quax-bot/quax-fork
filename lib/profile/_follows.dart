import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/post/author.dart';
import 'package:quax/ui/users_screen.dart';

/// The accounts [author] follows, or those that follow them.
UsersScreen profileFollowsScreen(BuildContext context, SocialNetwork network, Author author, {required bool following}) {
  final l10n = L10n.of(context);
  final seenIds = <String>{};
  return UsersScreen(
    title: following ? l10n.following : l10n.followers,
    fetch: (cursor) async {
      if (cursor == null) seenIds.clear();
      final page = await network.follows(author, following: following, cursor: cursor);
      final next = page.nextCursor;
      final fresh = page.items.where((account) => seenIds.add(account.id)).toList();
      final end = next == null || next.isEmpty || next == '0' || next == cursor || fresh.isEmpty;
      return (items: fresh, nextCursor: end ? null : next);
    },
    errorPrefix: (l10n) => l10n.unable_to_load_the_list_of_follows,
    newPageErrorPrefix: (l10n) => l10n.unable_to_load_the_next_page_of_follows,
    emptyMessage: following
        ? l10n.this_user_does_not_follow_anyone
        : l10n.this_user_does_not_have_anyone_following_them,
  );
}
