import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/features/wallet/data/payment_method_dto.dart';
import 'package:imei_hub/features/wallet/data/top_up_dto.dart';
import 'package:imei_hub/features/wallet/domain/top_up.dart';
import 'package:imei_hub/features/wallet/domain/top_up_refusal.dart';

import 'samples.dart';

TopUp _topUp({String status = 'awaiting_payment', String kind = 'manual', Map<String, Object?> changes = const {}}) =>
    TopUpDto.fromJson(topUpJson(status: status, kind: kind, changes: changes)).toDomain();

List<(String?, String)> _refused(Failure failure, TopUpAction action) => [
  for (final refusal in topUpRefusals(failure, action)) (refusal.field, refusal.text),
];

ApiFailure _fields(List<(String, String)> fields) => ApiFailure(
  status: 422,
  code: ApiCodes.validationFailed,
  fields: [for (final (field, code) in fields) FieldFailure(field: field, code: code)],
);

(String?, String) _one(String field, String code) => _refused(_fields([(field, code)]), TopUpAction.create).single;

void main() {
  group('what can be done with a top-up', () {
    test('a receipt or a cancellation for a manual one that waits and has none', () {
      expect(_topUp().awaitsReceipt, isTrue);
      expect(_topUp(changes: {'receiptUploaded': true}).awaitsReceipt, isFalse);
      expect(_topUp(kind: 'automatic').awaitsReceipt, isFalse);
      for (final status in ['in_review', 'credited', 'rejected', 'cancelled', 'new_word']) {
        expect(_topUp(status: status).awaitsReceipt, isFalse, reason: status);
      }
    });

    test('the transfer details only while a receipt is possible', () {
      expect(_topUp().instructionsToShow, isNotNull);
      expect(_topUp(status: 'in_review').instructionsToShow, isNull);
      expect(_topUp(changes: {'receiptUploaded': true}).instructionsToShow, isNull);
    });

    test('paying on for an online one that waits, at a web address only', () {
      TopUp online(String url, {String status = 'awaiting_payment', String kind = 'automatic'}) =>
          _topUp(status: status, kind: kind, changes: {'paymentUrl': url});

      expect(online('https://pay.example.com/a').paymentPage, Uri.parse('https://pay.example.com/a'));
      for (final url in ['javascript:alert(1)', 'data:text/html,x', 'not a url']) {
        expect(online(url).paymentPage, isNull, reason: url);
      }
      expect(online('https://pay.example.com/a', status: 'credited').paymentPage, isNull);
      expect(online('https://pay.example.com/a', kind: 'manual').paymentPage, isNull);
      expect(_topUp(kind: 'automatic').paymentPage, isNull);
    });

    test('it can still be paid while it waits, online for a day: so long lives the page of a provider', () {
      final made = _topUp().createdAt;
      expect(_topUp().isPayable(made.add(const Duration(days: 6))), isTrue);
      expect(_topUp(kind: 'automatic').isPayable(made.add(const Duration(hours: 23))), isTrue);
      expect(_topUp(kind: 'automatic').isPayable(made.add(const Duration(hours: 24))), isFalse);
      for (final status in ['in_review', 'credited', 'rejected', 'cancelled', 'new_word']) {
        expect(_topUp(status: status).isPayable(made), isFalse, reason: status);
      }
    });
  });

  group('what a refusal says', () {
    test('a refused amount names the limit of the method or the wallet', () {
      final method = PaymentMethodDto.fromJson(methodJson({'minAmount': '10.0000'})).toDomain();
      final refusal = topUpRefusals(_fields([('amount', 'min')]), TopUpAction.create, method: method).single;
      expect(refusal.field, 'amount');
      expect(refusal.text, r'The smallest top-up is $10.00.');
    });

    test('each input has its own sentence', () {
      expect(_one('amount', 'daily_count').$2, startsWith('You have reached the number of top-ups'));
      expect(_one('gatewayId', 'unavailable'), (
        'gatewayId',
        'This payment method is not available. Choose another method.',
      ));
      expect(_one('gatewayId', 'required'), ('gatewayId', 'Choose a payment method.'));
      expect(_one('fileId', 'invalid'), ('fileId', 'We could not use that receipt. Upload it again.'));
      expect(_one('fileId', 'required'), ('fileId', 'Upload your receipt first.'));
      expect(_one('fileId', 'taken'), (
        'fileId',
        'This receipt was already sent for another payment. Upload the receipt of this transfer.',
      ));
      expect(_one('reference', 'taken'), (
        'reference',
        'This reference was already used. Check the reference on your receipt.',
      ));
      expect(_one('reference', 'too_long'), ('reference', 'This value is too long.'));
      expect(_one('reference', 'invalid').$2, 'Use only English letters and numbers, as on your receipt.');
    });

    test('a new top-up without an answer may exist, also when only the words of a receipt fit less', () {
      expect(
        _refused(const NetworkFailure(), TopUpAction.create).single.$2,
        startsWith('We could not confirm your top-up'),
      );
      expect(
        _refused(const NetworkFailure(), TopUpAction.receipt).single.$2,
        startsWith('Could not reach the server.'),
      );
      expect(
        _refused(const ApiFailure(status: 502, code: ApiCodes.gatewayError), TopUpAction.create).single.$2,
        startsWith('The payment provider did not respond.'),
      );
    });

    test('every refused input has its refusal, the first problem of each', () {
      final failure = _fields([('gatewayId', 'required'), ('amount', 'fee'), ('amount', 'max')]);
      expect(_refused(failure, TopUpAction.create).map((refusal) => refusal.$1), ['gatewayId', 'amount']);
    });

    test('a field the form does not have gives the general sentence', () {
      expect(_one('something', 'invalid'), (null, 'Some fields need your attention.'));
    });

    test('a conflict of a new top-up is the limit of unpaid ones, later one it is a top-up that moved on', () {
      const conflict = ApiFailure(status: 409, code: ApiCodes.conflict);
      expect(_refused(conflict, TopUpAction.create).single.$2, startsWith('You already have three unpaid top-ups.'));
      for (final action in [TopUpAction.receipt, TopUpAction.cancel]) {
        expect(_refused(conflict, action).single.$2, 'This top-up can no longer be changed.');
        expect(
          _refused(const ApiFailure(status: 409, code: ApiCodes.invalidTransition), action).single.$2,
          'This top-up can no longer be changed.',
        );
      }
    });

    test('a hold says that a bank transfer still works', () {
      const frozen = ApiFailure(status: 409, code: ApiCodes.walletFrozen);
      expect(_refused(frozen, TopUpAction.create).single.$2, endsWith('A bank transfer still works.'));
    });

    test('other refusals are said by their code, a limit with its wait', () {
      String text(String code, {int status = 409, Duration? wait}) =>
          _refused(ApiFailure(status: status, code: code, retryAfter: wait), TopUpAction.create).single.$2;

      expect(text(ApiCodes.walletDisabled), 'The store balance cannot be used right now.');
      expect(text(ApiCodes.gatewayError, status: 502), startsWith('The payment provider did not respond.'));
      expect(
        text(ApiCodes.rateLimited, status: 429, wait: const Duration(seconds: 42)),
        endsWith('Try again in 42 s.'),
      );
      expect(_refused(const NetworkFailure(), TopUpAction.cancel).single.$2, startsWith('Could not reach the server.'));
    });
  });
}
