import 'package:flutter/widgets.dart';
import 'package:imei_hub/app/ui/navigation/navigation_bar.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/catalog/presentation/services_page.dart';

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../support/live.dart';

const servicesRoute = '/store/v1/services';
const categoriesRoute = '/store/v1/categories';
const configRoute = '/store/v1/config';
const searchRoute = '/store/v1/search';
const suggestRoute = '/store/v1/search/suggest';
const merchantRoute = '/client/services';
const exportRoute = '/client/prices/export';

/// The Services tab as the shell shows it: on the page, with the bar over its end.
Widget servicesTab({ServicesDestination? start}) => AppPage(
  child: Stack(
    children: [
      Positioned.fill(child: ServicesPage(start: start)),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: AppNavigationBar(tab: AppTab.services, onTab: (_) {}, onScan: () {}, runningOrders: 2),
      ),
    ],
  ),
);

Map<String, Object?> _first(String route) =>
    (contractRoute('GET', route).example! as List<Object?>).first! as Map<String, Object?>;

/// One service of the public list, made of the contract's example.
Map<String, Object?> serviceJson(
  int id,
  String title,
  String price, {
  required int minutes,
  String brand = '',
  String network = '',
  String type = 'imei',
  (int, String) category = (1, 'Apple GSX Services'),
}) {
  final example = _first(servicesRoute);
  return {
    ...example,
    'id': id,
    'slug': 'service-$id',
    'title': title,
    'brand': brand,
    'network': network,
    'type': type,
    'deliveryMinutes': minutes,
    'etaText': '',
    'imageUrl': null,
    'category': {'id': category.$1, 'slug': '${category.$1}-category', 'name': category.$2},
    'price': {...example['price']! as Map<String, Object?>, 'currency': 'USD', 'net': price, 'gross': price},
  };
}

/// The services of the design's boards.
final List<Map<String, Object?>> imeiServices = [
  serviceJson(
    11,
    'Apple All iPhone / iPad / MacBook Full GSX Check - All GSX info & [MDM] Full Report By IMEI/SN',
    '0.4700',
    minutes: 6,
    brand: 'Apple',
  ),
  serviceJson(
    12,
    'USA AT&T - iPhone / Generic - Unlock Service [Account2 Locked / IMEI2 Passcode Locked]',
    '9.8000',
    minutes: 2880,
    network: 'AT&T',
    category: (2, 'U.S.A - AT&T Unlock Services'),
  ),
  serviceJson(
    13,
    'Samsung FRP Worldwide (VIP) - IMEI/SN Service / Android 11-14 / High Models',
    '20.5500',
    minutes: 1440,
    brand: 'Samsung',
    category: (3, 'Samsung Frp BY IMEI'),
  ),
  serviceJson(
    14,
    '#3983 Xiaomi Remove MiCloud Account (Clean Only) - Ghana',
    '23.7900',
    minutes: 1440,
    brand: 'Xiaomi',
    category: (4, 'Xiaomi Mi Account Remove'),
  ),
  serviceJson(
    15,
    'Apple iPhone / iPad FMI Status & iCloud Clean/Lost Check [IMEI/SN]',
    '0.0200',
    minutes: 3,
    brand: 'Apple',
  ),
  serviceJson(16, 'Apple iPhone Carrier + Sim Lock Check - Direct API', '0.0300', minutes: 4, brand: 'Apple'),
];

final List<Map<String, Object?>> serverServices = [
  for (final (index, (title, price, minutes)) in [
    ('Griffin-Unlocker Create New Account 12 Months', '43.3000', 5),
    ('Pixel Utility Tool - [1 Year Activation]', '20.0000', 5),
    ('Alien Tool 12 Months Activation For (Moto FRP-UBL-PayJoy)', '30.2000', 10),
    ('Android Multi Tool (AMT) - 12 Months', '23.8000', 1),
  ].indexed)
    serviceJson(
      21 + index,
      title,
      price,
      minutes: minutes,
      type: 'server',
      category: (20 + index, 'Tools ${index + 1}'),
    ),
];

/// The categories of the board, in the shop's order: an id, the name, the type and the number of services.
const _categories = [
  (1, 'Apple GSX Services', 'imei', 16),
  (2, 'U.S.A - AT&T Unlock Services', 'imei', 15),
  (3, 'Samsung Frp BY IMEI', 'imei', 4),
  (4, 'Xiaomi Mi Account Remove', 'imei', 55),
  (5, 'OumseGsmToolPro', 'server', 8),
  (6, 'MdmFix Tool', 'server', 2),
  (7, '360 TOOL', 'server', 7),
  (8, 'Alien Tool', 'server', 4),
  (9, 'Android Multi Tool (AMT)', 'server', 4),
  (10, 'Android Root Tool [ART]', 'server', 2),
  (11, 'AnonySHU Tool', 'server', 3),
  (12, 'APPLE CHECKING SERVICES', 'imei', 26),
  (13, 'Chimera Tool Activation & Credits', 'server', 4),
  (14, 'Griffin-Unlocker', 'server', 12),
  (15, 'Samsung Network Unlock', 'imei', 8),
  (16, 'UnlockTool', 'remote', 1),
];

