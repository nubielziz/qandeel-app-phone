import 'dart:typed_data';

import 'package:imei_hub/core/files/file_types.dart';

import '../../support/contract.dart';

/// The invoice of the design's board, on the shape of the contract's example.
const instructions = 'InstaPay: shop@instapay\nName: Demo Shop\nNote: Invoice 1042';

Map<String, Object?> _example(String method, String path) =>
    (contractRoute(method, path).example! as Map).cast<String, Object?>();

Map<String, Object?> get _bank =>
    ((contractRoute('GET', '/client/payment-methods').example! as List).single as Map).cast<String, Object?>();

Map<String, Object?> get bankTransfer => _bank;

Map<String, Object?> get instaPay => {
  ..._bank,
  'id': 5,
  'code': 'instapay',
  'name': 'InstaPay',
  'preset': 'instapay',
  'instructions': instructions,
};

Map<String, Object?> get card => {
  ..._bank,
  'id': 6,
  'code': 'card',
  'name': 'Card',
  'kind': 'automatic',
  'methodType': 'card',
};

/// An open top-up of 50 dollars through InstaPay, changed by [invoice].
Map<String, Object?> invoiceDetail({
  Map<String, Object?> invoice = const {},
  List<Map<String, Object?>> payments = const [],
  String? instructions = instructions,
}) => {
  'invoice': {
    ...(_example('GET', '/client/invoices/{id}')['invoice']! as Map).cast<String, Object?>(),
    'id': 1042,
    'number': '1042',
    'amount': '50.0000',
    'netAmount': '50.0000',
    'total': '50.0000',
    'gateway': {'id': 5, 'name': 'InstaPay'},
    'dueAt': null,
    ...invoice,
  },
  'payments': payments,
  'instructions': ?instructions,
};

/// The same amount through a page of a payment provider.
Map<String, Object?> onlineInvoice() => {
  ...invoiceDetail(
    invoice: {
      'gateway': {'id': card['id'], 'name': card['name']},
      'dueAt': '2026-11-23T10:00:00.000Z',
    },
    instructions: null,
  ),
  'paymentUrl': 'https://pay.example/checkout/1042',
};

Map<String, Object?> payment({String status = 'pending', String reference = '', int? receipt}) => {
  ..._example('POST', '/client/invoices/{id}/receipt'),
  'amount': '50.0000',
  'status': status,
  'reference': reference,
  'receiptFileId': receipt,
};

final receiptFile = UploadFile(name: 'receipt.pdf', mimeType: 'application/pdf', bytes: Uint8List(1000));
final notesFile = UploadFile(name: 'notes.txt', mimeType: 'text/plain', bytes: Uint8List(1000));

/// The answer of an upload of [receiptFile].
Map<String, Object?> get storedReceipt => {
  ..._example('POST', '/client/files'),
  'filename': receiptFile.name,
  'size': receiptFile.size,
  'mime': receiptFile.mimeType,
};
