import 'dart:math';

import 'package:quax/client/refresh/x_feed_refresher.dart';
import 'package:quax/client/x_network.dart';
import 'package:quax/database/entities.dart';
import 'package:quax/group/refresh/background_refresh_model.dart';

import 'regulated_fetch.dart';

/// Refreshes the feeds from [x] rather than X, with [accounts] or those of [x], and the other networks as they do.
RefresherMaker refreshersOn(
  ScriptedX x, {
  List<Account> Function()? accounts,
  Stream<void> accountsChanged = const Stream.empty(),
  Random? random,
}) =>
    (network, host) => network is XNetwork
    ? XFeedRefresher(
        host,
        fetch: x.fetch,
        accounts: accounts ?? () => x.accounts,
        accountsChanged: accountsChanged,
        random: random ?? Random(1),
      )
    : network.refresherFor(host);
