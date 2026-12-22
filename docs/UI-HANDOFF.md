# From the logic to the screens

For whoever builds the screens. What each screen takes from the code, and the traps that no signature shows. The logic of every feature is on `main`; a merge
that changes something for the screens also changes this file. The doc comments of the controllers are the reference; this file only says where to look.

## Where the screens live

| Folder | Holds | May import |
|---|---|---|
| `lib/ui/` | theme, shared widgets | `core` (no feature) |
| `lib/features/<name>/presentation/` | screens and widgets of one feature | `lib/ui`, `core`, the `domain` and `application` of any feature; never `data` |
| `lib/app/` | app widget, router, navigation shell | everything above |
| `test/ui/` | widget tests | `test/support` |

`test/unit/architecture_test.dart` checks this. `lib/main.dart` changes in one line: the empty box becomes the app widget.

## Rules for every screen

- **Values.** A provider hands out an `AsyncValue`. A pull to refresh calls `refresh()`. After a failed one the last value stays and `refresh()` returns the `Failure`: show it as a message, keep the content.
  What is made from the categories (`topCategoriesProvider`, `categoriesChosenFirstProvider`, `categoryMenuProvider`, `linkedQueryProvider`) or from the settings (`currencyProvider`, `preferencesFormProvider`) has no
  `refresh()`, and `ref.invalidate` does not help either: "try again" is the `refresh()` of `catalogCategoriesProvider` or of `shopConfigProvider`.
- **Lists.** `PagedState`: `items`, `total`, `hasMore`, `isLoadingMore`, `loadMoreFailure`. Call `loadMore()` near the end and as "try again" of a failed page; calling it twice does no harm. `refresh()` starts the list again at its first page.
  Live events read all loaded rows again by themselves, so the person keeps their place.
- **Coming back.** At every return to the app, the account's data, the settings, the home page and the content on screen read themselves again, also while the live stream is down. The list of services, a service page, the
  payment methods, the API keys, the Telegram card and a merchant's email settings do not: give them a pull to refresh.
- **Covered pages.** Riverpod pauses what a covered page or a hidden tab watches until it is seen again (a tab only when its `TickerMode` is off: a plain `IndexedStack` leaves it on). Its `ref.listen` goes on, so it must
  not navigate or show a message while the page is covered. Whatever must react to a sign-out or to another account listens at the root of the app, not on a page.
- **Actions.** `ActionState`: idle, running, done, failed. A second call while one runs does nothing, but the button must still look busy. Call `reset()` when the message was read.
- **A lost answer.** With `failure.isOutcomeUnknown` nobody knows whether the action was carried out. Whatever shows its result is read again by itself: say that it may have gone through, and keep the form as it is.
  Only a change of the profile, the preferences, the password, the two-step sign-in, Telegram or a merchant's emails reads nothing: there call `sessionControllerProvider.notifier.reloadAccount()`, or the `refresh()` of
  `telegramProvider` or `notificationPreferencesProvider`.
  The same order, top-up, invoice, receipt or payment from the balance sent once more from the form that is still open is never done twice. A form that was closed starts anew and orders again: before it is left after a
  lost answer, send the person to the list. A ticket and a message have no such guard: the person looks at the list or the conversation first.
