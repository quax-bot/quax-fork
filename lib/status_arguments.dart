import 'package:flutter/widgets.dart';
import 'package:quax/constants.dart';
import 'package:quax/post/post.dart';

/// The post to open.
class StatusScreenArguments {
  final String id;

  /// The handle of its author, when what opens the post knows it.
  final String? handle;
  final int initialMediaIndex;
  final bool openMediaFullScreen;

  /// The post itself, shown while its conversation loads.
  final Post? initialPost;

  const StatusScreenArguments({
    required this.id,
    this.handle,
    this.initialMediaIndex = 0,
    this.openMediaFullScreen = false,
    this.initialPost,
  });

  StatusScreenArguments.of(Post post) : this(id: post.id, handle: post.author.handle, initialPost: post);
}

Future<void> openStatus(BuildContext context, StatusScreenArguments arguments) =>
    Navigator.pushNamed(context, routeStatus, arguments: arguments);
