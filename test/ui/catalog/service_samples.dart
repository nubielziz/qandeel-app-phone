import 'package:imei_hub/features/catalog/data/service_dto.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../support/live.dart';

const serviceRoute = '/store/v1/services/{slug}';

/// The service of the design's board, in dollars.
Map<String, dynamic> sampleService([Map<String, Object?> changes = const {}]) => {
  ...contractRoute('GET', serviceRoute).example! as Map<String, dynamic>,
  'id': 40,
  'slug': 'gsx-full',
  'title': 'Apple All iPhone / iPad / MacBook Full GSX Check - All GSX info & [MDM] Full Report By IMEI/SN',
  'summary': '',
  'brand': 'Apple',
  'category': {'id': 7, 'slug': '7-apple-gsx-services', 'name': 'Apple GSX Services'},
  'availability': 'on_request',
  'deliveryMinutes': 6,
  'etaText': '',
  'imageUrl': null,
  'price': samplePrice('0.6200'),
  'descriptionMd': '',
  'requirementsMd': '',
  'fields': [sampleField('imei', 'IMEI', 'imei'), sampleField('sn', 'IMEI/SN', 'serial', isRequired: false)],
  'faqs': <Object>[],
  ...changes,
};

Map<String, Object?> samplePrice(String net, {String tax = '0.0000', String? gross, String rate = '0.0000'}) => {
  'currency': 'USD',
  'fxRate': '1.00000000',
  'net': net,
  'tax': tax,
  'gross': gross ?? net,
  'taxRate': rate,
  'taxCountry': '',
};

Map<String, Object?> sampleField(
  String key,
  String label,
  String type, {
  bool isRequired = true,
  List<String> options = const [],
}) => {
  'key': key,
  'label': label,
  'fieldType': type,
  'options': options,
  'required': isRequired,
  'isMainInput': key == 'imei',
};

/// A row of the list with the other services of the category.
Map<String, Object?> sampleRow(int id, String title, String price) => {
  ...(contractRoute('GET', '/store/v1/services').example! as List).first as Map<String, dynamic>,
  'id': id,
  'slug': 'service-$id',
  'title': title,
  'summary': '',
  'category': {'id': 7, 'slug': '7-apple-gsx-services', 'name': 'Apple GSX Services'},
  'deliveryMinutes': 6,
  'imageUrl': null,
  'price': samplePrice(price),
};

/// The board's service as a card already knows it.
Service knownService([Map<String, Object?> changes = const {}]) =>
    ServiceDetailDto.fromJson(sampleService(changes)).toDomain().service;

/// The answers every state of the page needs. [detail] null = the service is not on sale.
void answerService(LiveScreen screen, {Map<String, dynamic>? detail, List<Map<String, Object?>>? others}) {
  final config = contractRoute('GET', '/store/v1/config').example! as Map<String, dynamic>;
  screen.api.reply('GET', '/store/v1/config', config);
  if (detail == null) {
    screen.api.problem('GET', serviceRoute, 404, 'NOT_FOUND');
  } else {
    screen.api.reply('GET', serviceRoute, detail);
  }
  final rows =
      others ??
      [
        sampleRow(40, 'The service of this page', '0.6200'),
        sampleRow(41, 'Apple All Model GSX Check - Sold by Full info + Case Check', '0.7000'),
        sampleRow(42, 'Apple All Model GSX - Case History - Picture Reply', '1.1000'),
        sampleRow(
          43,
          'Apple All Models GSX - Replacement + Repair + Case History (IMEI/SN) - Picture Replay',
          '1.2000',
        ),
      ];
  screen.api.reply('GET', '/store/v1/services', rows, headers: {'x-total-count': '${rows.length}'});
}

/// The merchant's own prices by service id; a service that is missing may not be bought.
void answerOwnPrices(LiveScreen screen, Map<int, String> prices) => screen.api.on('GET', '/client/services', (request) {
  final row = (contractRoute('GET', '/client/services').example! as List).first as Map<String, dynamic>;
  final asked = request.query['ids']!.single.split(',').map(int.parse);
  final rows = [
    for (final id in asked)
      if (prices[id] case final price?) {...row, 'id': id, 'price': price, 'currency': 'USD'},
  ];
  return FakeReply(200, rows, {'x-total-count': '${rows.length}'});
});

const ownPrices = {40: '0.4700', 41: '0.5100', 42: '0.9100', 43: '0.9500'};