- **Words of the API.** `failureText(failure)`, `fieldText(field)`, `issueText(code, line: …)`, and `failureReference(failure)` as the small print for support. Never show `detail` or an exception.
  A message stands under the API's name of the box, which is not always the parameter's: `currentPassword`, `newPassword` and `confirm` (password change), `gatewayId` (the method of a top-up, an invoice or a receipt),
  `orderToken` (the order of a visitor's ticket), `fileIds` (the files of a ticket).
- **Numbers and dates.** Only `formatMoney`, `formatNumber`, `formatPercent`, `formatDate`, `formatDateTime`, `formatShortTime`, `formatMonth`, `formatRelativeTime`, `formatMinutes`. An amount is never a `double`. Public prices and the amounts of a checkout are
  written with the decimals of the shop's currency, `formatMoney(amount, decimals: …)`: those of `currencyProvider`, or of `ShopConfig.currency(checkout.currency)`. Every other amount goes without.
- **Links.** `appLinksProvider` turns every address into an `AppDestination`; the router maps each destination to one screen. Only `WebPage` has none: open its `address` with `externalLauncherProvider.openInBrowserTab`. Notification links: `fromPath`. Banners, home sections and the navigation row: `fromStaffLink`. A pasted link of
  an email: `fromEmailedLink`. Never open an address that did not pass through it, `externalLauncherProvider` or a controller.
- **Pictures of the API.** Only a path that passed `mediaPath`, shown at `mediaAddress(apiBaseUrl, path)`. They never change, so they may be cached.
- **Tokens.** The token of a guest's order, a ticket or a checkout is its password: never in a text, a log, an analytics event or an error message. "Copy the link" is the only way it leaves the app.
- **Sign-out in the middle.** Private providers start again empty when the account changes. A screen keeps no copy of account data in its own state, except what the person is typing.

## Start and session

`sessionControllerProvider` decides the big areas of the app:

| State | Screen |
|---|---|
| `SessionRestoring` | the splash; the public shop may already show |
| `SignedOut(endedBy)` | the public shop; with `endedBy`, say once why the session ended |
| `SignInPending(newPassword)` / `(code)` | the forced new password / the two-step code; the API gives ten minutes |
| `SignedIn(account)` | everything; `account.family` picks retail or merchant screens |
| `SessionUnreachable(failure)` | `failureText(failure)` (the shop cannot be reached, or the device is locked and keeps its secure store closed) with `restore()` as "try again"; nothing is lost. A return to the app tries again by itself |

**A temporary password.** `account.mustChangePassword` can be true for a signed-in account too (the team gave it a password, and it signed in by link). Then every account screen gives way to the password form
(`passwordChangeProvider`) with a warning above it, as on the website; a successful change reads the account again and the flag is gone.

What an account may see comes from its getters: `canUseInvoices`, `canSeeApiKeys`, `canSetNotificationPreferences`, `canUseTwoFactor`, `canRequestErasure`, `isEmailVerified`.

**Signing out** is `signOut()`. It counts from the tap, also when the app is closed right after it or the server never answers, but it returns only when the server answered or the time ran out: the button looks busy until then.

**Anti-bot check.** Six forms need it: sign in, forgot password, sign-in link, sign up, open a checkout, ticket without an account. The controllers fetch the token themselves. The form has to
1. call `ref.read(turnstileCheckProvider).prepare()` when it opens, and again when `state` returns to `idle`;
2. hold `WebViewWidget(controller: check.controller)`, at least 300 wide and 65 high, laid out all the time and visible while `state` is `needsPerson`; read `controller` again whenever `state` changes.

There is no WebView in a widget test: put the box behind a provider or a builder of your own, so a test can leave it out.

## Sign-in and sign-up

What comes after a successful step is never in the controller: watch the session. All of these are actions; the typed values stay in the screen.

| Screen | Take | Notes |
|---|---|---|
| Sign in with a password | `passwordSignInProvider.notifier.submit(email, password)` | needs the anti-bot check. Then the session is signed in, or waits for one of the next two steps. Keep "Forgot password" and "Email me a sign-in link" beside the form: an account can be without a password |
| Two-step code | `signInCodeProvider.notifier.submit(typed)` | for `SignInPending(code)`; a wrong code is the field `code`. "Back to sign in" is the session's `signOut()` |
| New password in place of a temporary one | `newPasswordProvider.notifier.submit(password, confirmation)` | for `SignInPending(newPassword)`; fields `password` and `confirm` |
| "Email me a sign-in link", "Forgot password" | `signInLinkRequestProvider`, `passwordLinkRequestProvider`: `submit(email)` | need the anti-bot check. Done holds the address; the answer is the same for every address, so never say that an account exists. `reset()` = another address |
| Sign up | `signUpProvider.notifier.submit(details, email:, password:)` with `PersonDetails` | needs the anti-bot check. The failure lists the wrong boxes in the order they are drawn: focus the first. Choosing a country: `details.choosingCountry(code)` |
| Emailed links | `appLinksProvider.fromEmailedLink(pasted)` gives the destination with its token | An email opens the website, so every one of the next three screens needs a box to paste the link |
| Sign-in link | `linkSignInProvider.notifier.submit(token, claimGuestOrders: true)` | A link works once: ask "sign in?" with a button, never run it by itself. Done is a `LinkExchange`: claimed orders, `claimBusy`, `openedFor` ("You are signed in as …. Not you? Sign out"), `unfinished`. Call `reset()` when the result was shown, and before another link. Done can come while the session is `SessionUnreachable`: the link did its work and only the account could not be read, so show this result once "try again" helped. A `409` = somebody else is signed in here: sign out first, the link stays good |
| Finish a sign-up | `finishSignUpProvider.notifier.submit(details, password)` | when `unfinished` is not null: the form starts with these details. `alreadyFinished` = the account already has a password, so nothing is left to finish. Say only that: after a lost answer it can be the one just typed |
| Set a password by link | `setPasswordProvider.notifier.submit(token, password, confirmation)` | signs nobody in: lead to the sign-in |
| Verify an address | `verifyEmailProvider.notifier.submit(token)` | with a button too. **While signed out, offer the sign-in before this button** and say why: confirming without being signed in to this account removes its password and its two-step sign-in. The link stays good for an hour, and signing in with the password does not use it up. A sign-in link confirms the address by itself and ends this link: once `account.isEmailVerified` is true, say that instead of offering the button. If it is confirmed all the same, say that an account with a password gets an email to choose a new one |
| "Send the verification email again" | `verificationResendOfferedProvider`, `resendVerificationProvider.notifier.submit()` | `alreadyVerified` is a success too. Warn **before** sending: the link has to be copied and pasted here while signed in. Opened in a browser that is not signed in to this account it proves only the mailbox, so the password and the two-step sign-in are removed, every device is signed out and an email asks for a new password |
| Apply for a merchant account | `merchantWhatsAppProvider`, `merchantApplicationProvider.notifier.submit(details, email:)` | opens WhatsApp with the message typed in. Done(false) = it did not open: show the number. No number = lead to support |

## Shop settings

| Need | Take |
|---|---|
| Settings (service types on show, legal documents, payment methods) | `shopConfigProvider` |
| The menu | `shopMenuProvider`: each item has its `destination`, a `label` or null, and `text`; null = the app's own words for this kind (the shop's: `lib/i18n/messages/common.ts`) |
| Contact | `ShopConfig.contact`: links with `kind` and `text`, opened with `externalLauncherProvider.openOutside(link.address)`; an empty list = no contact block. The website also keeps a WhatsApp button floating over the shop: `merchantWhatsAppProvider`, nothing without a number |
| Currency of public prices; choose another | `currencyProvider`, `.notifier.choose(code)` |
| Countries of a form | `offeredCountriesProvider`; search with `searchCountries`, dial codes with `dialCountries` |

