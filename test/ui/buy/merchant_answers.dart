import 'package:imei_hub/app/ui/device/phone_settings.dart';
import 'package:imei_hub/core/session/account_family.dart';

import '../../support/contract.dart';
import '../../support/fake_api.dart';
import '../support/live.dart';

const serviceId = 42;
const placedId = 2483;
const imei = '356938035643809';
const serviceName = 'Apple All iPhone / iPad / MacBook Full GSX Check - All GSX info & [MDM] Full Report By IMEI/SN';

const serviceRoute = '/client/services/{id}';
const walletRoute = '/client/wallet';
const ordersRoute = '/client/orders';
const orderRoute = '/client/orders/{id}';

Map<String, Object?> field(
  String key,
  String label, {
  String type = 'text',
  bool required = true,
  bool main = false,
  List<String> options = const [],
}) => {
  'key': key,
  'label': label,
  'fieldType': type,
  'required': required,
  'options': options,
  'regex': '',
  'isMainInput': main,
};

final imeiField = field('imei', 'IMEI', type: 'imei', main: true);

/// The service of the design, changed by [changes].
Map<String, Object?> serviceAnswer({
  List<Map<String, Object?>>? fields,
  String price = '0.4700',
  Map<String, Object?> changes = const {},
}) => {
  ...contractRoute('GET', serviceRoute).example! as Map<String, dynamic>,
  'id': serviceId,
  'name': serviceName,
  'category': {'id': 9, 'name': 'Apple GSX Services'},
  'price': price,
  'deliveryTime': '6 min',
  'slaMinutes': 6,
  'fields': fields ?? [imeiField, field('sn', 'IMEI/SN', required: false)],
  'options': const <Object?>[],
  ...changes,
};

Map<String, Object?> walletAnswer([String available = '3193.8500']) => {
  'balance': available,
  'reserved': '0.0000',
  'creditLimit': '0.0000',
  'available': available,
};

/// An order of the design's service as the merchant's order page answers it.
Map<String, Object?> orderAnswer({
  String status = 'processing',
  List<String> events = const [],
  Map<String, Object?> changes = const {},
}) => {
  ...contractRoute('GET', orderRoute).example! as Map<String, dynamic>,
  'id': placedId,
  'status': status,
  'imei': imei,
  'service': {'id': serviceId, 'name': serviceName, 'type': 'imei'},
  'createdAt': '2026-11-09T10:41:00.000Z',
  'completedAt': null,
  'cancelBlocked': null,
  'verifyBlocked': null,
  'events': [
    for (final (index, type) in ['created', 'hold', ...events].indexed)
      {'id': index + 1, 'type': type, 'message': type, 'createdAt': '2026-11-09T10:${41 + index}:00.000Z'},
  ],
  ...changes,
};

FakeReply placedAnswer(SentRequest _) => FakeReply(201, {
  'orders': [
    {...orderAnswer(status: 'pending')}..removeWhere((key, _) => key == 'events' || key == 'answers'),
  ],
});

/// A signed-in merchant in front of the service of the design, of [service], or of what [read] answers.
Future<void> merchantWith(
  LiveScreen screen, {
  Map<String, Object?>? service,
  ReplyWith? read,
  String available = '3193.8500',
}) async {
  screen.api
    ..example('GET', '/store/v1/config')
    ..reply('GET', walletRoute, walletAnswer(available))
    ..on('GET', serviceRoute, read ?? (_) => FakeReply(200, service ?? serviceAnswer()));
  await screen.signIn(AccountFamily.client);
}

/// The same, with the setting that asks for the fingerprint before a payment.
Future<void> carefulMerchant(LiveScreen screen) async {
  await merchantWith(screen);
  screen.container.listen(phoneSettingsProvider, (_, _) {});
  screen.container.read(phoneSettingsProvider.notifier).change((settings) => settings.copyWith(confirmPayments: true));
}
