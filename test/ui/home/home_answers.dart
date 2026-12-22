import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/media_image.dart';
import 'package:imei_hub/app/ui/navigation/navigation_bar.dart';
import 'package:imei_hub/app/ui/navigation/shell.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/catalog/presentation/home_page.dart';
import 'package:imei_hub/features/checkout/application/checkout_providers.dart';
import 'package:imei_hub/features/checkout/domain/unfinished_checkout.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../support/live.dart';

/// Pictures of the app stand in for uploaded ones: the last digit of an address names one.
const _pictures = [
  'images/welcome.jpg',
  'images/service-server.webp',
  'images/service-remote.webp',
  'images/service-imei.webp',
  'images/service-file.webp',
];

/// The tab in its frame, with the bar that lies over its end.
Widget homeInShell({int runningOrders = 0}) => ProviderScope(
  overrides: [
    mediaPicturesProvider.overrideWithValue(
      (path) => AssetImage('assets/${_pictures[int.parse(path.split('.').first.split('').last)]}'),
    ),
  ],
  child: Shell(pageOf: (tab) => tab == AppTab.home ? const HomePage() : const SizedBox(), runningOrders: runningOrders),
);

String media(int number) => '/store/v1/media/${'a' * 63}$number.webp';

Map<String, Object?> _exampleOf(String route) => contractRoute('GET', route).example! as Map<String, Object?>;

Map<String, Object?> label(String text, String color) => {'text': text, 'color': color};

Map<String, Object?> bannerJson(int id, String title, {String? link, int picture = 0}) => {
  'id': id,
  'title': title,
  'linkUrl': link,
  'imageUrl': media(picture),
  'width': 1536,
  'height': 1024,
};

/// A service as the lists of the shop give it.
Map<String, Object?> serviceJson(
  int id,
  String title, {
  String price = '43.3000',
  String type = 'server',
  String brand = '',
  int minutes = 5,
  int? picture,
}) => {
  'id': id,
  'slug': 'service-$id',
  'title': title,
  'summary': '',
  'brand': brand,
  'network': '',
  'country': '',
  'isFeatured': false,
  'type': type,
  'deliveryTime': '',
  'category': {'id': 1, 'slug': '1-tools', 'name': 'Tools'},
  'availability': 'in_stock',
  'deliveryMinutes': minutes,
  'etaText': '',
  'listedAt': '2026-10-01T09:00:00.000Z',
  'imageUrl': picture == null ? null : media(picture),
  'price': {
    'currency': 'USD',
    'fxRate': '1.00000000',
    'net': price,
    'tax': '0.0000',
    'gross': price,
    'taxRate': '0.0000',
    'taxCountry': null,
  },
};

Map<String, Object?> sectionJson(
  int id,
  String title, {
  List<Map<String, Object?>> services = const [],
  List<Map<String, Object?>> images = const [],
  Map<String, Object?>? label,
  String? subtitle,
  String? source,
  bool compact = false,
  bool highlighted = false,
}) => {
  'id': id,
  'title': title,
  'kind': images.isEmpty ? 'services' : 'images',
  'source': source,
  'category': null,
  'subtitle': subtitle,
  'label': label,
  'rowCount': images.isEmpty ? 1 : null,
  'cardSize': images.isEmpty ? (compact ? 'compact' : 'full') : null,
  'style': highlighted ? 'highlight' : 'plain',
  'services': services,
  'images': images,
  'voiceSearch': null,
};

/// The section about the bot, as the contract shows it.
Map<String, Object?> get voiceSectionJson => (_exampleOf('/store/v1/home-sections')['sections']! as List<Object?>)
    .cast<Map<String, Object?>>()
    .firstWhere((section) => section['kind'] == 'voice_search_bot');

final List<Map<String, Object?>> usualSections = [
  sectionJson(
    1,
    'Best sellers',
    source: 'popular',
    services: [
      serviceJson(11, 'Griffin-Unlocker Create New Account 12 Months', picture: 1),
      serviceJson(12, 'Pixel Utility Tool - [1 Year Activation]', price: '20.0000', brand: 'Google'),
      serviceJson(13, 'Samsung FRP Tool 26.1', price: '1.0000', brand: 'Samsung', minutes: 2880),
    ],
  ),
  sectionJson(
    2,
    '360 TOOL',
    source: 'newest',
    highlighted: true,
    compact: true,
    label: label('HOT', '#e11d48'),
    services: [
      serviceJson(21, '360 Tool Credits', price: '1.2500', picture: 4),
      serviceJson(22, '360 Tool 6 Months', price: '18.0000', minutes: 1),
      serviceJson(23, '360 Tool 12 Months', price: '30.0000'),
    ],
  ),
];