A `ShopLabel` is a small coloured word: `text` on `color`, written in black when `isTextBlack`, else in white. While the help centre is off
(`helpCenterOnProvider`), a "Need help?" link of your own leads to support.

## Catalog, search and home

**Prices.** Whatever shows the price of one service (card, section, suggestion, service page) watches `ownPriceProvider(service.id)` and shows the service's own price, `price.gross`, only for `PublicPrice`:
`PendingPrice` = a placeholder, never the public price; `OwnPrice(price)` = this merchant's price, without tax; `UnavailablePrice` = "not available for your account", and no buy button (`allowsBuying`);
`FailedPrice` = no price; a pull to refresh calls `ownPricesProvider.notifier.refresh()`. A price that sums up many services (`lowestPrice` of the overview) shows only while `publicPricesShownProvider` is true.

| Need | Take | Notes |
|---|---|---|
| The list and a search | `catalogListProvider(CatalogQuery(…))`, 24 a page | The query is the whole state of the filters: build a new one for every change. With a `search` it is the text search. Orders to offer: `ServiceSort.offered(search:)` |
| A link to the list | `linkedQueryProvider(destination)` | gives the query of a `ServicesDestination`; it waits for the categories when the link names one |
| What only a search has | `catalogSearchInfoProvider(query)` | `didYouMean`; `truncated` = "showing the best matches"; `imei` = an IMEI was typed: offer the IMEI services with it. Nothing found: `popularSearchesProvider` |
| Rows under category titles | `groupByCategory(items)` | only for `ServiceSort.group` |
| Categories filter | `categoryMenuProvider(query)` | with the number of matches of a search |
| Every category | `categoriesChosenFirstProvider` for a menu, `topCategoriesProvider` for the card of the home page | `name` and `label` can be staff's; an empty list = no card. The API has no picture of a category: the shop picks a logo by the name (`categoryMark` in `components/store/home-hero/categories-view.ts`) |
| A service | `servicePageProvider((slug:, buyerCountry:, region:))` | null = not on sale. Under the price: `priceNotes(unit, rule)`. The order starts in the checkout (customers) or in the order form (merchants) |
| Search box | `suggestionsProvider.notifier`: `open(text)` when it opens, `type(text)` on every change, `submit(text)` when a search or an option is chosen; what to draw: `searchOptionsProvider` | an option says what to do: a text searches, a service opens its page, a filter opens `queryForFilter(value, filter)`. `completionParts` and `titleParts` say which part is typed or marked |
| Recent searches | `recentSearchesProvider.notifier.add / clear` | kept on the device; an IMEI, an email or a number is never kept |
| Home page | `homeBannersProvider`, `homeSectionsProvider`, `catalogOverviewProvider` | a picture or a section leads to its `destination` / `viewAll`; null = it does not react to a tap. The three kinds of sections are the cases of `HomeSection`, already in order |

