import 'package:flutter/widgets.dart';

/// An account the user can add to unlock more of a network. What QuaX shows never depends on what it follows.
abstract class NetworkAccount {
  const NetworkAccount();

  /// Reads the account saved on the device.
  Future<void> load();

  /// Calls [onChanged] each time the user logs in or out, or when the session ends.
  void observe(VoidCallback onChanged);

  /// The account in the settings, or the way to log in.
  Widget get row;
}
