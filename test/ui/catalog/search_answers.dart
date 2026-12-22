import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../support/live.dart';

const searchRoute = '/store/v1/search';
const suggestRoute = '/store/v1/search/suggest';
const listRoute = '/store/v1/services';
const typedImei = '356938035643809';

/// One service of a list or of a search, made of the contract's example.
Map<String, Object?> serviceJson(
  int id,
  String title,
  String price, {
  int minutes = 5,
  String brand = '',
  String network = '',
  String type = 'server',
  bool picture = false,
}) {
  final example = (contractRoute('GET', listRoute).example! as List<Object?>).first! as Map<String, Object?>;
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
    if (!picture) 'imageUrl': null,
    'price': {...example['price']! as Map<String, Object?>, 'currency': 'USD', 'net': price, 'gross': price},
  };
}

/// The services of the design's board.
final List<Map<String, Object?>> griffins = [
  serviceJson(1, 'Griffin-Unlocker Create New Account 12 Months', '43.3000', picture: true),
  serviceJson(2, 'Griffin-Unlocker Create New Account 6 Months', '33.7000', picture: true),
  serviceJson(3, 'Griffin-Unlocker Create New Account 3 Months', '24.3000', picture: true),
  serviceJson(
    4,
    'Griffin-Unlocker Tool Create New 1 Year Account With Premium Pack [NEW USER]',
    '92.2000',
    picture: true,
  ),
];

final List<Map<String, Object?>> imeiServices = [
  serviceJson(
    11,
    'Apple All iPhone / iPad / MacBook Full GSX Check - All GSX info & [MDM] Full Report By IMEI/SN',
    '0.4700',
    minutes: 6,
    brand: 'Apple',
    type: 'imei',
  ),
  serviceJson(
    12,
    'USA AT&T - iPhone / Generic - Unlock Service [Account2 Locked / IMEI2 Passcode Locked]',
    '9.8000',
    minutes: 2880,
    network: 'AT&T',
    type: 'imei',
  ),
  serviceJson(
    13,
    'Samsung FRP Worldwide (VIP) - IMEI/SN Service / Android 11-14 / High Models',
    '20.5500',
    minutes: 1440,
    brand: 'Samsung',
    type: 'imei',
  ),
];

/// The answer of a search: [hits] of [total], changed by [patch].
Map<String, Object?> found(
  List<Map<String, Object?>> hits, {
  int? total,
  int page = 1,
  Map<String, Object?> patch = const {},
}) => {
  ...contractRoute('GET', searchRoute).example! as Map<String, Object?>,
  'q': 'griffin',
  'hits': hits,
  'total': total ?? hits.length,
  'page': page,
  ...patch,
};

Map<String, Object?> suggestedJson(int id, String title, String highlight, String price, {String brand = ''}) {
  final answer = contractRoute('GET', suggestRoute).example! as Map<String, Object?>;
  final example = (answer['services']! as List<Object?>).first! as Map<String, Object?>;
  return {
    ...example,
    'id': id,
    'slug': 'service-$id',
    'title': title,
    'titleHighlight': highlight,
    'brand': brand,
    'price': {'currency': 'USD', 'net': price, 'gross': price},
  };
}

/// What the shop offers for an empty field, for "samsung fr" and for any other text.
FakeReply suggestions(SentRequest request) {
  final example = contractRoute('GET', suggestRoute).example! as Map<String, Object?>;
  final text = request.query['q']!.single;
  final nothing = {
    ...example,
    'q': text,
    'ghost': null,
    'completions': <Object?>[],
    'services': <Object?>[],
    'filters': <Object?>[],
  };
  return FakeReply(200, switch (text) {
    '' => {
      ...nothing,
      'popular': ['icloud', 'at&t unlock', 'pixel utility', 'alien tool'],
    },
    'samsung fr' => {
      ...example,
      'didYouMean': 'samsung frame',
      'services': [
        suggestedJson(
          21,
          'Samsung FRP Worldwide (VIP) - IMEI/SN Service / Android 11-14 / High Models',
          '<mark>Samsung</mark> <mark>FR</mark>P Worldwide (VIP) - IMEI/SN Service / Android 11-14 / High Models',
          '20.5500',
          brand: 'Samsung',
        ),
        {
          ...suggestedJson(22, 'Samsung FRP Bypass', '<mark>Samsung</mark> <mark>FR</mark>P Bypass', '5.0000'),
          'availability': 'in_stock',
        },
      ],
      'filters': [
        {'kind': 'brand', 'value': 'Samsung', 'label': 'Brand: Samsung', 'count': 12},
        {'kind': 'category', 'value': '7', 'label': 'Samsung Services', 'count': 3},
      ],
    },
    _ => nothing,
  });
}

/// Prepares a shop where nobody is signed in and every search finds the services of the board.
Future<void> openShop(LiveScreen screen, {List<String> recent = const []}) async {
  screen.api
    ..example('GET', '/store/v1/config')
    ..on('GET', suggestRoute, suggestions);
  if (recent.isNotEmpty) await screen.app.jsonStore.write('preference.recentSearches', recent);
}
