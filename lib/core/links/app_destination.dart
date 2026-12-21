import 'package:freezed_annotation/freezed_annotation.dart';

part 'app_destination.freezed.dart';

/// A page of the shop that a link can lead to; the UI turns it into a screen.
///
/// A destination can hold a one-time token, so its `toString` shows none of its values.
@Freezed(toStringOverride: false)
sealed class AppDestination with _$AppDestination {
  const factory AppDestination.home() = HomeDestination;

  /// The service list with the filters of its address. The words of [types] and [sort] are the address's own.
  const factory AppDestination.services({
    String? search,
    @Default(<String>[]) List<String> categories,
    @Default(<String>[]) List<String> types,
    @Default(<String>[]) List<String> brands,
    @Default(<String>[]) List<String> networks,
    @Default(<String>[]) List<String> countries,
    int? minPrice,
    int? maxPrice,
    @Default(false) bool inStockOnly,
    String? sort,
  }) = ServicesDestination;

  /// One service and its order form; [quantity] is what the address asked for, not yet checked against the service's rule.
  const factory AppDestination.service(String slug, {int? quantity}) = ServiceDestination;

  const factory AppDestination.helpCentre({String? search, String? category}) = HelpCentreDestination;
  const factory AppDestination.helpArticle(String slug) = HelpArticleDestination;
  const factory AppDestination.sitePage(String slug) = SitePageDestination;

  /// The public contact form; [order] is the tracking token or address of the order it is about.
  const factory AppDestination.support({String? order}) = SupportDestination;

  /// A ticket read by its link token: a guest's, and every ticket of a retail account.
  const factory AppDestination.guestTicket(String token) = GuestTicketDestination;

  const factory AppDestination.signIn() = SignInDestination;
  const factory AppDestination.signUp() = SignUpDestination;
  const factory AppDestination.forgotPassword() = ForgotPasswordDestination;
  const factory AppDestination.becomeMerchant() = BecomeMerchantDestination;

  const factory AppDestination.signInLink(String token) = SignInLinkDestination;
  const factory AppDestination.setPasswordLink(String token) = SetPasswordLinkDestination;
  const factory AppDestination.verifyEmailLink(String token) = VerifyEmailLinkDestination;

  const factory AppDestination.checkoutSession(String token) = CheckoutSessionDestination;
  const factory AppDestination.checkoutReturn(String token) = CheckoutReturnDestination;
  const factory AppDestination.checkoutResume(String token) = CheckoutResumeDestination;

  const factory AppDestination.account() = AccountDestination;
  const factory AppDestination.orders() = OrdersDestination;

  /// One order of the account: [id] is a number for a merchant and a tracking token for a retail account.
  const factory AppDestination.order(String id) = OrderDestination;

  /// The wallet; [returnedTopUp] is the top-up an online payment has just come back from, to follow until it is credited.
  const factory AppDestination.wallet({int? returnedTopUp}) = WalletDestination;
  const factory AppDestination.addFunds() = AddFundsDestination;
  const factory AppDestination.topUp(int id) = TopUpDestination;
  const factory AppDestination.invoices() = InvoicesDestination;
  const factory AppDestination.invoice(int id) = InvoiceDestination;
  const factory AppDestination.notifications() = NotificationsDestination;
  const factory AppDestination.tickets() = TicketsDestination;
  const factory AppDestination.ticket(int id) = TicketDestination;
  const factory AppDestination.newTicket({int? order}) = NewTicketDestination;
  const factory AppDestination.settings() = SettingsDestination;
  const factory AppDestination.security() = SecurityDestination;
  const factory AppDestination.notificationPreferences() = NotificationPreferencesDestination;
  const factory AppDestination.apiKeys() = ApiKeysDestination;
  const factory AppDestination.privacy() = PrivacyDestination;
  const factory AppDestination.telegram() = TelegramDestination;

  /// A safe address the app has no page for: a page of the shop it does not know, or an `https` address of another site.
  const factory AppDestination.webPage(Uri address) = WebPage;
}