**Merchants** have their own price list: `merchantPriceListProvider(MerchantPriceQuery(…))` (50 a page) and `priceExportProvider.notifier.export(query)`, which gives the file and takes only the type and the
category of the query.

## Content and help

| Screen | Take | Notes |
|---|---|---|
| List of pages | `sitePagesProvider` | legal documents are not in it; they come from `ShopConfig.legalDocuments` |
| A page or legal document | `sitePageProvider(slug)` | null = does not exist; the text is Markdown |
| Help centre | `helpCenterProvider`, `helpFilterProvider.notifier.choose / search` | `HelpOff` = the shop keeps it off: hide its entries too (`helpCenterOnProvider`) |
| Article, vote | `helpArticleProvider(slug)`, `helpVoteProvider(article.id).notifier.vote(slug, helpful: …)` | an accepted vote stays for as long as the app runs |

## Account

| Screen | Take | Notes |
|---|---|---|
| Profile | `ProfileForm.of(account)`, `profileSaveProvider.notifier.save(form, from: started)`, `profileCountriesProvider` | Two forms: `RetailProfileForm`, `MerchantProfileForm`. Keep `started`, the form the boxes were filled with; fill both again after a save. `NothingChanged` = there was nothing to save; `ChangesSaved(pricesNowIn: 'USD')` = say that prices are now shown in this currency |
| Preferences of a customer | `preferencesFormProvider`, `preferencesSaveProvider.notifier.save(form, from: started)` | Fill the boxes again when the currency of the provider changes. Null for a merchant |
| Password | `passwordChangeProvider.notifier.change(current:, next:, confirmation:)`, `passwordRules(password)` | `passwordRules` says for each rule whether what is typed fits. Only with `account.hasPassword`; without one offer the emailed link. Other devices are signed out |
| Two-step sign-in | `twoFactorProvider`: `setUp()` gives `setup` (`secret`, `otpauthUrl` opens an authenticator app, `qrSvg`), then `enable(code)`; `disable(code)`; `cancel()` | Only with `account.canUseTwoFactor`; it is on when `account.twoFactorEnabled`. The secret is shown and copied, never logged |
| Telegram | `telegramProvider`, `telegramActionProvider.notifier.connect() / disconnect()` | Leave the card out on `TelegramUnavailable`. On `TelegramWaiting` open `link.url` with `externalLauncherProvider.openOutside`; "I have connected" is `telegramProvider.notifier.refresh()`, and still waiting afterwards means "not connected yet". Ask before disconnecting |
| API keys of a merchant | `apiKeysProvider`, `key.stateAt(now)` | Only with `account.canSeeApiKeys`. Read only: the team makes and revokes them, so lead to it: `merchantWhatsAppProvider` (its `chatLink(message)` opens the chat), or support without a number. The website also explains here how to enter a key in Dhru (`lib/i18n/messages/merchant-settings.ts`) |
| Privacy | `dataRequestProvider(DataRequestKind.export / erasure)`, its notifier's `requestExport()` / `requestErasure()` | One for each kind, so the answer to one stays beside the other. Erasure only with `account.canRequestErasure`, after a question. The answer says how the request stands and by when the team answers (`dueAt`) |

## Notifications

| Need | Take | Notes |
|---|---|---|
| Badge | `unreadCountProvider`, text from `unreadBadge(count)` | null = not known yet: no badge. It asks the API only while something listens to it |
| The list and its unread view | `notificationListProvider(NotificationView.all / unread)` | `PagedState`; it changes by itself with live items and reads. Title and body are plain text. `link` goes through `appLinksProvider.fromPath` |
| Price notice | `item.prices`: `direction`, `changePercent`, `link`; `item.moreServices` | |
| Mark one read | `notificationReaderProvider.markRead(item)` | shows at once; a returned `Failure` is a message. Following an item: `opened(item)` |
| Mark all read | `markAllReadProvider.notifier.markAll(items on screen)` | |
| Toasts | `ref.listen(notificationToastProvider, …)` in the app's shell, without `fireImmediately` | each state that is not null is shown once: `ItemToast` or `SummaryToast(count)`. The inbox screen calls `screenOpened()` and `screenClosed()` on its notifier |
| A merchant's emails | `notificationPreferencesProvider`, `saveNotificationPreferencesProvider.notifier.save(threshold:, email:)` | only with `account.canSetNotificationPreferences`. A refused switch: `eventFailures` of the notifier; a wrong amount: the field `lowBalanceThreshold` |

The names of categories and events are words of the screens; the API sends only `category` and `event`, and for the events of a merchant's emails also its own `label`: use it for an event the screens do not know. The shop's are `categories` in `lib/i18n/messages/notifications.ts` and `eventList` in
`merchant-settings.ts`.

