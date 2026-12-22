import 'package:imei_hub/core/session/account_family.dart';

import '../../support/contract.dart';
import '../support/live.dart';

const orderRoute = '/client/orders/{id}';
const trackedRoute = '/store/v1/orders/{token}';
const token = 'aB3dE5fG7hJ9kL1mN3pQ5r';

typedef JsonMap = Map<String, Object?>;

/// A moment [minutes] before the pictures are taken.
String ago(int minutes) => testNow.subtract(Duration(minutes: minutes)).toIso8601String();

JsonMap _event(int id, String type, int minutes, [String message = '']) => {
  'id': id,
  'type': type,
  'message': message,
  'createdAt': ago(minutes),
};

/// The order of the board Order: it is being processed.
JsonMap runningOrder([JsonMap changes = const {}]) => {
  ...contractRoute('GET', orderRoute).example! as JsonMap,
  'id': 2481,
  'status': 'processing',
  'imei': '353247104467808',
  'unitPrice': '9.8000',
  'totalPrice': '9.8000',
  'service': {
    'id': 5,
    'name': 'USA AT&T - iPhone / Generic - Unlock Service [Account2 Locked / IMEI2 Passcode Locked]',
    'type': 'imei',
  },
  'result': {'code': null, 'comment': null, 'fileId': null},
  'cancelBlocked': 'already_sent',
  'verifyBlocked': 'not_completed',
  'createdAt': ago(9),
  'completedAt': null,
  'answers': [
    {'key': 'imei', 'label': 'IMEI', 'value': '353247104467808'},
  ],
  'events': [
    _event(1, 'created', 9, 'Order received via Portal'),
    _event(2, 'hold', 9),
    _event(3, 'dispatch', 8),
    _event(4, 'accepted', 7),
  ],
  ...changes,
};

const report =
    'Model: iPhone 13 128GB\nIMEI: 356938035643809\nCarrier: AT&T USA\nSIM lock: Unlocked\n'
    'Find My iPhone: Off\nMDM lock: Off\nWarranty: Expired';

/// The order of the board Result.
JsonMap finishedOrder([JsonMap changes = const {}]) => runningOrder({
  'id': 2483,
  'status': 'completed',
  'imei': '356938035643809',
  'service': {
    'id': 5,
    'name': 'Apple All iPhone / iPad / MacBook Full GSX Check - All GSX info & [MDM] Full Report By IMEI/SN',
    'type': 'imei',
  },
  'result': {'code': report, 'comment': null, 'fileId': null},
  'cancelBlocked': 'closed',
  'canVerify': true,
  'verifyBlocked': null,
  'createdAt': ago(9),
  'completedAt': ago(5),
  'answers': [
    {'key': 'imei', 'label': 'IMEI', 'value': '356938035643809'},
  ],
  'events': [_event(1, 'created', 9), _event(2, 'hold', 9), _event(3, 'completed', 5)],
  ...changes,
});

/// The order of the board Rejected.
JsonMap rejectedOrder([JsonMap changes = const {}]) => runningOrder({
  'id': 2478,
  'status': 'rejected',
  'imei': '352099001761481',
  'unitPrice': '20.5500',
  'totalPrice': '20.5500',
  'service': {
    'id': 5,
    'name': 'Samsung FRP Worldwide (VIP) - IMEI/SN Service / Android 11-14 / High Models',
    'type': 'imei',
  },
  'result': {'code': null, 'comment': 'This device is not supported by the service.', 'fileId': null},
  'cancelBlocked': 'closed',
  'createdAt': ago(1440),
  'answers': [
    {'key': 'imei', 'label': 'IMEI', 'value': '352099001761481'},
  ],
  'events': [_event(1, 'created', 1440), _event(2, 'rejected', 1422), _event(3, 'release', 1422)],
  ...changes,
});

JsonMap _entry(String type, int minutes) => {'type': type, 'message': type, 'createdAt': ago(minutes)};

/// What a tracking token opens, while the order is processed.
JsonMap trackedOrder([JsonMap changes = const {}]) => {
  ...contractRoute('GET', trackedRoute).example! as JsonMap,
  'status': 'processing',
  'service': {'name': 'iCloud Clean / Lost Check', 'type': 'imei', 'deliveryTime': '10 minutes'},
  'placedAt': ago(4),
  'completedAt': null,
  'result': null,
  'timeline': [_entry('created', 4), _entry('paid', 4), _entry('accepted', 2)],
  ...changes,
};

JsonMap finishedTracked([JsonMap changes = const {}]) => trackedOrder({
  'status': 'completed',
  'completedAt': ago(1),
  'result': {
    'code': 'Status: Clean. Carrier: unlocked. Not on the GSMA blacklist.',
    'comment': 'Keep this report with your receipt.',
  },
  'timeline': [_entry('created', 4), _entry('paid', 4), _entry('completed', 1)],
  ...changes,
});

JsonMap rejectedTracked([JsonMap changes = const {}]) => trackedOrder({
  'status': 'rejected',
  'timeline': [_entry('created', 40), _entry('paid', 40), _entry('rejected', 10), _entry('refund', 9)],
  ...changes,
});

/// Signs in a merchant whose order this is.
Future<void> givesOrder(LiveScreen screen, JsonMap order) async {
  screen.api
    ..example('GET', '/store/v1/config')
    ..reply('GET', orderRoute, order);
  await screen.signIn(AccountFamily.client);
}

/// Answers a visitor with this order.
Future<void> givesTracked(LiveScreen screen, JsonMap order) async => screen.api.reply('GET', trackedRoute, order);
