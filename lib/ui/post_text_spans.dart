import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/network/account_ref.dart';
import 'package:quax/network/network_search.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/post/post_text.dart';
import 'package:quax/profile/profile_arguments.dart';
import 'package:quax/search/search_arguments.dart';
import 'package:quax/ui/link_style.dart';
import 'package:quax/utils/clipboard.dart';
import 'package:quax/utils/link_gesture_recognizer.dart';
import 'package:quax/utils/urls.dart';

/// Gives [builder] the spans of [text], whose links, mentions and hashtags open. They stay the same until the text or the
/// theme changes, as other spans would drop what the user selected.
class PostTextSpans extends StatefulWidget {
  final PostText text;

  /// Where the accounts and the hashtags of the text are. Nothing opens them when it is unknown.
  final SocialNetwork? network;
  final Widget Function(BuildContext context, List<InlineSpan> spans) builder;

  const PostTextSpans({super.key, required this.text, required this.network, required this.builder});

  @override
  State<PostTextSpans> createState() => _PostTextSpansState();
}

class _PostTextSpansState extends State<PostTextSpans> {
  List<InlineSpan> _spans = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _replaceSpans();
  }

  @override
  void didUpdateWidget(PostTextSpans oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text || oldWidget.network != widget.network) _replaceSpans();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _replaceSpans() {
    _disposeRecognizers();
    final style = linkStyle(context);
    _spans = widget.text.parts.map((part) => _spanOf(part, style)).toList();
  }

  void _disposeRecognizers() {
    for (final span in _spans.whereType<TextSpan>()) {
      span.recognizer?.dispose();
    }
  }

  InlineSpan _spanOf(TextPart part, TextStyle linkStyle) {
    final recognizer = _recognizerOf(part);
    final emphasis = _styleOf(part.emphasis);
    return TextSpan(
      text: part.text,
      style: recognizer == null ? emphasis : linkStyle.merge(emphasis),
      recognizer: recognizer,
    );
  }

  GestureRecognizer? _recognizerOf(TextPart part) {
    final network = widget.network;
    return switch (part) {
      LinkPart(:final url) =>
        LinkGestureRecognizer()
          ..onTap = (() => openUri(context, url))
          ..onLongPress = (() => _copyLink(url)),
      MentionPart(:final id, :final handle) when network != null => _onTap(
        () => openProfile(context, ProfileScreenArguments(network, AccountRef(id: id, handle: handle))),
      ),
      TagPart(:final text) when network?.search != null => _onTap(
        () => openSearch(context, SearchArguments(network!, SearchTab.latest, query: text)),
      ),
      _ => null,
    };
  }

  TapGestureRecognizer _onTap(VoidCallback onTap) => TapGestureRecognizer()..onTap = onTap;

  void _copyLink(String url) {
    Feedback.forLongPress(context);
    copyToClipboard(context, url, L10n.of(context).link_copied);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _spans);
}

TextStyle? _styleOf(Set<TextEmphasis> emphasis) => emphasis.isEmpty
    ? null
    : TextStyle(
        fontWeight: emphasis.contains(TextEmphasis.bold) ? FontWeight.bold : null,
        fontStyle: emphasis.contains(TextEmphasis.italic) ? FontStyle.italic : null,
        decoration: TextDecoration.combine([
          if (emphasis.contains(TextEmphasis.underline)) TextDecoration.underline,
          if (emphasis.contains(TextEmphasis.strikethrough)) TextDecoration.lineThrough,
        ]),
      );