/// What the shop shows to everybody. [bannersFail] is the answer for the banners instead of [banners], and [names] are those the
/// staff gave the kinds of services.
void answerShop(
  FakeApi api, {
  List<Map<String, Object?>>? banners,
  List<Map<String, Object?>>? sections,
  ReplyWith? bannersFail,
  Map<String, String> names = const {},
}) {
  Map<String, Object?> type(String type, Map<String, Object?> label) => {
    'kind': 'type',
    'serviceType': type,
    'text': names[type],
    'href': null,
    'label': label,
  };
  api
    ..reply('GET', '/store/v1/config', {
      ..._exampleOf('/store/v1/config'),
      'nav': [
        type('imei', label('TOP', '#f59e0b')),
        type('server', label('NEW', '#e11d48')),
        type('remote', label('EXCLUSIVE', '#2563eb')),
      ],
      'topCategories': [
        {'categoryId': 1, 'title': null, 'label': label('NEW', '#a21616')},
        {'categoryId': 2, 'title': null, 'label': label('TOP', '#f59e0b')},
        {'categoryId': 3, 'title': 'OumseGsm ToolPro', 'label': label('HOT', '#e11d48')},
        {'categoryId': 4, 'title': null, 'label': null},
        {'categoryId': 5, 'title': null, 'label': label('EXCLUSIVE', '#2563eb')},
      ],
    })
    ..on(
      'GET',
      '/store/v1/home-banners',
      bannersFail ??
          (_) => FakeReply(200, {
            'banners':
                banners ??
                [
                  bannerJson(1, 'SamsTool Online, one month access', link: '/services?type=server'),
                  bannerJson(2, 'EFT Pro Tool, instant rent for 6 hours', picture: 1),
                  bannerJson(3, 'Unlock Tool, instant rent', link: '/services', picture: 2),
                ],
          }),
    )
    ..reply('GET', '/store/v1/categories', {
      'categories': [
        for (final (id, name, type) in [
          (1, 'Samsung Frp BY IMEI', 'imei'),
          (2, 'Apple GSX Services', 'imei'),
          (3, 'Oumse tools', 'server'),
          (4, 'Alien Tool', 'remote'),
          (5, 'Xiaomi unlock', 'imei'),
        ])
          {'id': id, 'slug': '$id-group', 'name': name, 'type': type, 'serviceCount': 12},
      ],
    })
    ..reply('GET', '/store/v1/home-sections', {'sections': sections ?? usualSections});
}

/// Everything of the shop gets the same answer: by default there is no connection.
void answerNothing(FakeApi api, {ReplyWith? answer}) {
  for (final route in ['config', 'home-banners', 'categories', 'home-sections']) {
    api.on('GET', '/store/v1/$route', answer ?? (_) => FakeReply.unreachable());
  }
}

Map<String, Object?> merchantOrder(int id, String service, {String status = 'processing', String type = 'imei'}) => {
  ...(_exampleOf('/client/dashboard')['latestOrders']! as List<Object?>).first! as Map<String, Object?>,
  'id': id,
  'status': status,
  'service': {'id': 5, 'name': service, 'type': type},
  'result': {'code': '', 'comment': null, 'fileId': null},
  'createdAt': status == 'pending' ? '2026-11-09T17:30:00.000Z' : '2026-11-09T14:45:00.000Z',
  'completedAt': null,
};

/// The orders the list gives for the statuses it is asked for, with how many there are. A status that only a newer API knows runs.
ReplyWith _ordersOf(List<Map<String, Object?>> orders) => (request) {
  const known = {'pending', 'processing', 'completed', 'rejected'};
  final asked = request.query['status'];
  final found = [
    for (final order in orders)
      if (asked == null || asked.contains(order['status']) || !known.contains(order['status'])) order,
  ];
  return FakeReply(200, found, {'x-total-count': '${found.length}'});
};

const _merchantWallet = {
  'balance': '1193.8500',
  'reserved': '0.0000',
  'creditLimit': '2000.0000',
  'available': '3193.8500',
};

