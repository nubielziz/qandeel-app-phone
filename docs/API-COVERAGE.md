# API coverage

The 107 routes of the contract that the app uses: who calls each one, what a screen takes it from, and what tests it. `test/contract/coverage_test.dart` compares the routes in the code with the
contract, and this list with both.

- **Unit tests** are files of `test/unit/features` (`auth/sign_in` is `auth/sign_in_test.dart`), or of `test/unit` when the path starts with `core/`. They run the real network code against `FakeApi`.
- Every JSON answer the app reads also has a test in `test/contract/`, which turns the example of the contract into a domain object.
- **Local backend** is the file of `test/integration` in which the real backend answered the route; `docs/ARCHITECTURE.md` says how to run them. *By hand* means that it was checked once, on 2026-12-22,
  and that no test can repeat it: a payment needs a provider, and a read mark needs an answer of the support team (`docs/LIMITATIONS.md`).

## Sign-in and the session

| Route | Repository | Providers | Unit tests | Local backend |
|---|---|---|---|---|
| `POST /client/auth/sign-in` | `ApiAuthRepository.signIn` | `passwordSignInProvider` | `auth/sign_in` | `sign_in` |
| `POST /client/auth/2fa` | `ApiAuthRepository.submitCode` | `signInCodeProvider` | `auth/sign_in` | `sign_in` |
| `POST /client/auth/password/change` | `ApiAuthRepository.changeTemporaryPassword` | `newPasswordProvider` | `auth/sign_in` | `sign_in` |
| `POST /client/auth/password/forgot` | `ApiAuthRepository.requestPasswordLink` | `passwordLinkRequestProvider` | `auth/emailed_link` | `sign_in` |
| `POST /client/auth/password/reset` | `ApiAuthRepository.setPassword` | `setPasswordProvider` | `auth/emailed_link` | `sign_in` |
| `POST /client/auth/verify-email` | `ApiAuthRepository.verifyEmail` | `verifyEmailProvider` | `auth/emailed_link` | `sign_in` |
| `POST /client/auth/verify-email/resend` | `ApiAuthRepository.resendVerification` | `resendVerificationProvider` | `auth/emailed_link` | `sign_in` |
| `POST /client/auth/logout` | `ApiSessionRepository.signOut` | `sessionControllerProvider` | `session/session_controller` | `sign_in` |
| `GET /client/auth/me` | `ApiSessionRepository.currentAccount` | `sessionControllerProvider` | `session/session_controller` | `sign_in` |
| `POST /store/v1/auth/magic-link` | `ApiAuthRepository.requestSignInLink` | `signInLinkRequestProvider` | `auth/emailed_link` | `sign_in` |
| `POST /store/v1/auth/sign-up` | `ApiAuthRepository.signUp` | `signUpProvider` | `auth/sign_up` | `sign_in` |
| `POST /store/v1/auth/sign-up/finish` | `ApiAuthRepository.finishSignUp` | `finishSignUpProvider` | `auth/sign_up` | `sign_in` |
| `POST /store/v1/auth/verify` | `ApiAuthRepository.exchangeSignInLink` | `linkSignInProvider` | `auth/emailed_link` | `sign_in` |
| `GET /store/v1/me` | `ApiSessionRepository.currentAccount` | `sessionControllerProvider` | `session/session_controller` | `sign_in` |

## Account

| Route | Repository | Providers | Unit tests | Local backend |
|---|---|---|---|---|
| `PATCH /store/v1/me` | `ApiSessionRepository.updateProfile` | `profileSaveProvider`, `preferencesSaveProvider`, `currencyProvider` | `account/profile_controllers` | `account` |
| `PATCH /client/profile` | `ApiSessionRepository.updateProfile` | `profileSaveProvider` | `account/profile_controllers` | `session_end` |
| `POST /store/v1/me/password` | `ApiAccountRepository.changePassword` | `passwordChangeProvider` | `account/security_controllers` | `session_end` |
| `POST /client/security/password` | `ApiAccountRepository.changePassword` | `passwordChangeProvider` | `account/security_controllers` | `account` |
| `POST /store/v1/me/2fa/setup` | `ApiAccountRepository.setupTwoFactor` | `twoFactorProvider` | `account/security_controllers` | `sign_in` |
| `POST /store/v1/me/2fa/enable` | `ApiAccountRepository.enableTwoFactor` | `twoFactorProvider` | `account/security_controllers` | `sign_in` |
| `POST /store/v1/me/2fa/disable` | `ApiAccountRepository.disableTwoFactor` | `twoFactorProvider` | `account/security_controllers` | `sign_in` |
| `POST /client/security/2fa/setup` | `ApiAccountRepository.setupTwoFactor` | `twoFactorProvider` | `account/security_controllers` | `sign_in` |
| `POST /client/security/2fa/enable` | `ApiAccountRepository.enableTwoFactor` | `twoFactorProvider` | `account/security_controllers` | `sign_in` |
| `POST /client/security/2fa/disable` | `ApiAccountRepository.disableTwoFactor` | `twoFactorProvider` | `account/security_controllers` | `sign_in` |
| `GET /client/telegram/link` | `ApiAccountRepository.telegramStatus` | `telegramProvider` | `account/telegram_controllers` | `account` |
| `POST /client/telegram/link` | `ApiAccountRepository.createTelegramLink` | `telegramActionProvider` | `account/telegram_controllers` | `account` |
| `DELETE /client/telegram/link` | `ApiAccountRepository.removeTelegramLink` | `telegramActionProvider` | `account/telegram_controllers` | `account` |
| `GET /client/api-keys` | `ApiAccountRepository.apiKeys` | `apiKeysProvider` | `account/api_keys_controller` | `account` |
| `POST /store/v1/me/data-export` | `ApiAccountRepository.requestDataExport` | `dataRequestProvider` | `account/data_request_controller` | `account` |
| `POST /store/v1/me/data-delete` | `ApiAccountRepository.requestErasure` | `dataRequestProvider` | `account/data_request_controller` | `account` |