## Wallet, adding funds and invoices

Every amount here is in US dollars. The website may add an estimate in the shop's currency next to a balance: `approximateIn(amount, currency)`, null when there is none to show.

| Need | Take | Notes |
|---|---|---|
| Balance on the home screen | `homeBalanceProvider` | null = not known yet; else `HomeSignedOut`, `HomeNoWallet` or `HomeAvailable(available, canAddFunds)` |
| The balance | `walletProvider` | `RetailWallet` or `MerchantWallet`; it follows live events. What a retail one allows: `walletCapabilitiesProvider` (null for a merchant): `show`, `canAddFunds`, `canPay`, and the notices `frozenAt` (say only since when), `isNegative`, `isSwitchedOff` |
| Statement | `statementProvider` (`PagedState`) | the name of a line: `statementKindName(family, line.kind)`; `line.orderName` names the order of a customer's line; a merchant's line has none, `line.memo` describes it. Customers only: `statementRangeProvider.notifier.choose(from:, to:)` with `YYYY-MM-DD`; it returns the problem of a range it does not take. Merchants only: `statementExportProvider.notifier.export()` |
| Payment methods | `paymentMethodsProvider` | for both families; `preselectedMethod(methods, walletOnHold:)`; picture `logoPath`, else an icon by `iconKind` |

**Customers** add funds with a top-up:

| Need | Take | Notes |
|---|---|---|
| The form | `topUpFormProvider.notifier.send(wallet:, method:, amount:)` | fee and what arrives while typing: `topUpEstimate`. Result: `TopUpCreated` (go to the top-up, which shows the transfer details), `TopUpPaymentOpened` (the payment page is open), `TopUpPaymentNotOpened` (go to the top-up and offer the page again) |
| Sentences of a refusal | `topUpRefusals(failure, TopUpAction.…, method:, limits:)` | each has a `field`, or null for the whole form. Show them after the first try to send, not while typing |
| Lists and one top-up | `latestTopUpsProvider` (ten), `topUpsProvider` (`PagedState`), `topUpProvider(id)` | `awaitsReceipt` = offer receipt and cancel; `instructionsToShow`; `paymentPage` = offer to continue the payment (`externalLauncherProvider.openInBrowserTab`); `rejectionReason` is plain text |
| Receipt, cancel | `topUpReceiptProvider(id)`, `topUpCancelProvider(id)` | the file first goes up with `fileUploadProvider`, which gives the `fileId` |
| Back from the payment page | `returnCheckProvider(id)` | watch it when `AppDestination.wallet` names a `returnedTopUp`, and after `TopUpPaymentOpened`. It asks by itself. After two minutes without news it is `CheckTimedOut`: no failure, the balance is credited as soon as the payment is confirmed. It still asks now and then, so it can turn into any of the others, and a return to the app starts the two minutes again. So does `checkAgain()` of its notifier: call it with a "Check again" button and when the payment page is opened once more. A confirmed card payment is credited only some minutes later (ten by default): until then it is `PaymentInReview`, and `CheckTimedOut` once the two minutes are over. Word that one so that it also fits a payment that has arrived |

**Merchants** add funds by paying an invoice:

| Need | Take | Notes |
|---|---|---|
| List and filter | `invoicesProvider` (`PagedState`), `invoiceFilterProvider.notifier.choose(InvoiceFilter(…))` | wait for a pause in typing before you choose a new `search`. Numbers for the tabs: `invoiceCountsProvider`; null = could not be read |
| One invoice | `invoiceProvider(id)` | `paymentPage`, `canSendReceipt`, `receiptNeedsMethod`, `isAwaitingReview`, `instructionsToShow`; `pdfFileId` and a payment's `receiptFileId` open with `fileDownloadProvider` |
| The form | `invoiceFormProvider.notifier.send(method:, amount:)` | `InvoiceCreated`, `InvoicePaymentOpened`, `InvoicePaymentNotOpened`; sentences: `invoiceCreateRefusals(failure, method:)` |
| Receipt | `invoiceReceiptProvider(id).notifier.send(invoice, fileId:, reference:, methodId:)` | `methodId` only with `receiptNeedsMethod`, from `receiptMethods(methods)`; sentences: `invoiceReceiptRefusals(failure)` |

The providers of one family answer the other with `RANK_NOT_ALLOWED` and send nothing: choose the screen by `accountProvider`.

## Checkout

Customers buy here; visitors too, but only when the build (`GUEST_CHECKOUT`) and the shop both allow it. A merchant never does: every step leads to its own order form. The app watches `unfinishedCheckoutProvider` from its start, so that a record never waits for another account.

