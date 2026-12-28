import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/ui/locale_fallback.dart';
import 'package:quax/ui/skeleton.dart';
import 'package:skeletonizer/skeletonizer.dart';

const _nameStyle = TextStyle(fontSize: 15);

/// A trend of a network, with its place in the list.
class TrendTile extends StatelessWidget {
  final int rank;
  final String name;
  final int? postCount;
  final VoidCallback onTap;

  const TrendTile({super.key, required this.rank, required this.name, required this.postCount, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final count = postCount;
    return ListTile(
      dense: true,
      leading: Text('$rank'),
      title: Text(name, style: _nameStyle),
      subtitle: count == null
          ? null
          : Text(L10n.of(context).tweets_number(count, NumberFormat.compact(locale: formattingLocale()).format(count))),
      onTap: onTap,
    );
  }
}

class TrendsSkeleton extends StatelessWidget {
  const TrendsSkeleton({super.key});

  @override
  Widget build(BuildContext context) => SkeletonPage(
    ListTile(
      dense: true,
      leading: const Text('00'),
      title: Text(BoneMock.title, style: _nameStyle),
      subtitle: Text(BoneMock.time),
    ),
  );
}