## Shop, catalog and content

| Route | Repository | Providers | Unit tests | Local backend |
|---|---|---|---|---|
| `GET /store/v1/config` | `ApiShopRepository.config` | `shopConfigProvider` | `shop/shop_controllers` | `shop` |
| `GET /store/v1/categories` | `ApiCatalogRepository.categories` | `catalogCategoriesProvider` | `catalog/catalog_controllers` | `catalog` |
| `GET /store/v1/services` | `ApiCatalogRepository.services` | `catalogListProvider`, `catalogOverviewProvider` | `catalog/catalog_controllers` | `catalog` |
| `GET /store/v1/services/{slug}` | `ApiCatalogRepository.service` | `servicePageProvider`, `checkoutFormProvider` | `catalog/catalog_controllers` | `catalog` |
| `GET /store/v1/search` | `ApiCatalogRepository.search` | `catalogListProvider`, `catalogSearchInfoProvider` | `catalog/catalog_controllers` | `catalog` |
| `GET /store/v1/search/suggest` | `ApiCatalogRepository.suggest` | `suggestionsProvider`, `popularSearchesProvider` | `catalog/search_controllers` | `catalog` |
| `GET /store/v1/home-banners` | `ApiCatalogRepository.banners` | `homeBannersProvider` | `catalog/home_controllers` | `catalog` |
| `GET /store/v1/home-sections` | `ApiCatalogRepository.homeSections` | `homeSectionsProvider` | `catalog/home_controllers` | `catalog` |
| `GET /store/v1/media/{name}` | `mediaPath` | (the address of a picture, `mediaAddress`) | `core/links/media_path` | `catalog` |
| `GET /client/services` | `ApiCatalogRepository.merchantServices` | `merchantPriceListProvider`, `ownPricesProvider` | `catalog/own_price` | `catalog` |
| `GET /client/services/{id}` | `ApiCatalogRepository.merchantService` | `orderFormProvider` | `orders/order_form` | `catalog` |
| `GET /client/prices/export` | `ApiCatalogRepository.exportPrices` | `priceExportProvider` | `catalog/merchant_controllers` | `catalog` |
| `GET /store/v1/pages` | `ApiContentRepository.pages` | `sitePagesProvider` | `content/site_page_controllers` | `shop` |
| `GET /store/v1/pages/{slug}` | `ApiContentRepository.page` | `sitePageProvider` | `content/site_page_controllers` | `shop` |
| `GET /store/v1/help` | `ApiContentRepository.articles` | `helpCenterProvider` | `content/help_controllers` | `shop` |
| `GET /store/v1/help/{slug}` | `ApiContentRepository.article` | `helpArticleProvider` | `content/help_controllers` | `catalog` |
| `POST /store/v1/help/{slug}/vote` | `ApiContentRepository.vote` | `helpVoteProvider` | `content/help_controllers` | `catalog` |

## Checkout and orders

