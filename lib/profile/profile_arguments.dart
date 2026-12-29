import 'package:flutter/widgets.dart';
import 'package:quax/client/x_network.dart';
import 'package:quax/constants.dart';
import 'package:quax/network/account_ref.dart';
import 'package:quax/network/networks.dart';
import 'package:quax/network/profile_tab.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/post/author.dart';

/// The profile to open. A handle alone could be one of several networks.
class ProfileScreenArguments {
  final SocialNetwork network;
  final AccountRef account;
  final ProfileTab? tab;

  const ProfileScreenArguments(this.network, this.account, {this.tab});

  ProfileScreenArguments.of(Author author) : this(networkOf(author.id) ?? const XNetwork(), AccountRef.of(author));
}

Future<void> openProfile(BuildContext context, ProfileScreenArguments arguments) =>
    Navigator.pushNamed(context, routeProfile, arguments: arguments);