| Need | Take | Notes |
|---|---|---|
| The form of a service | `checkoutFormProvider((slug: …, quantity: …))` | `quantity` null = the service's own; states below |
| The checkout that is open | `openCheckoutProvider(token)` | also for `AppDestination.checkoutSession` and `checkoutResume`; states below |
| The wait for the payment | `paymentWaitProvider(token)` | also for `checkoutReturn`. It asks every 3 s while the app is in front, for two minutes: `WaitingForPayment(note)`, `PaymentReceived(checkout)` = open the order by its `trackingToken`, `WaitTimedOut(reference)` with `checkAgain()`, `WaitNotFound`. After the two minutes it still asks now and then, and starts again when the person comes back or opens the payment page again, so `WaitTimedOut` can turn into any of the others |
| Time left of the price | `countdownProvider(checkout.expiresAt)` | seconds; `clockText` writes them |
| "Continue your checkout" | `unfinishedCheckoutProvider` | null = none; else open its `token` |

**The form** is `FormSignIn`, `FormMerchant(serviceId)` (open `orderFormProvider(serviceId)`), `FormClosed(gone)`, `FormClosed(file)` (lead to support: the team handles these), `FormUnavailable(failure)` with `retry()`, `FormReady`, or `FormOpened(token)`: go on with the token. `FormReady` has
- the boxes: the email (`emailLocked` for an account), the country when `asksCountry` (from `offeredCountriesProvider`), a region when `regions` is not empty, `service.fields`, the quantity when `asksQuantity`. Set them with `setEmail`, `setCountry`, `setRegion`, `setInput(key, text)`, `setQuantity`; `submit()` opens the checkout.
  Sentences stand in `errors` under `email`, `country`, `region`, `quantity` and `inputs.<key>`;
- `estimatedNet`, `estimatedTax`, `estimatedTotal`: estimates, with tax once `isTaxKnown`. `pricing` = a new price is on its way. `quantityChanged` = say that the service sells other quantities now;
- `problem`: a message for the whole form, with a `reference` for support and a `wayOut` (`signIn`, `support`, `reopen`, `addFunds`).

**The open checkout**:
- `CheckoutLoading`, `CheckoutLoadFailed(failure)` with `retry()`, `CheckoutNotFound`, `CheckoutForMerchant(checkout)` (open `orderFormProvider(checkout.service.id)`).
- `CheckoutOpen`: the amounts are `checkout.display`; the balance pays `checkout.usd`. One box for each of `checkout.consent.requiredPurposes`, ticked by `accepted`, set with `accept(purpose, …)`; `unticked` are the forgotten ones; `marketing` is optional. The ways to pay are `balance` (with its `note(checkout.currency)`)
  and `checkout.paymentMethods`; `choice` null = there is none. `choose(…)`, then `pay()`.
- `payment`: `PaymentSending` = busy. `PaymentPage(opened: …)` = the payment page is open in a browser tab: show the wait, and offer the page again with `openPaymentPage()`, which never starts a second payment.
- `paymentStarted`: a payment page was handed out before, maybe by an earlier run of the app, so the money can be on its way. Show the wait first, and offer to pay again only after `WaitTimedOut`.
- It reads itself again: a payment that arrives late, a price lock that ended while the phone slept and a changed balance show by themselves. The form follows the email and the country of the account in the same way.
- `problem` as in the form. `reopen` opens the form with `restart`.
- `CheckoutPaid`: without a `trackingToken` the order is being made, so show the wait.
- `CheckoutAwaitingPayment`: the price lock ended after a payment page was handed out. Show the wait, and offer `restart` only after `WaitTimedOut`: earlier it invites a second payment.
- `CheckoutExpired`: offer `restart`. While it is null, the service is still looked up, could not be read or is not on sale: lead to the catalog, and do not say that it is gone.

## Orders

**Merchants** order from their price list. The amounts are in US dollars.

| Need | Take | Notes |
|---|---|---|
| Dashboard | `orderDashboardProvider` | see "Fresh values" below |
| Badge on "Orders" | `ordersInProgressProvider` | how many are pending or processing, for merchants and for customers |
| List, filter, CSV | `merchantOrdersProvider` (`PagedState`), `merchantOrderFilterProvider.notifier.apply(MerchantOrderFilter(…))`, `orderExportProvider.notifier.export()` | `statuses` takes several (`OrderStatus.inProgress` = pending and processing), none = all; days are `YYYY-MM-DD`. The file has the same filters as the list; `EXPORT_TOO_LARGE` has its sentence |
| One order | `merchantOrderProvider(id)`: `order`, `answers`, `events` | It is read every 30 s while it is open and on live events. While a dialog is up, call `hold()` of its notifier and the function it returns when the dialog closes: the timed reads wait meanwhile. A live event or a return to the app still changes the order, so the dialog must not count on a button that can go. `OrderResult.codes` = a list of codes to copy, else plain text |
| Cancel, ask for verification | `orderActionProvider(id).notifier.cancel() / verify()` | show the buttons by `order.canCancel` and `order.canVerify`; ask first. `orderActionNotes(order)` gives the sentence under each |
| The order form | `orderFormProvider(serviceId)` | see below |

