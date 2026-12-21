/// The group of routes an account uses: the shop routes (`/store/v1`) or the portal routes (`/client`).
///
/// There is one kind of account; its rank decides. Only the exact word `merchant` gives the portal routes, so a rank kind this
/// app does not know never opens a merchant-only door.
enum AccountFamily {
  store,
  client;

  static AccountFamily fromRankKind(String? kind) => kind == 'merchant' ? AccountFamily.client : AccountFamily.store;

  bool get isMerchant => this == AccountFamily.client;
}
