import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/post/author.dart';
import 'package:quax/profile/_follows.dart';
import 'package:quax/ui/link_style.dart';
import 'package:quax/ui/locale_fallback.dart';
import 'package:quax/ui/users_screen.dart';
import 'package:quax/utils/urls.dart';

const _textStyle = TextStyle(fontSize: 12.5);

/// The place, the link and the first month of [profile], then how many accounts they follow and are followed by.
class ProfileMetadata extends StatelessWidget {
  final SocialNetwork network;
  final Profile profile;

  const ProfileMetadata({super.key, required this.network, required this.profile});

  Widget? _link(BuildContext context) => switch (profile.website) {
    final website? => InkWell(
      child: Text(website.text, style: _textStyle.merge(linkStyle(context))),
      onTap: () => openUri(context, website.url),
    ),
    null => null,
  };

  Widget _follows(BuildContext context, int count, String label, {required bool following}) => InkWell(
    onTap: () => UsersScreen.open(context, profileFollowsScreen(context, network, profile.author, following: following)),
    child: _Item(
      icon: Icons.person,
      child: Text.rich(
        TextSpan(
          style: _textStyle,
          children: [
            TextSpan(
              text: NumberFormat.compact(locale: formattingLocale()).format(count),
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
            TextSpan(text: ' ${label.toLowerCase()}'),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final link = _link(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Line([
            if (profile.location case final location? when location.isNotEmpty)
              _Item(icon: Icons.location_on, child: Text(location, style: _textStyle)),
            if (link != null) _Item(icon: Icons.link, child: link),
            if (profile.author.joinedAt case final createdAt?)
              _Item(
                icon: Icons.calendar_today,
                child: Text(
                  l10n.joined(DateFormat('MMMM yyyy', formattingLocale()).format(createdAt)),
                  style: _textStyle,
                ),
              ),
          ]),
          _Line([
            if (profile.following case final count?) _follows(context, count, l10n.following, following: true),
            if (profile.followers case final count?) _follows(context, count, l10n.followers, following: false),
          ]),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  final List<Widget> children;

  const _Line(this.children);

  @override
  Widget build(BuildContext context) => Scrollbar(
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(spacing: 8, children: children),
    ),
  );
}

class _Item extends StatelessWidget {
  final IconData icon;
  final Widget child;

  const _Item({required this.icon, required this.child});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      spacing: 4,
      children: [
        Icon(icon, size: 12, color: Theme.of(context).colorScheme.onSurface),
        child,
      ],
    ),
  );
}