**Fresh values.** The API tells a merchant nothing live about the result of an order. The list, the dashboard and the wallet are read again when the app comes back to the front, after every action (also one whose answer was lost), and when an open order turns out to have another status. Give the list and the dashboard a pull to refresh.

The order form is `OrderFormLoading`, `OrderFormUnavailable` (not for sale to this account), `OrderFormFailed(failure)` or `OrderFormOpen`. Two steps, `step`: the details, then the review.
- `setQuantity`, `setField`, `setFile` while typing; `proceed()` checks and returns the first box with a message, to focus it; `editDetails()` goes back; `place()` orders.
- `place()` first reads the service again, with `isSending` from the tap on. Nothing is sent when that fails (`reloadFailure`), when what was typed no longer fits (back at the details) or when the price went up (`PriceChanged`): the
  new price is then on screen, and the next tap orders at it.
- When the service sells other quantities now, the form goes back to the details with a message under `quantityBox`. Show that message also for a service with one fixed quantity, where there is no box to choose from.
- `messages` holds the sentence of each box under `quantityBox`, `inputBox(key)` and `fileBox`. `draft` holds the fields, `draft.reviewValues` what the review lists, `available` and `afterOrder` the balance, `isLowBalance` a warning.
- `refusal` says why an order was not placed: `PriceChanged(listed, current)` (say both prices), `DuplicateOrder(orderId)` (link to it), `InsufficientFunds` (lead to adding funds), `BoxesRefused` (the messages say it), `OrderFailed(message)`.
- "Place the order" is off while `isSending`, `isWaiting` or `isReloading`. `reloadFailure` = the service could not be read again: word it with `failureText`, "try again" is `reload()`.
- `placedOrderId` = placed: open the order. The same tap never orders twice, also after a lost connection, as long as the form stays open.

**Customers and visitors** order through the checkout and follow an order by its tracking token, which is a password (see "Tokens" above).

| Need | Take | Notes |
|---|---|---|
| A customer's orders | `retailOrdersProvider` (`PagedState`), `retailOrderStatusesProvider.notifier.choose({…})`, an empty set = all | `number` = `SF-…`; `totalPrice` is in US dollars and before tax: show `taxAmount` beside it when it is above zero. `paidIn` names the currency the buyer saw when it was another. A row opens with its `trackingToken`; null = nothing to open |
| The newest orders on a customer's front page | `latestRetailOrdersProvider` | five and the total, whatever the list above is narrowed to |
| A customer's orders on their way | `retailOrdersInProgressProvider` | the newest 20 that are pending or processing, and how many there are |
| One order | `trackedOrderProvider(token)` | also for visitors; the value null = no such order. "Copy the link" = `appLinksProvider.orderAddress(token)` |
| Orders of a visitor on this device | `guestOrderListProvider` | empty while someone is signed in |
| Tax receipt | `receiptProvider(token).notifier.download()` | `NOT_FOUND` = this order has none; `UNAVAILABLE` = try again |

An `OrderDestination` can hold either: `merchantOrderId(segment)` gives the id of a merchant's order, or null for a tracking token.

## Support tickets

| Need | Take | Notes |
|---|---|---|
| List | `ticketListProvider` (`PagedState`), `ticketStatusFilterProvider.notifier.show({…})` | an empty set = all. A row opens `conversationProvider(row.access)`; `activityAt` is its time, `hasUnread` its dot |
| Tickets of a visitor on this device | `guestTicketListProvider` | empty while someone is signed in |
| The dot on "Support" | `unreadTicketsProvider` | the shell watches it always and calls `onNavigation()` of its notifier when the person goes to another page |
| New ticket without an account | `guestTicketProvider.notifier.send(GuestTicketForm(…))` | `order` takes a pasted order link or the token itself; the email may be empty then |
| New ticket of an account | `newTicketProvider.notifier.send(AccountTicketForm(…))`, `newTicketFilesProvider` | after a lost answer the ticket is looked for among the newest ones, at once and before the next try: it is never opened twice |
| Its picker of the order | `ticketOrdersProvider(order)` | `order` = the id or the tracking token of the order the form was opened for, or an empty text. `offered` = the 50 newest orders, and that one first when it is older; `asked` = its id, null when it is not among the orders of the account. The chosen `id` is the form's `orderId`; before the orders are read, a customer's token goes into `orderToken` and is looked up before the ticket leaves |
| Open or save a file | `ticketFileProvider((access: …, file: …)).notifier.download()` | |

