import 'package:flutter_triple/flutter_triple.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/generated/l10n.dart';
import 'package:quax/subscriptions/add_to_groups_sheet.dart';
import 'package:quax/subscriptions/subscription_kind.dart';
import 'package:quax/subscriptions/users_model.dart';
import 'package:quax/ui/app_theme.dart';
import 'package:quax/ui/pills.dart';

class FollowButton extends StatelessWidget {
  final Subscription subscription;

  const FollowButton({super.key, required this.subscription});

  @override
  Widget build(BuildContext context) {
    var model = context.read<SubscriptionsModel>();

    return ScopedBuilder<SubscriptionsModel, List<Subscription>>(
      store: model,
      onState: (_, state) {
        var ref = SubscriptionRef.of(subscription);
        var kind = ref.kind;
        var followed = state.where((element) => SubscriptionRef.of(element) == ref).firstOrNull;
        var inFeed = followed?.inFeed ?? false;
        var hidden = followed != null && kind.canHideFromMainFeed && !inFeed;

        var text = followed != null ? L10n.of(context).unsubscribe : L10n.of(context).subscribe;

        return PopupMenuButton<String>(
          borderRadius: BorderRadius.circular(18),
          style: discStyle(context),
          // A search is followed next to its bar, where a text would not fit
          icon: kind == SubscriptionKind.search ? Icon(followed == null ? Icons.add : Icons.check) : null,
          child: kind == SubscriptionKind.search ? null : _FollowPill(text, followed: followed != null, hidden: hidden),
          itemBuilder: (context) => [
            PopupMenuItem(height: menuItemHeight, value: 'toggle_subscribe', child: Text(text)),
            PopupMenuItem(
              height: menuItemHeight,
              value: 'add_to_group',
              child: Text(L10n.of(context).add_to_groups),
            ),
            if (followed != null && kind.canHideFromMainFeed)
              PopupMenuItem(
                height: menuItemHeight,
                value: 'toggle_in_main_feed',
                child: Text(inFeed ? L10n.of(context).hide_from_main_feed : L10n.of(context).show_in_main_feed),
              ),
          ],
          onSelected: (value) async {
            switch (value) {
              case 'add_to_group':
                if (followed == null) {
                  await model.subscribe(subscription);
                }
                if (context.mounted) {
                  await showGroupsSheet(context, [subscription], onDone: () {});
                }
              case 'toggle_subscribe':
                await (followed != null ? model.unsubscribe([followed]) : model.subscribe(subscription));
              case 'toggle_in_main_feed':
                await model.setShownInMainFeed([subscription], shown: !inFeed);
            }
          },
        );
      },
    );
  }
}

class _FollowPill extends StatelessWidget {
  final String label;
  final bool followed;

  /// Whether the main feed leaves it out.
  final bool hidden;

  const _FollowPill(this.label, {required this.followed, required this.hidden});

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    // Long in some languages, it would leave no room for the name beside it
    constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.4),
    child: Pill(
      action: !followed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          if (hidden) const Icon(Icons.visibility_off, size: 16),
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ],
      ),
    ),
  );
}
