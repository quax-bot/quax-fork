import 'package:flutter_triple/flutter_triple.dart';
import 'package:quax/network/account_ref.dart';
import 'package:quax/network/social_network.dart';
import 'package:quax/post/author.dart';

class ProfileModel extends Store<Profile> {
  final SocialNetwork network;
  final AccountRef account;

  ProfileModel(this.network, this.account) : super(const Profile(author: Author.unknown));

  /// The page of the account on the web, known before it is loaded when the link told its handle.
  String? get url => switch (account.handle) {
    final handle? => network.profileUrl(Profile(author: Author(id: account.id ?? '', name: '', handle: handle))),
    null => null,
  };

  Future<void> load() => execute(() => network.profile(account));
}
