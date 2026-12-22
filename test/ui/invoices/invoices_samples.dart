import 'dart:math' as math;

import 'package:imei_hub/core/session/account_family.dart';

import '../../support/fake_api.dart';
import '../../unit/features/invoices/samples.dart';
import '../support/live.dart';

/// The invoices of the design, and one that staff wrote without a payment method.
final designInvoices = [
  _invoice(1042, 'open', '50.0000', '2026-11-09T15:20:00.000Z', _method(1, 'InstaPay')),
  _invoice(1041, 'paid', '250.0000', '2026-11-08T12:00:00.000Z', _method(3, 'Binance Pay')),
  _invoice(1037, 'paid', '500.0000', '2026-10-28T10:00:00.000Z', _method(5, 'DaftarCash')),
  _invoice(1033, 'paid', '1300.0000', '2026-10-20T10:00:00.000Z', _method(4, 'NOWPayments')),
  _invoice(1029, 'void', '25.0000', '2026-10-04T10:00:00.000Z', _method(2, 'Vodafone Cash')),
  {..._invoice(1021, 'paid', '80.0000', '2026-09-30T10:00:00.000Z', null), 'kind': 'manual'},
];

Map<String, Object?> _method(int id, String name) => {'id': id, 'name': name};

Map<String, Object?> _invoice(int number, String status, String total, String at, Map<String, Object?>? gateway) =>
    invoiceJson({
      'id': number,
      'number': '$number',
      'status': status,
      'amount': total,
      'netAmount': total,
      'total': total,
      'createdAt': at,
      'gateway': gateway,
    });

final _methods = [
  for (final (id, name, preset) in const [
    (1, 'InstaPay', 'instapay'),
    (2, 'Vodafone Cash', 'vodafone_cash'),
    (3, 'Binance Pay', 'binance_pay'),
    (4, 'NOWPayments', 'nowpayments'),
    (5, 'DaftarCash', 'daftar_cash'),
  ])
    methodJson({'id': id, 'code': preset, 'name': name, 'preset': preset}),
];

/// Answers the list as the API does: by state and by page.
FakeReply listReply(SentRequest request, List<Map<String, Object?>> invoices) {
  final status = request.query['status']?.single;
  final found = [
    for (final invoice in invoices)
      if (status == null || invoice['status'] == status) invoice,
  ];
  final start = math.min(int.parse(request.query['_start']?.single ?? '0'), found.length);
  final end = math.min(int.parse(request.query['_end']?.single ?? '${found.length}'), found.length);
  return FakeReply(200, found.sublist(start, end), {'x-total-count': '${found.length}'});
}

/// A signed-in merchant with these invoices.
Future<void> merchantWithInvoices(LiveScreen screen, List<Map<String, Object?>> invoices) async {
  screen.api
    ..example('GET', '/store/v1/config')
    ..reply('GET', methodsRoute, _methods)
    ..on('GET', invoicesRoute, (request) => listReply(request, invoices));
  await screen.signIn(AccountFamily.client);
}
