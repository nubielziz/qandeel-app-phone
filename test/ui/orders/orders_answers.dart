import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/navigation/navigation_bar.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/orders/presentation/orders_page.dart';

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../support/live.dart';

const griffin = 'Griffin-Unlocker Create New Account 12 Months';
const unlock = 'USA AT&T - iPhone / Generic - Unlock Service [Account2 Locked / IMEI2 Passcode Locked]';
const gsx = 'Apple All iPhone / iPad / MacBook Full GSX Check - All GSX info & [MDM] Full Report By IMEI/SN';
const frp = 'Samsung FRP Worldwide (VIP) - IMEI/SN Service / Android 11-14 / High Models';

Map<String, Object?> _rowOf(String route) => {
  ...(contractRoute('GET', route).example! as List<dynamic>).first as Map<String, dynamic>,
};

/// A row of `GET /client/orders`.
Map<String, Object?> merchantRow(
  int id,
  String status, {
  String service = gsx,
  String type = 'imei',
  String price = '0.4700',
  String at = '2026-11-09T08:30:00.000Z',
  String? verification,
}) => {
  ..._rowOf('/client/orders'),
  'id': id,
  'status': status,
  'service': {'id': 42, 'name': service, 'type': type},
  'totalPrice': price,
  'createdAt': at,
  'verificationStatus': verification,
};

/// A row of `GET /store/v1/me/orders`.
Map<String, Object?> customerRow(
  int id,
  String status, {
  String service = gsx,
  String price = '0.4700',
  String tax = '0.0000',
  String currency = 'USD',
  String? token,
  String at = '2026-11-09T08:30:00.000Z',
}) => {
  ..._rowOf('/store/v1/me/orders'),
  'id': id,
  'status': status,
  'service': {'id': 42, 'name': service},
  'totalPrice': price,
  'taxAmount': tax,
  'currency': currency,
  'trackingToken': token,
  'createdAt': at,
};

/// The answer of `GET /store/v1/orders/{token}`.
Map<String, Object?> trackedOrder(
  String status, {
  String service = gsx,
  String type = 'imei',
  String delivery = '5 min',
  String at = '2026-11-09T08:30:00.000Z',
}) => {
  ...contractRoute('GET', '/store/v1/orders/{token}').example! as Map<String, dynamic>,
  'status': status,
  'service': {'name': service, 'type': type, 'deliveryTime': delivery},
  'placedAt': at,
};

/// The orders of the design's board.
final boardRows = [
  merchantRow(2482, 'pending', service: griffin, type: 'server', at: '2026-11-09T17:41:00.000Z'),
  merchantRow(2481, 'processing', service: unlock, at: '2026-11-09T09:12:00.000Z'),
  merchantRow(2479, 'completed'),
  merchantRow(2478, 'rejected', service: frp, price: '20.5500', at: '2026-11-08T18:20:00.000Z'),
  merchantRow(
    2477,
    'completed',
    service: 'AnonySHU Login [10 Hours]',
    type: 'server',
    price: '1.6000',
    at: '2026-11-08T16:05:00.000Z',
  ),
  merchantRow(
    2476,
    'completed',
    service: 'Android Multi Tool (AMT) - 12 Months',
    type: 'server',
    price: '23.8000',
    at: '2026-10-20T11:48:00.000Z',
  ),
];

FakeReply page(List<Object?> rows, [int? total]) => FakeReply(200, rows, {'x-total-count': '${total ?? rows.length}'});

extension OrderAnswers on LiveScreen {
  /// Signs in and prepares what the tab asks for beside the orders.
  Future<void> enter(AccountFamily family) async {
    api
      ..reply(
        'GET',
        family == AccountFamily.client
            ? '/client/notifications/unread-count'
            : '/store/v1/me/notifications/unread-count',
        {'unread': 3},
      )
      ..example('GET', '/store/v1/config');
    await signIn(family);
  }

  Future<void> enterMerchant(List<Object?> rows, [int? total]) async {
    api.on('GET', '/client/orders', (_) => page(rows, total));
    await enter(AccountFamily.client);
  }

  Future<void> enterCustomer(List<Object?> rows, [int? total]) async {
    api.on('GET', '/store/v1/me/orders', (_) => page(rows, total));
    await enter(AccountFamily.store);
  }

  /// Keeps guest orders on this phone. The answer of each is found by its token.
  Future<void> keepOrders(Map<String, FakeReply Function()> orders) async {
    api
      ..example('GET', '/store/v1/config')
      ..on('GET', '/store/v1/orders/{token}', (request) => orders[request.uri.pathSegments.last]!());
    await tester.runAsync(() async {
      for (final token in orders.keys) {
        await container.read(guestOrdersProvider).remember(token, label: 'Kept order');
      }
    });
  }

  /// The query of the last request for a list.
  Map<String, List<String>> lastQuery(String list) => api.sent('GET', list).last.query;
}

/// The tab in its place: over the page and under the bar of the app.
Widget ordersTab() => AppPage(
  child: Stack(
    children: [
      const Positioned.fill(child: OrdersPage()),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: AppNavigationBar(tab: AppTab.orders, onTab: (_) {}, onScan: () {}, runningOrders: 2),
      ),
    ],
  ),
);