List<Map<String, Object?>> get categoryRows => [
  for (final (id, name, type, count) in _categories)
    {'id': id, 'slug': '$id-category', 'name': name, 'type': type, 'serviceCount': count},
];

Map<String, Object?> configJson({List<String> types = const ['imei', 'server', 'remote']}) => {
  ...contractRoute('GET', configRoute).example! as Map<String, Object?>,
  'serviceTypes': types,
  'topCategories': [
    for (final (id, text, color) in [
      (3, 'NEW', '#a21616'),
      (1, 'TOP', '#f59e0b'),
      (5, 'HOT', '#e11d48'),
      (6, 'EXCLUSIVE', '#2563eb'),
    ])
      {
        'categoryId': id,
        'title': null,
        'label': {'text': text, 'color': color},
      },
  ],
};

FakeReply rows(List<Map<String, Object?>> rows, {int? total}) =>
    FakeReply(200, rows, {'x-total-count': '${total ?? rows.length}'});

/// The services of the boards by the type asked for.
FakeReply servicesOfBoards(SentRequest request) => rows(switch (request.query['type']) {
  ['server'] => serverServices,
  ['remote'] => const [],
  _ => imeiServices,
});

/// The shop of the boards: its settings, its categories and the services of each type.
void openShop(
  LiveScreen screen, {
  List<String> types = const ['imei', 'server', 'remote'],
  ReplyWith services = servicesOfBoards,
  ReplyWith? categories,
}) => screen.api
  ..reply('GET', configRoute, configJson(types: types))
  ..on('GET', categoriesRoute, categories ?? (_) => FakeReply(200, {'categories': categoryRows}))
  ..on('GET', servicesRoute, services)
  ..reply('GET', '/client/notifications/unread-count', {'unread': 3})
  ..reply('GET', '/store/v1/me/notifications/unread-count', {'unread': 3});

/// The answer of a search: [hits] of [total], changed by [patch].
Map<String, Object?> found(List<Map<String, Object?>> hits, {int? total, Map<String, Object?> patch = const {}}) => {
  ...contractRoute('GET', searchRoute).example! as Map<String, Object?>,
  'hits': hits,
  'total': total ?? hits.length,
  ...patch,
};

/// One service of a merchant's own catalog.
Map<String, Object?> merchantJson(
  int id,
  String name,
  String price, {
  String type = 'imei',
  int minutes = 5,
  (int, String) category = (1, 'Apple GSX Services'),
}) => {
  ..._first(merchantRoute),
  'id': id,
  'name': name,
  'type': type,
  'category': {'id': category.$1, 'name': category.$2},
  'price': price,
  'deliveryTime': '',
  'slaMinutes': minutes,
};

final List<Map<String, Object?>> merchantServices = [
  merchantJson(11, 'Apple All iPhone / iPad / MacBook Full GSX Check - All GSX info & [MDM]', '0.4200', minutes: 6),
  merchantJson(15, 'Apple iPhone / iPad FMI Status & iCloud Clean/Lost Check [IMEI/SN]', '0.0180', minutes: 3),
  merchantJson(16, 'Apple iPhone Carrier + Sim Lock Check - Direct API', '0.0250', minutes: 4),
  merchantJson(
    13,
    'Samsung FRP Worldwide (VIP) - IMEI/SN Service / Android 11-14 / High Models',
    '18.9000',
    minutes: 1440,
    category: (3, 'Samsung Frp BY IMEI'),
  ),
  merchantJson(
    12,
    'USA AT&T - iPhone / Generic - Unlock Service [Account2 Locked / IMEI2 Passcode Locked]',
    '8.9500',
    minutes: 2880,
    category: (2, 'U.S.A - AT&T Unlock Services'),
  ),
  merchantJson(
    21,
    'Griffin-Unlocker Create New Account 12 Months',
    '39.9000',
    type: 'server',
    category: (14, 'Griffin-Unlocker'),
  ),
];

/// The popular searches of the shop.
FakeReply suggested(List<String> popular) => FakeReply(200, {
  ...contractRoute('GET', suggestRoute).example! as Map<String, Object?>,
  'q': '',
  'ghost': null,
  'completions': const <Object?>[],
  'services': const <Object?>[],
  'filters': const <Object?>[],
  'popular': popular,
});
