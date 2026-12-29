import 'dart:math';

import 'package:flutter/widgets.dart' show BuildContext;
import 'package:provider/provider.dart';
import 'package:quax/client/accounts.dart';
import 'package:quax/client/client.dart';
import 'package:quax/constants.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/database/repository.dart';
import 'package:quax/group/group_model.dart';
import 'package:quax/import_data_model.dart';
import 'package:quax/subscriptions/users_model.dart';

/// How many accounts the user [userId] follows, and how many QuaX can follow before X rate limits the feeds.
class SubscriptionImportSize {
  final String userId;
  final int? count;
  final int limit;

  const SubscriptionImportSize({required this.userId, required this.count, required this.limit});

  bool get exceedsLimit => count != null && count! > limit;
}

/// The most subscriptions [accounts] can follow before X rate limits the feeds, rounded down to the ten, as a precise
/// number such as 256 would wrongly suggest that one more breaks the feeds.
int subscriptionLimit(int accounts) => maxSubscriptionsPerAccount * max<int>(1, accounts) ~/ 10 * 10;

/// Imports the accounts a user follows on X as QuaX subscriptions.
class SubscriptionImporter {
  final ImportDataModel importModel;
  final GroupsModel groupsModel;
  final SubscriptionsModel subscriptionsModel;

  const SubscriptionImporter(this.importModel, this.groupsModel, this.subscriptionsModel);

  SubscriptionImporter.of(BuildContext context)
    : this(context.read<ImportDataModel>(), context.read<GroupsModel>(), context.read<SubscriptionsModel>());

  Future<SubscriptionImportSize> size(String screenName) async {
    final profile = await Twitter.getProfileByScreenName(screenName);
    return SubscriptionImportSize(
        userId: profile.author.id, count: profile.following, limit: subscriptionLimit((await getAccounts()).length));
  }

  /// Imports at most [maxCount] of the accounts the user [userId] follows, emitting how many were imported so far.
  Stream<int> import(String userId, int maxCount) async* {
    String? cursor;
    int total = 0;
    final seenIds = <String>{};
    final createdAt = DateTime.now();
    final alreadyFollowed = subscriptionsModel.state.whereType<UserSubscription>().map((e) => e.id).toSet();

    try {
      while (true) {
        final response = await Twitter.getFollowing(userId, cursor: cursor);

        final next = response.nextCursor;
        final fresh = response.items.where((author) => seenIds.add(author.id)).take(maxCount - total).toList();

        if (fresh.isNotEmpty) {
          total = total + fresh.length;
          await importModel.importData({
            tableSubscription: [
              ...fresh.where((author) => !alreadyFollowed.contains(author.id)).map((author) => UserSubscription(
                  id: author.id,
                  name: author.name,
                  profileImageUrlHttps: author.avatarUrl,
                  screenName: author.handle,
                  verified: author.verified,
                  createdAt: createdAt,
                  inFeed: true))
            ]
          });

          yield total;
        }

        if (next == null || next.isEmpty || next == '0' || next == cursor || fresh.isEmpty || total >= maxCount) {
          break;
        }
        cursor = next;
      }
    } finally {
      // When X stops the import midway, the accounts imported so far still show
      await groupsModel.reloadGroups();
      await subscriptionsModel.reloadSubscriptions();
    }
  }
}