| Route | Repository | Providers | Unit tests | Local backend |
|---|---|---|---|---|
| `POST /store/v1/checkout-sessions` | `ApiCheckoutRepository.create` | `checkoutFormProvider` | `checkout/checkout_form` | `checkout` |
| `GET /store/v1/checkout-sessions/{token}` | `ApiCheckoutRepository.read` | `openCheckoutProvider`, `paymentWaitProvider` | `checkout/open_checkout` | `checkout` |
| `POST /store/v1/checkout-sessions/{token}/consents` | `ApiCheckoutRepository.grantConsents` | `openCheckoutProvider` | `checkout/open_checkout` | `checkout` |
| `POST /store/v1/checkout-sessions/{token}/pay` | `ApiCheckoutRepository.pay` | `openCheckoutProvider` | `checkout/open_checkout` | by hand |
| `POST /store/v1/checkout-sessions/{token}/balance-payment` | `ApiCheckoutRepository.payFromBalance` | `openCheckoutProvider` | `checkout/open_checkout` | `checkout` |
| `GET /store/v1/me/orders` | `ApiOrdersRepository.retailOrders` | `retailOrdersProvider` | `orders/order_lists` | `checkout` |
| `GET /store/v1/orders/{token}` | `ApiOrdersRepository.trackedOrder` | `trackedOrderProvider` | `orders/tracked_order` | `checkout` |
| `GET /store/v1/orders/{token}/receipt` | `ApiOrdersRepository.receipt` | `receiptProvider` | `orders/tracked_order` | `checkout` |
| `GET /client/dashboard` | `ApiOrdersRepository.dashboard` | `orderDashboardProvider` | `orders/order_lists` | `merchant_order` |
| `GET /client/orders` | `ApiOrdersRepository.merchantOrders` | `merchantOrdersProvider` | `orders/order_lists` | `merchant_order` |
| `POST /client/orders` | `ApiOrdersRepository.place` | `orderFormProvider` | `orders/order_form` | `merchant_order` |
| `GET /client/orders/export` | `ApiOrdersRepository.export` | `orderExportProvider` | `orders/order_lists` | `merchant_order` |
| `GET /client/orders/{id}` | `ApiOrdersRepository.merchantOrder` | `merchantOrderProvider` | `orders/merchant_order` | `merchant_order` |
| `POST /client/orders/{id}/cancel` | `ApiOrdersRepository.cancel` | `orderActionProvider` | `orders/merchant_order` | `merchant_order` |
| `POST /client/orders/{id}/verify` | `ApiOrdersRepository.verify` | `orderActionProvider` | `orders/merchant_order` | `merchant_order` |

## Wallet, invoices and files

| Route | Repository | Providers | Unit tests | Local backend |
|---|---|---|---|---|
| `GET /store/v1/me/wallet` | `ApiWalletRepository.wallet` | `walletProvider` | `wallet/wallet_controller` | `wallet` |
| `GET /client/wallet` | `ApiWalletRepository.wallet` | `walletProvider` | `wallet/wallet_controller` | `wallet` |
| `GET /store/v1/me/wallet/statement` | `ApiWalletRepository.statement` | `statementProvider` | `wallet/statement` | `wallet` |
| `GET /client/wallet/statement` | `ApiWalletRepository.statement` | `statementProvider`, `statementExportProvider` | `wallet/statement` | `wallet` |
| `GET /store/v1/me/wallet/top-up-methods` | `ApiWalletRepository.paymentMethods` | `paymentMethodsProvider` | `wallet/payment_method` | `wallet` |
| `GET /client/payment-methods` | `ApiWalletRepository.paymentMethods` | `paymentMethodsProvider` | `wallet/payment_method` | `wallet` |
| `GET /store/v1/me/wallet/top-ups` | `ApiTopUpRepository.topUps` | `topUpsProvider`, `latestTopUpsProvider` | `wallet/top_up_actions` | `wallet` |
| `POST /store/v1/me/wallet/top-ups` | `ApiTopUpRepository.create` | `topUpFormProvider` | `wallet/top_up_form` | `wallet` |
| `GET /store/v1/me/wallet/top-ups/{id}` | `ApiTopUpRepository.topUp` | `topUpProvider`, `returnCheckProvider` | `wallet/return_check` | `wallet` |
| `POST /store/v1/me/wallet/top-ups/{id}/receipt` | `ApiTopUpRepository.sendReceipt` | `topUpReceiptProvider` | `wallet/top_up_actions` | `wallet` |
| `POST /store/v1/me/wallet/top-ups/{id}/cancel` | `ApiTopUpRepository.cancel` | `topUpCancelProvider` | `wallet/top_up_actions` | `wallet` |
| `GET /client/invoices` | `ApiInvoicesRepository.invoices` | `invoicesProvider`, `invoiceCountsProvider` | `invoices/invoices_controllers` | `wallet` |
| `POST /client/invoices` | `ApiInvoicesRepository.create` | `invoiceFormProvider` | `invoices/invoice_actions` | `wallet` |
| `GET /client/invoices/{id}` | `ApiInvoicesRepository.invoice` | `invoiceProvider` | `invoices/invoice_actions` | `wallet` |
| `POST /client/invoices/{id}/receipt` | `ApiInvoicesRepository.sendReceipt` | `invoiceReceiptProvider` | `invoices/invoice_actions` | `wallet` |
| `POST /store/v1/files` | `ApiFilesRepository.upload` | `fileUploadProvider`, `newTicketFilesProvider` | `files/files_controllers` | `wallet` |
| `POST /client/files` | `ApiFilesRepository.upload` | `fileUploadProvider`, `newTicketFilesProvider`, `conversationProvider` | `files/files_controllers` | `wallet` |
| `GET /client/files/{id}` | `ApiFilesRepository.download` | `fileDownloadProvider` | `files/files_controllers` | `wallet` |

