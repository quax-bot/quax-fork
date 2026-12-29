import 'package:flutter/foundation.dart';
import 'package:quax/utils/json.dart';

enum TextEmphasis { bold, italic, underline, strikethrough }

/// A text as it reads on the screen, cut wherever something in it opens or changes its look.
class PostText {
  final List<TextPart> parts;

  const PostText(this.parts);

  static const empty = PostText([]);

  factory PostText.plain(String text) => text.isEmpty ? empty : PostText([PlainPart(text)]);

  factory PostText.fromJson(List<dynamic> json) => PostText(json.map(TextPart.fromJson).nonNulls.toList());

  List<dynamic> toJson() => parts.map((part) => part.toJson()).toList();

  String get plain => parts.map((part) => part.text).join();

  /// The text to copy or to share, where the links are whole.
  String get withWholeLinks => parts.map((part) => part is LinkPart ? part.url : part.text).join();

  bool get isBlank => plain.trim().isEmpty;

  @override
  bool operator ==(Object other) => other is PostText && listEquals(parts, other.parts);

  @override
  int get hashCode => Object.hashAll(parts);
}

/// A part of a text. [text] is what it shows.
sealed class TextPart {
  final Set<TextEmphasis> emphasis;

  const TextPart({this.emphasis = const {}});

  String get text;

  /// What it holds besides its emphasis.
  Json get _content;

  /// A plain part without emphasis is stored as its text alone, as most are.
  Object toJson() => emphasis.isEmpty && this is PlainPart
      ? text
      : {..._content, if (emphasis.isNotEmpty) 'emphasis': emphasis.map((e) => e.name).toList()};

  @override
  bool operator ==(Object other) =>
      other is TextPart &&
      runtimeType == other.runtimeType &&
      setEquals(emphasis, other.emphasis) &&
      mapEquals(_content, other._content);

  @override
  int get hashCode => Object.hash(runtimeType, text);

  static TextPart? fromJson(dynamic json) {
    if (json is String) return PlainPart(json);
    if (json is! Json) return null;
    final emphasis = (json['emphasis'] as List<dynamic>? ?? const [])
        .map((name) => TextEmphasis.values.asNameMap()[name])
        .nonNulls
        .toSet();
    return switch (json) {
      {'url': final String url, 'text': final String text} => LinkPart(text, url, emphasis: emphasis),
      {'handle': final String handle} => MentionPart(handle, id: json['id'] as String?, emphasis: emphasis),
      {'tag': final String tag} => TagPart(tag, emphasis: emphasis),
      {'text': final String text} => PlainPart(text, emphasis: emphasis),
      _ => null,
    };
  }
}

class PlainPart extends TextPart {
  @override
  final String text;

  const PlainPart(this.text, {super.emphasis});

  @override
  Json get _content => {'text': text};
}

class LinkPart extends TextPart {
  @override
  final String text;
  final String url;

  const LinkPart(this.text, this.url, {super.emphasis});

  @override
  Json get _content => {'text': text, 'url': url};
}

/// The mention of an account. Some texts do not tell its [id].
class MentionPart extends TextPart {
  final String handle;
  final String? id;

  const MentionPart(this.handle, {this.id, super.emphasis});

  @override
  String get text => '@$handle';

  @override
  Json get _content => withoutNulls({'handle': handle, 'id': id});
}

/// A hashtag. [tag] has no #.
class TagPart extends TextPart {
  final String tag;

  const TagPart(this.tag, {super.emphasis});

  @override
  String get text => '#$tag';

  @override
  Json get _content => {'tag': tag};
}

/// A piece of a text that a network tells apart, from [start] to [end], both in code points. A [part] left null is cut
/// from the text.
typedef TextRange = ({int start, int end, TextPart? part});

/// Cuts [text] at each of [ranges], and reads what is between them with [plain].
PostText cutText(String text, Iterable<TextRange> ranges, {Iterable<TextPart> Function(String text) plain = _asPlain}) {
  final runes = text.runes.toList();
  final sorted = ranges.where((range) => 0 <= range.start && range.start <= range.end && range.end <= runes.length)
      .toList()..sort((a, b) => a.start.compareTo(b.start));
  final parts = <TextPart>[];
  void addPlain(int start, int end) {
    if (start < end) parts.addAll(plain(String.fromCharCodes(runes, start, end)));
  }

  var written = 0;
  for (final (:start, :end, :part) in sorted) {
    if (start < written) continue;
    addPlain(written, start);
    if (part != null) parts.add(part);
    written = end;
  }
  addPlain(written, runes.length);
  return PostText(parts);
}

Iterable<TextPart> _asPlain(String text) => [PlainPart(text)];

/// Cuts [text] around the matches of [pattern] that [read] tells apart.
List<TextPart> splitText(String text, RegExp pattern, TextPart? Function(Match match) read) {
  final parts = <TextPart>[];
  var written = 0;
  for (final match in pattern.allMatches(text)) {
    final part = read(match);
    if (part == null) continue;
    if (written < match.start) parts.add(PlainPart(text.substring(written, match.start)));
    parts.add(part);
    written = match.end;
  }
  if (written < text.length) parts.add(PlainPart(text.substring(written)));
  return parts;
}
