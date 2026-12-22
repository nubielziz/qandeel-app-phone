import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/invoices/data/invoice_dto.dart';
import 'package:imei_hub/features/invoices/domain/invoice.dart';
import 'package:imei_hub/features/invoices/domain/invoice_filter.dart';
import 'package:imei_hub/features/invoices/domain/invoice_rules.dart';
import 'package:imei_hub/features/wallet/data/payment_method_dto.dart';
import 'package:imei_hub/features/wallet/domain/refusal.dart';

import 'samples.dart';

InvoiceDetail _invoice({
  String status = 'open',
  List<String> payments = const [],
  String? paymentUrl,
  bool gateway = true,
}) =>
    InvoiceDetailDto.fromJson(detailJson(status: status, payments: payments, paymentUrl: paymentUrl, gateway: gateway))
        .toDomain();

final _method = PaymentMethodDto.fromJson(methodJson()).toDomain();

ApiFailure _fields(List<(String, String)> fields) => ApiFailure(
  status: 422,
  code: ApiCodes.validationFailed,
  fields: [for (final (field, code) in fields) FieldFailure(field: field, code: code)],
);

List<(String?, String)> _said(List<Refusal> refusals) => [
  for (final refusal in refusals) (refusal.field, refusal.text),
];

void main() {
  group('what can be done with an invoice', () {
    test('an open manual one takes a receipt and shows where to send the money', () {
      final invoice = _invoice();
      expect(invoice.canSendReceipt, isTrue);
      expect(invoice.receiptNeedsMethod, isFalse);
      expect(invoice.paymentPage, isNull);
      expect(invoice.instructionsToShow, startsWith('IBAN'));
    });

    test('a receipt that waits for review closes the form; a decided one does not', () {
      final waiting = _invoice(payments: ['rejected', 'pending']);
      expect(waiting.isAwaitingReview, isTrue);
      expect(waiting.canSendReceipt, isFalse);
      expect(_invoice(payments: ['rejected']).canSendReceipt, isTrue);
    });

    test('an invoice paid online is paid on its page, without a receipt', () {
      final online = _invoice(paymentUrl: 'https://pay.example.com/x');
      expect(online.paymentPage, Uri.parse('https://pay.example.com/x'));
      expect(online.canSendReceipt, isFalse);
      expect(online.instructionsToShow, isNull);
      final unsafe = _invoice(paymentUrl: 'javascript:alert(1)');
      expect(unsafe.paymentPage, isNull);
      expect(unsafe.canSendReceipt, isFalse);
    });

    test('a paid or voided one can be neither paid nor answered', () {
      for (final status in ['paid', 'void']) {
        final invoice = _invoice(status: status, paymentUrl: 'https://pay.example.com/x');
        expect((invoice.paymentPage, invoice.canSendReceipt, invoice.instructionsToShow), (null, false, null));
        expect(_invoice(status: status).canSendReceipt, isFalse);
      }
    });

    test('it can still be paid while it is open, online for a day: so long lives the page of a provider', () {
      final made = _invoice().invoice.createdAt;
      const page = 'https://pay.example.com/x';
      expect(_invoice().isPayable(made.add(const Duration(days: 6))), isTrue);
      expect(_invoice(paymentUrl: page).isPayable(made.add(const Duration(hours: 23))), isTrue);
      expect(_invoice(paymentUrl: page).isPayable(made.add(const Duration(hours: 24))), isFalse);
      for (final status in ['paid', 'void']) {
        expect(_invoice(status: status).isPayable(made), isFalse, reason: status);
      }
    });

    test('a receipt names the method only for an invoice without one', () {
      expect(_invoice(gateway: false).receiptNeedsMethod, isTrue);
      expect(_invoice(gateway: false, payments: ['pending']).receiptNeedsMethod, isFalse);
    });
  });

  test('a receipt can only name a manual method', () {
    final online = PaymentMethodDto.fromJson(methodJson({'id': 8, 'kind': 'automatic'})).toDomain();
    expect(receiptMethods([online, _method]), [_method]);
  });

  test('a new invoice is checked against the method, not against zero limits', () {
    Money usd(String amount) => Money.parse(amount, 'USD');
    expect(invoiceAmountProblem(null, _method), 'amount_shape');
    expect(invoiceAmountProblem(usd('49.9999'), _method), 'min');
    expect(invoiceAmountProblem(usd('5000.0001'), _method), 'max');
    expect(invoiceAmountProblem(usd('50'), _method), isNull);
    expect(invoiceAmountProblem(usd('5000'), _method), isNull);
    final open = PaymentMethodDto.fromJson(methodJson({'minAmount': '0.0000', 'maxAmount': '0.0000'})).toDomain();
    expect(invoiceAmountProblem(usd('0.0001'), open), isNull);
  });

  group('what a refusal says', () {
    test('of a new invoice', () {
      expect(_said(invoiceCreateRefusals(_fields([('amount', 'min')]), method: _method)), [
        ('amount', r'The minimum for this method is $50.00.'),
      ]);
      expect(invoiceCreateRefusals(_fields([('amount', 'max')]), method: _method).single.text, contains(r'$5,000.00'));
      expect(
        invoiceCreateRefusals(_fields([('amount', 'amount_shape')])).single.text,
        startsWith('Enter an amount above zero'),
      );
      expect(invoiceCreateRefusals(_fields([('amount', 'fee')])).single.text, contains('fee'));
      expect(
        invoiceCreateRefusals(_fields([('amount', 'deposit_limit')])).single.text,
        startsWith('This is above the limit of one payment'),
      );
      expect(
        invoiceCreateRefusals(_fields([('amount', 'not_chargeable')])).single.text,
        startsWith('This payment method cannot charge this exact amount.'),
      );
      expect(_said(invoiceCreateRefusals(_fields([('gatewayId', 'required')]))), [
        ('gatewayId', 'Choose a payment method.'),
      ]);
      expect(
        invoiceCreateRefusals(_fields([('gatewayId', 'unavailable')])).single.text,
        'This is not available right now.',
      );
      final conflict = invoiceCreateRefusals(const ApiFailure(status: 409, code: ApiCodes.conflict)).single;
      expect(conflict.field, isNull);
      expect(
        conflict.text,
        'You already have five unpaid top-up invoices. Pay one of them first, or try again later: an unpaid one counts for '
        '24 hours.',
      );
      expect(
        invoiceCreateRefusals(const ApiFailure(status: 409, code: ApiCodes.idempotencyKeyReused)).single.text,
        startsWith('Your last invoice was created after all, so nothing was created now.'),
      );
      expect(
        invoiceCreateRefusals(const NetworkFailure()).single.text,
        startsWith('We could not confirm your invoice'),
      );
      expect(
        invoiceCreateRefusals(const ApiFailure(status: 503, code: ApiCodes.maintenance)).single.text,
        startsWith('We are doing scheduled maintenance.'),
      );
    });

    test('of a receipt', () {
      expect(_said(invoiceReceiptRefusals(_fields([('fileId', 'required'), ('gatewayId', 'required')]))), [
        ('fileId', 'Upload your receipt first.'),
        ('gatewayId', 'Choose the payment method you used.'),
      ]);
      expect(_said(invoiceReceiptRefusals(_fields([('fileId', 'invalid'), ('reference', 'taken')]))), [
        ('fileId', 'We could not use that receipt. Upload it again.'),
        ('reference', 'This reference was already used. Check the reference on your receipt.'),
      ]);
      expect(
        invoiceReceiptRefusals(const ApiFailure(status: 409, code: ApiCodes.conflict)).single.text,
        startsWith('A receipt cannot be added now.'),
      );
    });
  });

  test('the kind statement is not offered and not sent', () {
    expect(const InvoiceFilter(kind: InvoiceKind.statement).filters['kind'], isNull);
    expect(const InvoiceFilter(kind: InvoiceKind.manual).filters['kind'], 'manual');
  });
}
