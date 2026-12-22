import '../../../support/contract.dart';

const invoicesRoute = '/client/invoices';
const invoiceRoute = '/client/invoices/{id}';
const receiptRoute = '/client/invoices/{id}/receipt';
const methodsRoute = '/client/payment-methods';

Map<String, dynamic> _detail() => contractRoute('GET', invoiceRoute).example! as Map<String, dynamic>;

/// The contract's open invoice 312.
Map<String, Object?> invoiceJson([Map<String, Object?> changes = const {}]) => {
  ..._detail()['invoice'] as Map<String, dynamic>,
  ...changes,
};

/// An invoice with its payments; [payments] is the state of each.
Map<String, Object?> detailJson({
  String status = 'open',
  List<String> payments = const [],
  String? paymentUrl,
  bool gateway = true,
}) {
  final example = _detail();
  return {
    'invoice': invoiceJson({'status': status, if (!gateway) 'gateway': null}),
    'payments': [
      for (final (index, state) in payments.indexed)
        {...(example['payments'] as List<dynamic>).first as Map<String, dynamic>, 'id': 8801 + index, 'status': state},
    ],
    'instructions': example['instructions'],
    'paymentUrl': ?paymentUrl,
  };
}

/// The answer of a new invoice.
Map<String, Object?> createdJson({String? paymentUrl}) => {'invoice': invoiceJson(), 'paymentUrl': ?paymentUrl};

/// The contract's payment method: a bank transfer from 50 to 5000.
Map<String, Object?> methodJson([Map<String, Object?> changes = const {}]) => {
  ...(contractRoute('GET', methodsRoute).example! as List<dynamic>).first as Map<String, dynamic>,
  ...changes,
};
