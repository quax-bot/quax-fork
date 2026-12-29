/// An account of the user on an endpoint of its network, which may count its requests there apart.
class AccountEndpoint {
  final String account;
  final String endpoint;

  const AccountEndpoint({required this.account, required this.endpoint});

  @override
  bool operator ==(Object other) => other is AccountEndpoint && other.account == account && other.endpoint == endpoint;

  @override
  int get hashCode => Object.hash(account, endpoint);
}
