import 'package:material_ui/material_ui.dart';

import 'package:quax/client/client.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/ui/paged_results.dart';
import 'package:quax/user.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/utils/paging.dart';

class ProfileFollows extends StatefulWidget {
  final UserWithExtra user;
  final String type;

  const ProfileFollows({super.key, required this.user, required this.type});

  @override
  State<ProfileFollows> createState() => _ProfileFollowsState();
}

class _ProfileFollowsState extends State<ProfileFollows> with AutomaticKeepAliveClientMixin<ProfileFollows> {
  late final CursorPagingController<String, UserWithExtra> _paging;

  final int _pageSize = 20;
  final Set<String> _seenIds = {};

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _paging = CursorPagingController<String, UserWithExtra>(_fetchPage);
  }

  @override
  void dispose() {
    _paging.dispose();
    super.dispose();
  }

  Future<CursorPage<String, UserWithExtra>> _fetchPage(String? cursor) async {
    var result = await Twitter.getProfileFollows(widget.user.idStr!, widget.type, cursor: cursor, count: _pageSize);

    final next = result.cursorBottom;
    final fresh = result.users.where((u) => u.idStr != null && _seenIds.add(u.idStr!)).toList();
    final end = next == null || next.isEmpty || next == '0' || next == cursor || fresh.isEmpty;
    return (items: fresh, nextCursor: end ? null : next);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = L10n.of(context);
    final following = widget.type == 'following';
    return Scaffold(
      appBar: AppBar(title: Text(following ? l10n.following : l10n.followers)),
      body: PagedResults<UserWithExtra>(
        controller: _paging.pagingController,
        itemBuilder: (_, user) => UserTile(user: UserSubscription.fromUser(user)),
        skeleton: const UserTileSkeleton(),
        errorPrefix: (l10n) => l10n.unable_to_load_the_list_of_follows,
        newPageErrorPrefix: (l10n) => l10n.unable_to_load_the_next_page_of_follows,
        emptyMessage: following
            ? l10n.this_user_does_not_follow_anyone
            : l10n.this_user_does_not_have_anyone_following_them,
      ),
    );
  }
}