## Notifications and the live stream

| Route | Repository | Providers | Unit tests | Local backend |
|---|---|---|---|---|
| `GET /store/v1/me/notifications` | `ApiNotificationsRepository.items` | `notificationListProvider` | `notifications/notification_list` | `account` |
| `GET /client/notifications` | `ApiNotificationsRepository.items` | `notificationListProvider` | `notifications/notification_list` | `account` |
| `GET /store/v1/me/notifications/unread-count` | `ApiNotificationsRepository.unreadCount` | `unreadCountProvider` | `notifications/unread_count` | `account` |
| `GET /client/notifications/unread-count` | `ApiNotificationsRepository.unreadCount` | `unreadCountProvider` | `notifications/unread_count` | `account` |
| `POST /store/v1/me/notifications/{id}/read` | `ApiNotificationsRepository.markRead` | `notificationReaderProvider` | `notifications/notification_actions` | `account` |
| `POST /client/notifications/{id}/read` | `ApiNotificationsRepository.markRead` | `notificationReaderProvider` | `notifications/notification_actions` | `account` |
| `POST /store/v1/me/notifications/read-all` | `ApiNotificationsRepository.markAllRead` | `markAllReadProvider` | `notifications/notification_actions` | `account` |
| `POST /client/notifications/read-all` | `ApiNotificationsRepository.markAllRead` | `markAllReadProvider` | `notifications/notification_actions` | `account` |
| `GET /client/notification-preferences` | `ApiNotificationsRepository.preferences` | `notificationPreferencesProvider` | `notifications/preferences` | `account` |
| `PUT /client/notification-preferences` | `ApiNotificationsRepository.savePreferences` | `saveNotificationPreferencesProvider` | `notifications/preferences` | `account` |
| `GET /store/v1/me/stream` | `LiveConnection` | `accountStreamProvider` | `notifications/account_stream` | `account` |
| `GET /client/stream` | `LiveConnection` | `accountStreamProvider` | `notifications/account_stream` | `account` |

## Support

| Route | Repository | Providers | Unit tests | Local backend |
|---|---|---|---|---|
| `GET /store/v1/me/tickets` | `ApiSupportRepository.list` | `ticketListProvider`, `unreadTicketsProvider` | `support/ticket_list_controllers` | `tickets` |
| `GET /client/tickets` | `ApiSupportRepository.list` | `ticketListProvider`, `unreadTicketsProvider` | `support/ticket_list_controllers` | `tickets` |
| `POST /store/v1/me/tickets` | `ApiSupportRepository.open` | `newTicketProvider` | `support/new_ticket_controllers` | `tickets` |
| `POST /client/tickets` | `ApiSupportRepository.open` | `newTicketProvider` | `support/new_ticket_controllers` | `tickets` |
| `POST /store/v1/tickets` | `ApiSupportRepository.openAsGuest` | `guestTicketProvider` | `support/new_ticket_controllers` | `tickets` |
| `GET /store/v1/tickets/{token}` | `ApiSupportRepository.read` | `conversationProvider` | `support/conversation_controller` | `tickets` |
| `GET /client/tickets/{id}` | `ApiSupportRepository.read` | `conversationProvider` | `support/conversation_controller` | `tickets` |
| `POST /store/v1/tickets/{token}/messages` | `ApiSupportRepository.send` | `conversationProvider` | `support/conversation_controller` | `tickets` |
| `POST /client/tickets/{id}/messages` | `ApiSupportRepository.send` | `conversationProvider` | `support/conversation_controller` | `tickets` |
| `POST /store/v1/tickets/{token}/read` | `ApiSupportRepository.markRead` | `conversationProvider` | `support/conversation_controller` | by hand |
| `POST /client/tickets/{id}/read` | `ApiSupportRepository.markRead` | `conversationProvider` | `support/conversation_controller` | by hand |
| `POST /store/v1/tickets/{token}/files` | `ApiSupportRepository.upload` | `conversationProvider` | `support/conversation_uploads` | `tickets` |
| `GET /store/v1/tickets/{token}/files/{fileId}` | `ApiSupportRepository.download` | `ticketFileProvider` | `support/ticket_list_controllers` | `tickets` |
| `GET /client/tickets/{id}/files/{fileId}` | `ApiSupportRepository.download` | `ticketFileProvider` | `support/ticket_list_controllers` | `tickets` |
| `GET /store/v1/tickets/{token}/stream` | `ApiSupportRepository.stream` | `conversationProvider` | `support/conversation_controller` | `tickets` |
