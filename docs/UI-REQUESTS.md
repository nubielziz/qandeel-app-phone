# From the screens to the logic

What the screens miss below them, found while they were built. Nothing here was changed on `feat/ui`: `core`, `domain`, `data` and `application` belong to
the logic session. Each line says what the screens do until then. Items marked ★ change what a person sees.

## Open

Most of the first list is done on `main` since `3d14a71`, and the screens use it. What is left has a way around it, so nothing waits for it:

| | What | Until then |
|---|---|---|
| | `CONFLICT` for the erasure of data reads "This changed in the meantime", but its only reason is a merchant rank | the card has its own sentence |
| | `too_long` names no limit | the ticket forms have their own sentence |
| ★ | The token of a customer's own order by its id, or in the statement line | the statement reads the orders 200 at a time to open one |
| | A return check for invoices like `returnCheckProvider` of the top-ups | `InvoicePage` reads again by itself |
| | Whether what a `CachedNotifier` shows is old because its renewal failed | the page cannot say so, only that a pull failed |
| | `PreferencesSaveController` drops a second change while the first is sent | the old value shows again |
| | `ticketOrderChoicesProvider` knows neither the token of an order nor that the orders could not be read | the new ticket has its own `ticketOrdersProvider`, which finds the order of a link and offers to load again |
| | The proper minus sign in `formatMoney` for negative amounts | the screens replace it |

## What the API does not say

- A merchant's order has no delivery time, so "Delivered within 6 min" cannot show there. A tracked order has no number, price, refunded amount or service id.
- A merchant's statement line has no order id, so it cannot open its order.
- `GET /client/telegram/link` does not name its bot. "Open the bot" uses the one of the voice search section.
- No answer gives quick amounts for "Add funds": the screen offers the first four round amounts that the method accepts.
- The unread tickets are known, not how many replies each has: "New reply" instead of "1 new reply".
- ★ The public address of the API for merchants (`[YOUR API ADDRESS]`) is in no answer and no build value, so the row "Base URL" is left out.
