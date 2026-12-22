import 'dart:async';

import 'package:imei_hub/core/session/account_family.dart';

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../support/live.dart';

/// What the merchant of the design has done so far.
const merchantCounts = {'pending': 1, 'processing': 1, 'completed': 119, 'rejected': 6};

Map<String, Object?> exampleOf(String route) => contractRoute('GET', route).example! as Map<String, Object?>;

/// A stream that stays open and says nothing.
FakeReply quietStream(SentRequest _) => FakeReply.stream(StreamController<String>().stream);

/// The settings and the pages of the shop, which every state of the account page reads.
void shopAnswers(
  FakeApi api, {
  List<String> documents = const ['terms', 'privacy', 'refund'],
  List<String> currencies = const ['USD', 'GBP'],
  bool helpCenter = false,
  List<Map<String, Object?>> pages = const [],
}) {
  final config = exampleOf('/store/v1/config');
  api
    ..reply('GET', '/store/v1/config', {
      ...config,
      'helpCenter': helpCenter,
      'currencies': [
        for (final currency in config['currencies']! as List<Object?>)
          if (currencies.contains((currency! as Map<String, Object?>)['code'])) currency,
      ],
      'legalDocuments': [
        for (final type in documents) {'type': type, 'version': '1.0', 'effectiveFrom': '2025-11-22T12:00:00.000Z'},
      ],
    })
    ..reply('GET', '/store/v1/pages', pages);
}

void dashboardAnswers(FakeApi api, {Map<String, int> counts = merchantCounts, int openOrders = 2}) => api.reply(
  'GET',
  '/client/dashboard',
  {...exampleOf('/client/dashboard'), 'counts': counts, 'openOrders': openOrders},
);

/// Answers the reads of a merchant's account page and signs in the merchant of the design.
Future<void> signInMerchant(
  LiveScreen screen, {
  Map<String, Object?> account = const {},
  Map<String, int> counts = merchantCounts,
  int openOrders = 2,
  bool numbers = true,
  int unpaid = 1,
  bool telegram = true,
  bool telegramLinked = true,
  bool unreadTicket = true,
}) async {
  final keys = (contractRoute('GET', '/client/api-keys').example! as List<Object?>).cast<Map<String, Object?>>();
  final tickets = (contractRoute('GET', '/client/tickets').example! as List<Object?>).cast<Map<String, Object?>>();
  numbers
      ? dashboardAnswers(screen.api, counts: counts, openOrders: openOrders)
      : screen.api.on('GET', '/client/dashboard', (_) => FakeReply.unreachable());
  screen.api
    ..reply('GET', '/client/wallet', {...exampleOf('/client/wallet'), 'available': '3193.8500'})
    ..on(
      'GET',
      '/client/invoices',
      (request) => FakeReply(200, const <Object>[], {
        'x-total-count': request.query['status']?.single == 'open' ? '$unpaid' : '0',
      }),
    )
    ..reply('GET', '/client/api-keys', keys, headers: {'x-total-count': '${keys.length}'})
    ..reply(
      'GET',
      '/client/tickets',
      [
        for (final ticket in tickets) {...ticket, 'hasUnread': unreadTicket},
      ],
      headers: {'x-total-count': '${tickets.length}'},
    )
    ..reply('GET', '/client/notifications/unread-count', {'unread': 3})
    ..reply('GET', '/client/telegram/link', _telegram(available: telegram, linked: telegramLinked))
    ..on('GET', '/client/stream', quietStream);
  await screen.signIn(
    AccountFamily.client,
    account: {
      'name': 'Zain Mobile Hub',
      'email': 'ops@zainmobilehub.example',
      'twofaEnabled': true,
      'emailVerifiedAt': '2025-03-04T09:30:00.000Z',
      'createdAt': '2025-03-04T09:30:00.000Z',
      ...account,
    },
  );
}

/// The customer of the design, as the API answers the account.
Map<String, Object?> customer() => {
  ...exampleOf('/store/v1/me'),
  'name': 'Lina Saleh',
  'email': 'lina@example.com',
  'currency': 'USD',
  'phone': '+962790000000',
  'country': 'JO',
  'createdAt': '2026-11-02T09:30:00.000Z',
};

/// Answers the reads of a customer's account page.
void customerAnswers(FakeApi api, {Map<String, Object?> wallet = const {}}) => api
  ..reply('GET', '/store/v1/me', customer(), headers: const {'x-csrf-token': 'csrf-1'})
  ..example('GET', '/store/v1/me/orders', total: 3)
  ..reply('GET', '/store/v1/me/wallet', {...exampleOf('/store/v1/me/wallet'), 'available': '12.4000', ...wallet})
  ..reply('GET', '/store/v1/me/tickets', const <Object>[], headers: const {'x-total-count': '0'})
  ..reply('GET', '/store/v1/me/notifications/unread-count', {'unread': 0})
  ..reply('GET', '/client/telegram/link', _telegram(available: true, linked: false))
  ..on('GET', '/store/v1/me/stream', quietStream);

/// Signs in the customer of the design.
Future<void> signInCustomer(LiveScreen screen, {Map<String, Object?> wallet = const {}}) async {
  customerAnswers(screen.api, wallet: wallet);
  await screen.signIn(AccountFamily.store, account: customer());
}

Map<String, Object?> _telegram({required bool available, required bool linked}) => {
  'available': available,
  'linked': linked,
  'username': linked ? 'zain_hub' : null,
  'linkedAt': linked ? '2026-11-08T09:30:00.000Z' : null,
};
