# Limitations

What the app cannot do today, where it differs from the website on purpose, and what nobody has tried yet. Items marked ★ need a decision of the owner, because they change the backend or the shop.

## Needs something outside this repository

| | Finding | What it means | What the app does |
|---|---|---|---|
| ★ | Emailed links open the website: the shop has no `assetlinks.json` and no Apple association file | A sign-in link signs in the browser, not the app. A link that confirms an address, opened in a browser that is not signed in, removes the password and signs out every device: the API then trusts only the mailbox | It takes a pasted link (sign-in, new password, verify email). Two files on the shop would open the app by themselves |
| ★ | There is no route to register a device for push messages | News arrives only while the app is open | A live stream while it is in front, and a fresh read when it comes back |
| ★ | Deleting an account is a request that the team handles within 30 days, and a merchant is refused | Apple wants deletion to start inside the app; the refusal may be questioned in the review | Customers can send the request. A merchant has to ask the team |
| ★ | There is no route that names the oldest version that still works | Old versions cannot be asked to update | Nothing |
| ★ | The anti-bot check (Turnstile) has no version for apps | It runs in a WebView under the shop's address. Sign-in, sign-up, checkout and guest tickets depend on it | Built, not yet tried on a device. If Cloudflare refuses it there, the shop needs one small page for it |
| | A payment page can only return to a page of the shop | The person closes it by hand | The app asks for the payment as soon as it is in front again |
| | The live shop offered no payment methods in December 2026 | A checkout there can only be paid from the balance | It shows the methods the API gives |
| | Cloudflare stands in front of the API | A stricter rule against bots could shut the app out | Nothing |

## What the API does not offer
- Changing the email address, a list of the signed-in devices, notification settings for customers (except marketing), a date filter in a merchant's statement.
- The unit price and the result in a customer's list of orders: they are on the page of the order.
- The currency an order was paid in. The field is there, but it says US dollars for every order, so "paid in" never shows.
- A live event for the result of a merchant's order, and one for a credit to a customer's balance (that news goes by email). An open order and a running payment are asked again by themselves; a
  list follows when it is read again.
- A frozen merchant wallet: nothing in the answer says so.

## Different from the website on purpose
- **Checkout without an account** is built but switched off (`GUEST_CHECKOUT`), because the website stopped it (shop decision 013). Both the build and the shop's own setting must allow it.
- **Exported merchant orders** follow the chosen dates. The website leaves the dates out.
- **Countries at checkout** are the ones the shop sells to. The website lists all of them.
- **A merchant's order at a higher price** is never sent before the person saw that price: the app reads the service again right before it orders. The website leaves this to the API, which compares with the
  price it showed this merchant last. An order names no price, so a second device that reads the price list at the same moment can still take that check away. Only the API could close this.
- **Waiting for a payment** does not end after its two minutes: the app says so, goes on asking now and then, and starts again when the person comes back.
- **Signing out** works without the server too: the phone forgets the session, and the server's own copy ends by itself later. The website keeps the person signed in until the server answered.
- **Refused consents** are unticked and asked for again. A consent of a kind this version does not know is never sent, so the API refuses that payment until the app is updated.
- **One unfinished checkout** is remembered on the device, only for whoever started it. The app sends no campaign tags (`utm`).
- **Digits of other scripts** and full-width characters are read as the usual ones. The website also folds rarer forms (Unicode NFKC), which Dart cannot do by itself.
- **Recent searches** never keep a number that could be an IMEI or a phone, also in Arabic digits.
- **A ticket link** closes when somebody signs in or out.
- **Uploads** say what is wrong with a file (type, empty, size) in a sentence of their own. Their progress runs a little ahead: it counts what was handed to the network, not what arrived.
- A banner that leads to a site whose name has letters outside ASCII gets no link.

## Small limits of the app
- Settings, home page and categories are renewed when the person comes back or opens them again, not while the app stays in front for hours.
- Search suggestions keep their last 30 answers for the run of the app, so a price in one can be old. The page of the service shows today's.
- Every time is shown in UTC, as the website does unless it is built with another zone.
- A ticket that is opened by its link while the app still looks for the session starts again empty once the session is found.

## Checked by hand, without a test that can be repeated
Both on 2026-12-22, against the local backend:
- **Card payments**, with a stand-in for the provider on the same machine and the backend's own copy changed to accept it: a customer in pounds, a visitor whose app was closed meanwhile, a customer's
  top-up and a merchant's invoice. All four were confirmed to the app, and the money arrived.
- **An answer of the support team** in a ticket of a customer and of a merchant: it came live, counted as unread until it was seen, and the read mark went out.

## Never run
- **On a device**: nothing yet. Above all the anti-bot check in a real WebView, the keychain or keystore, the way to the payment page and to WhatsApp and back, and the app in the background. Not known: whether
  an iPhone reports that the app is away while the payment page covers it. If it does not, the wait says after two minutes that nothing came, and still follows the payment.
- **Builds** of `main`: no Android build (the machine could not reach the Android SDK) and no iOS build (it needs a Mac).
- **The production API**: never called, on purpose. Everything ran against the backend of the commit named in `CLAUDE.md`.
- **A payment with a real provider**, and a chat that really connects to the Telegram bot.
- **Search with the real engine**. The local backend answered from its database.
- **Covered only by tests with example answers**: result files of orders, orders the team rejects, order fields with a list or a pattern, an export that is too large, invoices the team writes, the limit
  of five unpaid invoices, banners with content, a help centre that is switched off, a live price change, the end of a price lock after 30 minutes, a live stream that the API closes after 15 minutes.
