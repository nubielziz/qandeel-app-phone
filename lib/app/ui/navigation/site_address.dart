import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/orders/domain/merchant_order.dart';

/// The address on the website of a page the app has no screen for: the help centre and the pages of the shop.
Uri siteAddress(String shopOrigin, AppDestination destination) {
  final site = Uri.parse(shopOrigin);
  Uri page(List<String> path, [Map<String, String?> query = const {}]) {
    final given = {for (final MapEntry(:key, :value) in query.entries) key: ?value};
    return site.replace(pathSegments: ['en', ...path], queryParameters: given.isEmpty ? null : given);
  }

  return switch (destination) {
    HelpCentreDestination(:final search, :final category) => page(['help'], {'q': search, 'category': category}),
    HelpArticleDestination(:final slug) => page(['help', slug]),
    SitePageDestination(:final slug) => page(['pages', slug]),
    _ => page(const []),
  };
}

/// Whether [destination] shows something of an account, so that a visitor has to sign in first.
bool needsAccount(AppDestination destination) => switch (destination) {
  AddFundsDestination() ||
  TopUpDestination() ||
  WalletDestination(returnedTopUp: int()) ||
  InvoicesDestination() ||
  InvoiceDestination() ||
  NotificationsDestination() ||
  TicketDestination() ||
  NewTicketDestination() ||
  SettingsDestination() ||
  SecurityDestination() ||
  NotificationPreferencesDestination() ||
  ApiKeysDestination() ||
  PrivacyDestination() ||
  TelegramDestination() => true,
  // The number of a merchant's order; a tracking token opens its order for anybody.
  OrderDestination(:final id) => merchantOrderId(id) != null,
  _ => false,
};

/// Where a link leads an account of [family]: a page only the other family has becomes the nearest one of its own.
AppDestination destinationFor(AccountFamily family, AppDestination destination) => switch (destination) {
  SignInDestination() || SignUpDestination() => const AppDestination.home(),
  BecomeMerchantDestination() when family.isMerchant => const AppDestination.account(),
  TopUpDestination() || WalletDestination() when family.isMerchant => const AppDestination.wallet(),
  InvoicesDestination() || InvoiceDestination() when !family.isMerchant => const AppDestination.wallet(),
  ApiKeysDestination() when !family.isMerchant => const AppDestination.account(),
  NotificationPreferencesDestination() when !family.isMerchant => const AppDestination.notifications(),
  OrderDestination(:final id) when !family.isMerchant && merchantOrderId(id) != null => const AppDestination.orders(),
  _ => destination,
};
