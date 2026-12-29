import 'package:material_ui/material_ui.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/post/author.dart';
import 'package:quax/ui/errors.dart';
import 'package:quax/ui/paged_results.dart';
import 'package:quax/ui/user_tile.dart';
import 'package:quax/utils/paging.dart';

/// Accounts loaded page by page, such as the members of a community or the followers of a list.
class UsersScreen extends StatefulWidget {
  final String title;
  final CursorPageFetcher<String, Author> fetch;
  final ErrorPrefix errorPrefix;
  final ErrorPrefix? newPageErrorPrefix;
  final String? emptyMessage;

  /// A first page already loaded, so that it is not asked again.
  final CursorPage<String, Author>? firstPage;

  const UsersScreen({
    super.key,
    required this.title,
    required this.fetch,
    required this.errorPrefix,
    this.newPageErrorPrefix,
    this.emptyMessage,
    this.firstPage,
  });

  static Future<void> open(BuildContext context, UsersScreen screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  late final _users = CursorPagingController<String, Author>(widget.fetch);

  @override
  void initState() {
    super.initState();
    final firstPage = widget.firstPage;
    if (firstPage != null) {
      _users.replaceFirstPage(firstPage.items, firstPage.nextCursor);
    }
  }

  @override
  void dispose() {
    _users.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: PagedResults<Author>(
        controller: _users.pagingController,
        itemBuilder: (context, user) => UserTile(user: UserSubscription.of(user)),
        skeleton: const UserTileSkeleton(),
        errorPrefix: widget.errorPrefix,
        newPageErrorPrefix: widget.newPageErrorPrefix,
        emptyMessage: widget.emptyMessage,
      ),
    );
  }
}
