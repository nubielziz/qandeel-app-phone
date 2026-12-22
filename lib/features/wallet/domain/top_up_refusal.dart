import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:imei_hub/features/wallet/domain/refusal.dart';
import 'package:imei_hub/features/wallet/domain/top_up_amount.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';

/// What a person was doing with a top-up.
enum TopUpAction { create, receipt, cancel }

/// Whether the top-up changed since it was read (credited, closed, reviewed): it has to be read again.
bool hasMovedOn(Failure failure) =>
    failure is ApiFailure && (failure.code == ApiCodes.conflict || failure.code == ApiCodes.invalidTransition);

/// What a refused [action] says. [method] and [limits] give the numbers of a sentence about the amount.
List<Refusal> topUpRefusals(Failure failure, TopUpAction action, {PaymentMethod? method, TopUpLimits? limits}) {
  if (action == TopUpAction.create && failure.code == ApiCodes.conflict) {
    return const [Refusal('You already have three unpaid top-ups. Pay or cancel one first.')];
  }
  if (action != TopUpAction.create && hasMovedOn(failure)) {
    return const [Refusal('This top-up can no longer be changed.')];
  }
  if (failure.code == ApiCodes.walletFrozen) {
    return [Refusal('${failureText(failure)} A bank transfer still works.')];
  }
  return fieldRefusals(failure, {
    'amount': (problem) => AmountProblem.of(problem.code, method: method, limits: limits).sentence,
    'gatewayId': (problem) => switch (problem.code) {
      'required' => 'Choose a payment method.',
      'unavailable' => 'This payment method is not available. Choose another method.',
      _ => fieldText(problem),
    },
    'fileId': (problem) => switch (problem.code) {
      'required' => 'Upload your receipt first.',
      'invalid' => 'We could not use that receipt. Upload it again.',
      'taken' => 'This receipt was already sent for another top-up. Upload the receipt of this transfer.',
      _ => fieldText(problem),
    },
    'reference': (problem) => problem.code == 'taken'
        ? 'This reference was already used. Check the reference on your receipt.'
        : fieldText(problem),
  });
}
