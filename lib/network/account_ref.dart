import 'package:quax/post/author.dart';

/// How to find an account on its network. A link or a mention may only tell its [handle].
class AccountRef {
  final String? id;
  final String? handle;

  const AccountRef({this.id, this.handle});

  AccountRef.of(Author author)
    : id = author.id.isEmpty ? null : author.id,
      handle = author.handle.isEmpty ? null : author.handle;
}
