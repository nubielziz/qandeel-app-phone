# From the screens to the logic

What the screens miss below them, found while they were built. Nothing here was changed on `feat/ui`: `core`, `domain`, `data` and `application` belong to
the logic session. Each line says what the screens do until then. Items marked ★ change what a person sees.

## Texts (`lib/core/error/failure_text.dart` and controllers)

| | What | Until then |
|---|---|---|
| ★ | Several sentences say "Please" (`UNAUTHORIZED`, `ACCOUNT_SUSPENDED`, `RATE_LIMITED`, `MAINTENANCE`, `WALLET_FROZEN`, `TICKET_LIMIT`, `no_document`, `blocked`, the general one), and so do `open_checkout_controller.dart` and `checkout_form_controller.dart`. The design's texts never do | shown as they are |
| ★ | `RATE_LIMITED` with a time reads "Too many attempts. Please wait and try again. Try again in 40 s." | shown as it is |
| | `UNAUTHORIZED` does not say that a session ended | the root of the app has its own two sentences (`lib/app/ui/app.dart`) |
| | `CONFLICT` for the erasure of data reads "This changed in the meantime", but its only reason is a merchant rank | the card has its own sentence |
| | `too_long` names no limit | the ticket forms have their own sentence |

## Providers

| | What | Until then |
|---|---|---|
| ★ | Filters of both order lists hold one status; the API takes several. The chip "Processing" of the design also means the pending ones | "Processing" leaves the pending ones out |
| ★ | `PagedNotifier.refresh()` drops the later pages that were loaded | a pull at the end of a long list goes back to its first page |
| ★ | A customer's running orders that do not follow the filter of the list | `home_orders.dart` reads the 20 newest orders itself; an older running one does not show on Home |
| | The token of a customer's own order by its id, or in the statement line | the statement reads the orders 200 at a time to open one |
| | `dataRequestProvider` as a family by `DataRequestKind` | the privacy page has a private one |
| | A return check for invoices like `returnCheckProvider` of the top-ups | `InvoicePage` reads again by itself |
| | Whether a payment page was opened in an earlier run, as a field of `CheckoutOpen` | the page reads `unfinishedCheckoutProvider` |
| | A way to read a merchant's own prices again | a pull to refresh does not renew them; live events and the limit of five minutes do |
| | A failed renewal of a stored copy (`CachedResource`) | the page cannot say that what it shows is old, only that a pull failed |
| | `PreferencesSaveController` drops a second change while the first is sent | the old value shows again |
| | `ticketOrdersProvider` (the newest orders for the box of a new ticket) belongs into `support/application` | it is in `support/presentation` |
| | The checks of a password one by one (length, variety) | the four ticks of the password page repeat the numbers 10, 128 and 5 |
| | The number of tickets with news, not only yes or no | "New reply" instead of "1 new reply" |

## Formats and links

| | What | Until then |
|---|---|---|
| | A short time of day and "March 2025" in `core/format/dates.dart` | one file of the screens cuts them |
| | `AppLinks.orderAddress(token)` | the page of a tracked order builds the address itself |
| | The proper minus sign in `formatMoney` for negative amounts | the screens replace it |

## What the API does not say

- A merchant's order has no delivery time, so "Delivered within 6 min" cannot show there. A tracked order has no number, price, refunded amount or service id.
- A merchant's statement line has no order id, so it cannot open its order.
- `GET /client/telegram/link` does not name its bot. "Open the bot" uses the one of the voice search section.
- No answer gives quick amounts for "Add funds": the screen offers the first four round amounts that the method accepts.
- ★ The public address of the API for merchants (`[YOUR API ADDRESS]`) is in no answer and no build value, so the row "Base URL" is left out.
