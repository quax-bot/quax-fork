import 'package:material_ui/material_ui.dart';
import 'package:pref/pref.dart';
import 'package:quax/constants.dart';
import 'package:quax/network/network_badge.dart';
import 'package:quax/network/networks.dart';
import 'package:quax/post/author.dart';
import 'package:quax/post/post.dart';
import 'package:quax/ui/dates.dart';
import 'package:quax/ui/user_avatar.dart';

class AuthorAvatar extends StatelessWidget {
  final Author author;
  final bool hidden;
  final double size;

  const AuthorAvatar({super.key, required this.author, required this.hidden, required this.size});

  @override
  Widget build(BuildContext context) => hidden
      ? Icon(Icons.account_circle, size: size)
      : ClipRRect(
          borderRadius: BorderRadius.circular(64),
          child: UserAvatar(uri: author.avatarUrl, size: size),
        );
}

/// The name of the author, their handle and the date of the post. Only the date when the author is [hidden].
class AuthorLine extends StatelessWidget {
  final Post post;
  final bool hidden;
  final bool handleBelow;

  const AuthorLine({super.key, required this.post, required this.hidden, this.handleBelow = false});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final author = post.author;
    final muted = TextStyle(fontSize: 13, color: colors.onSurfaceVariant);
    final name = [
      if (!hidden) ...[
        TextSpan(text: author.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        if (author.verified)
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 4),
              child: Icon(Icons.verified, size: 16, color: colors.primary),
            ),
          ),
      ],
    ];
    final handle = TextSpan(
      style: muted,
      children: [
        // Before the handle, which is cut when the line is too short
        if (networkOf(post.id) case final network? when !hidden && network.look != null)
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: NetworkBadge(network, padding: const EdgeInsetsDirectional.only(end: 4)),
          ),
        TextSpan(text: hidden || author.handle.isEmpty ? '' : '@${author.handle}'),
      ],
    );
    if (!handleBelow) {
      return _withDate(context, [...name, const WidgetSpan(child: SizedBox(width: 6)), handle], muted);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!hidden) Text.rich(TextSpan(children: name), maxLines: 1, overflow: TextOverflow.ellipsis),
        _withDate(context, [handle], muted),
      ],
    );
  }

  Widget _withDate(BuildContext context, List<InlineSpan> spans, TextStyle style) {
    final createdAt = post.createdAt;
    final date = _baselineRow([
      if (!hidden && createdAt != null) Text(' · ', style: style),
      if (createdAt != null)
        Flexible(
          child: DefaultTextStyle.merge(
            style: style,
            child: Timestamp(
              timestamp: createdAt,
              absoluteTimestamp: PrefService.of(context, listen: false).get(optionUseAbsoluteTimestamp),
            ),
          ),
        ),
    ]);
    return LayoutBuilder(
      builder: (context, line) => _baselineRow([
        Flexible(child: Text.rich(TextSpan(children: spans), maxLines: 1, overflow: TextOverflow.ellipsis)),
        // The date is cut only once it takes most of the line, then the name goes before the handle
        ConstrainedBox(constraints: BoxConstraints(maxWidth: line.maxWidth * 0.8), child: date),
      ]),
    );
  }

  Widget _baselineRow(List<Widget> children) => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: children,
  );
}
