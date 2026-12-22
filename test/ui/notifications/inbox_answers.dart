import 'package:imei_hub/core/session/account_family.dart';

import '../../support/fake_api.dart';
import '../../unit/features/notifications/inbox_harness.dart';
import '../support/live.dart';

export '../../unit/features/notifications/inbox_harness.dart' show Streams, clientInbox, itemJson, storeInbox;

/// The notifications of the design, for the moment of the pictures.
final List<Map<String, Object?>> boardItems = [
  itemJson(
    45,
    title: 'Order #2479 is completed',
    body: 'Full GSX Check. The result is ready to copy.',
    link: '/account/orders/2479',
    createdAt: '2026-11-09T08:30:00.000Z',
  ),
  {
    ...itemJson(
      44,
      category: 'price',
      title: 'A service you buy costs less',
      body: r'Griffin-Unlocker Create New Account 6 Months: $36.50, now $33.70',
      link: '/services',
      createdAt: '2026-11-09T08:00:00.000Z',
      event: 'rank.prices_changed',
    ),
    'prices': [priceJson(7, 'Griffin-Unlocker Create New Account 6 Months')],
    'pricesTotal': 1,
  },
  itemJson(
    43,
    category: 'support',
    title: 'Support replied to ticket 318',
    body: 'We asked the supplier to check it again.',
    link: '/account/support/318',
    createdAt: '2026-11-09T07:52:00.000Z',
    event: null,
  ),
  itemJson(
    42,
    title: 'Order #2478 was rejected',
    body: r'$20.55 is back in your wallet.',
    link: '/account/orders/2478',
    createdAt: '2026-11-08T18:20:00.000Z',
    readAt: '2026-11-08T19:00:00.000Z',
    event: 'order.failed',
  ),
  itemJson(
    41,
    category: 'wallet',
    title: 'Deposit approved',
    body: r'$250.00 was added to your wallet.',
    link: '/account/wallet',
    createdAt: '2026-11-08T14:05:00.000Z',
    readAt: '2026-11-08T19:00:00.000Z',
    event: 'deposit.approved',
  ),
];

/// One service of a price notice as the API sends it.
Map<String, Object?> priceJson(
  int serviceId,
  String name, {
  String? slug = 'griffin-unlocker-6-months',
  String before = '36.5000',
  String now = '33.7000',
}) => {'serviceId': serviceId, 'name': name, 'slug': slug, 'previousPrice': before, 'price': now, 'currency': 'USD'};

/// The inbox route of a family.
String inboxOf(AccountFamily family) => family == AccountFamily.client ? clientInbox : storeInbox;

/// Prepares every answer a page of notifications asks for, except the account itself. The answers of the inbox depend on the view,
/// as the API's do; without [items] it cannot be reached.
Streams prepareInbox(
  LiveScreen screen, {
  required List<Map<String, Object?>>? items,
  AccountFamily family = AccountFamily.client,
  int? unread,
  int? total,
}) {
  final streams = Streams(screen.app);
  final open = [
    for (final item in items ?? const <Map<String, Object?>>[])
      if (item['readAt'] == null) item,
  ];
  screen.api
    ..example('GET', '/store/v1/config')
    ..reply('GET', '${inboxOf(family)}/unread-count', {'unread': unread ?? open.length})
    ..on(
      'GET',
      inboxOf(family),
      (request) => items == null
          ? FakeReply.unreachable()
          : pageReply(request, request.query['unread'] == null ? items : open, total: total),
    );
  return streams;
}

/// The rows a request asks for, of [rows].
FakeReply pageReply(SentRequest request, List<Map<String, Object?>> rows, {int? total}) {
  final (start, end) = (int.parse(request.query['_start']!.single), int.parse(request.query['_end']!.single));
  return FakeReply(200, rows.skip(start).take(end - start).toList(), {'x-total-count': '${total ?? rows.length}'});
}
