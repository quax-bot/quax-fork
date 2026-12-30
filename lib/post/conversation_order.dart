import 'package:quax/post/conversation.dart';
import 'package:quax/utils/iterables.dart';

/// Sorts the conversations by the date of their first post. Those without a date come last.
List<Conversation> sortNewestFirst(Iterable<Conversation> conversations) =>
    conversations.sorted((a, b) => compareDates(dateOf(b), dateOf(a))).toList();

DateTime? dateOf(Conversation conversation) => conversation.posts.firstOrNull?.createdAt;

/// A missing date counts as the oldest.
int compareDates(DateTime? a, DateTime? b) => switch ((a, b)) {
  (null, null) => 0,
  (null, _) => -1,
  (_, null) => 1,
  (final a?, final b?) => a.compareTo(b),
};
