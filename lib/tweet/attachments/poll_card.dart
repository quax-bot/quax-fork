import 'dart:math';

import 'package:extended_image/extended_image.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/post/attachment.dart';
import 'package:quax/post/media.dart';
import 'package:quax/tweet/_media.dart';
import 'package:quax/tweet/attachment_block.dart';
import 'package:quax/tweet/attachments/link_preview_card.dart';
import 'package:quax/ui/locale_fallback.dart';
import 'package:quax/utils/image_urls.dart';
import 'package:timeago/timeago.dart' as timeago;

/// The choices of a poll, with the share of the votes each one got.
class PollCard extends StatelessWidget {
  final Poll poll;

  /// The handle of the author of the post, which names the files the user downloads.
  final String username;

  const PollCard({super.key, required this.poll, required this.username});

  Widget? _picture(BuildContext context, Photo? picture) {
    if (picture == null || !showsCardPictures(context)) return null;
    return Semantics(
      button: true,
      label: L10n.of(context).image,
      child: GestureDetector(
        onTap: () => _openPictures(context, picture),
        child: ExtendedImage.network(cardPictureUrl(context, picture), cache: true, fit: BoxFit.cover),
      ),
    );
  }

  /// Opens the pictures of every choice, from [opened].
  void _openPictures(BuildContext context, Photo opened) {
    final pictures = poll.choices.map((choice) => choice.picture).nonNulls.toList();
    Navigator.push(
      context,
      MediaViewRoute(
        builder: (_) => TweetMediaView(
          initialIndex: pictures.indexOf(opened),
          media: [for (final picture in pictures) Photo(photoUrl(picture, 'orig'))],
          username: username,
          tweetMedia: false,
        ),
      ),
    );
  }

  String? _endOf(BuildContext context) {
    final endsAt = poll.endsAt;
    if (endsAt == null) return null;
    final l10n = L10n.of(context);
    final date = timeago.format(endsAt, allowFromNow: true, locale: Intl.shortLocale(formattingLocale()));
    return endsAt.isBefore(DateTime.now())
        ? l10n.ended_timeago_format_endsAt_allowFromNow_true(date)
        : l10n.ends_timeago_format_endsAt_allowFromNow_true(date);
  }

  String? _votersOf(BuildContext context) => switch (poll.total) {
    null => null,
    final total => L10n.of(context).numberFormat_format_total_votes(
      total,
      NumberFormat.decimalPattern(formattingLocale()).format(total),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final mostVotes = poll.choices.map((choice) => choice.votes ?? 0).fold(0, max);
    return Padding(
      padding: attachmentMargin,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (:label, :votes, :picture) in poll.choices)
            _VoteBar(
              label: label,
              share: _shareOf(votes),
              isLeading: mostVotes > 0 && votes == mostVotes,
              picture: _picture(context, picture),
            ),
          Text(
            [?_votersOf(context), ?_endOf(context)].join(' • '),
            style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  /// Null while the votes are hidden.
  double? _shareOf(int? votes) => switch (poll.total) {
    final total? when votes != null => total == 0 ? 0 : votes / total,
    _ => null,
  };
}

class _VoteBar extends StatelessWidget {
  final String label;
  final double? share;
  final bool isLeading;
  final Widget? picture;

  const _VoteBar({required this.label, required this.share, required this.isLeading, this.picture});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Stack(
          children: [
            Positioned.fill(
              child: LinearProgressIndicator(
                value: share ?? 0,
                color: isLeading ? colors.surfaceContainerHighest : colors.surfaceContainerHigh,
                backgroundColor: colors.surfaceContainerLow,
              ),
            ),
            Container(
              constraints: const BoxConstraints(minHeight: 40),
              padding: picture == null
                  ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
                  : const EdgeInsets.fromLTRB(6, 6, 12, 6),
              child: _details(colors),
            ),
          ],
        ),
      ),
    );
  }

  Widget _details(ColorScheme colors) {
    final style = TextStyle(fontSize: 14, fontWeight: isLeading ? FontWeight.w700 : FontWeight.w400);
    return Row(
      children: [
        if (picture != null) ...[
          SizedBox.square(
            dimension: 48,
            child: ClipRRect(borderRadius: BorderRadius.circular(8), child: picture),
          ),
          const SizedBox(width: 12),
        ],
        if (isLeading) ...[Icon(Icons.check_circle, size: 16, color: colors.primary), const SizedBox(width: 8)],
        Expanded(child: Text(label, style: style)),
        const SizedBox(width: 8),
        if (share case final share?) Text('${(100 * share).toStringAsFixed(1)}%', style: style),
      ],
    );
  }
}