/// The merchant of the design, with two orders on their way. [fails] is the answer for the wallet and the orders instead.
Future<void> signInMerchant(LiveScreen screen, {List<Map<String, Object?>>? orders, ReplyWith? fails}) async {
  final latest =
      orders ??
      [
        merchantOrder(2481, 'USA AT&T - iPhone / Generic - Unlock Service [Account2 Locked / IMEI2 Passcode Locked]'),
        merchantOrder(2482, 'Griffin-Unlocker Create New Account 12 Months', status: 'pending', type: 'server'),
        merchantOrder(2479, 'Vodafone UK iPhone Unlock', status: 'completed'),
      ];
  screen.api
    ..on('GET', '/client/wallet', fails ?? (_) => FakeReply(200, _merchantWallet))
    ..on(
      'GET',
      '/client/dashboard',
      fails ??
          (_) => FakeReply(200, {
            ..._exampleOf('/client/dashboard'),
            'wallet': _merchantWallet,
            'openOrders': latest.where((order) => const {'processing', 'pending'}.contains(order['status'])).length,
            'latestOrders': latest,
          }),
    )
    ..on('GET', '/client/orders', fails ?? _ordersOf(latest))
    ..reply('GET', '/client/notifications/unread-count', {'unread': 3})
    ..on('GET', '/client/services', (request) {
      final example =
          (contractRoute('GET', '/client/services').example! as List<Object?>).first! as Map<String, Object?>;
      return FakeReply(
        200,
        [
          for (final id in request.query['ids']!.expand((ids) => ids.split(',')))
            {...example, 'id': int.parse(id), 'price': '$id.5000'},
        ],
        {'x-total-count': '9'},
      );
    });
  await screen.signIn(AccountFamily.client, account: {'name': 'Zain Mobile Hub'});
}

Map<String, Object?> retailOrder(int id, String service, {String status = 'processing', String? token}) => {
  ...(contractRoute('GET', '/store/v1/me/orders').example! as List<Object?>).first! as Map<String, Object?>,
  'id': id,
  'status': status,
  'service': {'id': 7, 'name': service},
  'trackingToken': token,
  'createdAt': '2026-11-09T17:20:00.000Z',
  'completedAt': null,
};

const orderToken = 'Tq8Zr3LmV1xN7cHk2YwB5dFa9PsJ4uE6';
const checkoutToken = 'Ck3Vb7PwQ2sR9dLm5XzN8tGh4KfJ1yUa';

/// A customer with one order on its way. [wallet] replaces keys of the store balance.
Future<void> signInCustomer(
  LiveScreen screen, {
  List<Map<String, Object?>>? orders,
  Map<String, Object?> wallet = const {'enabled': true},
}) async {
  final latest =
      orders ??
      [
        retailOrder(4021, 'Vodafone UK iPhone Unlock', token: orderToken),
        retailOrder(4020, 'iCloud Clean / Lost Check', status: 'completed', token: 'done'),
      ];
  screen.api
    ..reply('GET', '/store/v1/me/wallet', {..._exampleOf('/store/v1/me/wallet'), ...wallet})
    ..on('GET', '/store/v1/me/orders', _ordersOf(latest))
    ..reply('GET', '/store/v1/me/notifications/unread-count', {'unread': 0});
  await screen.signIn(AccountFamily.store);
}

/// The session of a merchant is stored, but there is no connection to read the account.
Future<void> leaveAccountUnread(LiveScreen screen) async {
  screen.api.on('GET', '/client/auth/me', (_) => FakeReply.unreachable());
  screen.container.read(sessionControllerProvider);
  await screen.tester.pump();
  await screen.tester.runAsync(() async {
    await screen.app.storeSession(AccountFamily.client);
    await screen.container.read(sessionControllerProvider.notifier).restore();
  });
}

/// A checkout that was left before it was paid, which the shop still knows as open. [owner] is the account that opened it.
Future<void> leaveCheckout(LiveScreen screen, {int? owner}) => screen.tester.runAsync(() {
  screen.api.example('GET', '/store/v1/checkout-sessions/{token}');
  return screen.container
      .read(unfinishedCheckoutProvider.notifier)
      .keep(
        UnfinishedCheckout(
          token: checkoutToken,
          slug: 'icloud-check',
          quantity: 1,
          ownerId: owner,
          paymentStarted: false,
        ),
      );
});

Future<void> forgetCheckout(LiveScreen screen) =>
    screen.tester.runAsync(() => screen.container.read(unfinishedCheckoutProvider.notifier).forget(checkoutToken));

/// An answer that stays on its way.
Future<FakeReply> neverAnswers(SentRequest _) => Completer<FakeReply>().future;
