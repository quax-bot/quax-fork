import 'package:quax/post/attachment.dart';
import 'package:quax/post/post.dart';
import 'package:quax/post/post_text.dart';

/// The text to show for [post], or its translation, under the warning of its author. It leaves out the links that lead to
/// what is attached to the post.
PostText shownTextOf(Post post, [PostText? translation]) {
  final parts = (translation ?? post.text).parts;
  final native = post.attachments.whereType<NativeAttachment>().map((attachment) => attachment.url).nonNulls.toSet();
  final previewed = post.attachments.whereType<LinkPreview>().map((preview) => preview.url).toSet();
  final last = parts.lastIndexWhere((part) => part.text.trim().isNotEmpty);
  bool isShownBelow(int index, TextPart part) =>
      part is LinkPart && (native.contains(part.url) || index == last && previewed.contains(part.url));

  return PostText([
    if (post.warning case final warning?) PlainPart('⚠️ $warning\n\n'),
    ..._trimEnd(_trimStart(_closeGaps([
      for (final (index, part) in parts.indexed)
        if (!isShownBelow(index, part)) part,
    ]))),
  ]);
}

/// Once a link is dropped, the texts around it meet: they keep the wider of their two gaps, not both.
List<TextPart> _closeGaps(List<TextPart> parts) => parts.fold([], (kept, part) {
  final before = kept.lastOrNull;
  if (before is! PlainPart || part is! PlainPart) return [...kept, part];
  return [...kept.take(kept.length - 1), PlainPart(_joinOverGap(before.text, part.text), emphasis: part.emphasis)];
});

String _joinOverGap(String before, String after) {
  final gapBefore = before.substring(before.trimRight().length);
  final gapAfter = after.substring(0, after.length - after.trimLeft().length);
  return before.trimRight() + (gapBefore.length >= gapAfter.length ? gapBefore : gapAfter) + after.trimLeft();
}

List<TextPart> _trimStart(List<TextPart> parts) {
  final shown = parts.skipWhile((part) => part.text.trim().isEmpty).toList();
  return switch (shown.firstOrNull) {
    PlainPart(:final text, :final emphasis) => [PlainPart(text.trimLeft(), emphasis: emphasis), ...shown.skip(1)],
    _ => shown,
  };
}

List<TextPart> _trimEnd(List<TextPart> parts) {
  final shown = parts.take(parts.lastIndexWhere((part) => part.text.trim().isNotEmpty) + 1).toList();
  return switch (shown.lastOrNull) {
    PlainPart(:final text, :final emphasis) => [
      ...shown.take(shown.length - 1),
      PlainPart(text.trimRight(), emphasis: emphasis),
    ],
    _ => shown,
  };
}