`SentTicket.page` is where the new ticket is read. It is null for a visitor who named no order: show the number, and that the link was sent to `email`, or to the address of the order when that is empty.

**A conversation** is `conversationProvider(access)`, with `TicketByToken(token)` for a link (visitors and customers) and `TicketById(id)` for a merchant's ticket:
- `ConversationReady(chat)`: `chat.ticket` (number, subject, category), `chat.conversation` (messages, status, `receipt` = what stands under the person's last message), `chat.link` (say something only for `live` and `lost`), `chat.order`, `chat.newTicket` (where "Open a new ticket" of a closed one goes).
- `ConversationFailed(failure)`: `refresh()` tries again. 401 on a merchant's ticket = ask for the sign-in, the ticket opens by itself after it.
- `ConversationEnded`: the link has ended, or there is no such ticket. `ConversationClosed`: somebody signed in or out while a link was open. It stays closed for as long as it is watched, also after `refresh()` or `ref.invalidate`: to offer it again, leave the page first and then open the link.
- `chat.reply` is the bottom of the page: a box with `draft` (`write(text)`), or once it is `closed` a notice, which says `discarded` (what was being written is gone) or shows `unsentText` to copy.
- `pick(files)`, `removeFile(key)` and `chat.attachments`: `chips` with their status, `note` when files were left out. `send()` is true when the message arrived; `chat.sendFailure` says why not, and the text stays. After a lost answer the ticket says whether the message arrived, at once and before the next one is sent.
- Messages count as seen only when they were on screen: call `seeEnd(onScreen: …, lastMessageId: chat.conversation.messages.last.id)` when the end of the list comes into view or leaves it, and again after a new last message is drawn.

## Seeing a screen without a phone

`flutter test` can draw a real screen, with the real providers on the contract's examples, into a PNG. This recipe was tried in a cloud session (fonts, icons, dark theme, 320 px with double text size, a live stream):

```dart
/// Loads the fonts of pubspec.yaml: without this a test draws every letter as a box.
Future<void> loadAppFonts() async {
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>;
  for (final family in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(family['family'] as String);
    for (final font in (family['fonts'] as List<dynamic>).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}

testWidgets('wallet', (tester) async {
  final app = TestApp();
  app.api.reply('GET', '/store/v1/me/wallet', contractRoute('GET', '/store/v1/me/wallet').example);
  await tester.runAsync(loadAppFonts);
  await tester.runAsync(() => app.signIn(AccountFamily.store));
  tester.view
    ..devicePixelRatio = 2
    ..physicalSize = const Size(360, 800) * 2;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: app.container,
      child: RepaintBoundary(key: key, child: /* the app's MaterialApp with the screen */),
    ),
  );
  // Not pumpAndSettle: it never ends while a skeleton or a spinner moves.
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.runAsync(() async {
    final image = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('build/pictures/wallet.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  });
  // Stops what the providers still run (live streams, timers) before the test ends.
  await tester.pumpWidget(const SizedBox());
  app.container.dispose();
});
```

- Every call of `TestApp` that waits (`signIn`, an action) goes through `tester.runAsync`.
- A text or a box that does not fit fails the test by itself. That is the check for small phones and large text.
- `Image.network` gets no picture in a test: give the image widget a provider that a test can replace, and look at the placeholder too.
- `build/` is not in Git: the pictures stay out of the repository.

## Files the person picks or gets

An upload is an `UploadFile(name, mimeType, bytes)`, a download a `DownloadedFile(name, mimeType, bytes)` in memory. Picking a file, and saving, opening or sharing one, belong to the screens: they need a package and, for photos and the camera, its lines in `Info.plist` and
`AndroidManifest.xml`. Give the type the system names, or an empty text: the extension then decides.

| Need | Take | Notes |
|---|---|---|
| A place for one file (a receipt, the file of an order) | `fileUploadProvider((name: 'receipt', use: FileUse.document))` | `upload(file)`, `remove()`. Idle, running (`sent` of `total`), done (`file.id` goes into the form), refused (`issueText(issue.code)`), failed (`failureText`). Another file only after `remove()`. The slot ends when nobody watches it |
| What a use takes | `FileUse.document` (5 MB), `merchantReceipt` (25 MB), `orderInput` (any type, 25 MB) | `checkFile` tells before the upload |
| Size as text | `formatFileSize(bytes)` | |
| Download a merchant's file | `fileDownloadProvider(id).notifier.download()` | gives the file, or null when it failed (the state says why) |
