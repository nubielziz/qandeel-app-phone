import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/format/money_format.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:imei_hub/features/wallet/domain/receipt.dart';
import 'package:imei_hub/features/wallet/domain/refusal.dart';
import 'package:imei_hub/features/wallet/domain/top_up_amount.dart';
import 'package:meta/meta.dart';

/// How many of the merchant's invoices are open, paid and voided; null where the number was never read.
@immutable
final class InvoiceCounts {
  const InvoiceCounts({required this.open, required this.paid, required this.voided});

  final int? open;
  final int? paid;
  final int? voided;
}

/// The methods a receipt can name, for an invoice that names none: the manual ones.
List<PaymentMethod> receiptMethods(List<PaymentMethod> methods) => [
  for (final method in methods)
    if (method.kind == MethodKind.manual) method,
];

/// The API's code for a new invoice of [amount] that [method] is sure to refuse, `amount_shape` for no amount, or null.
String? invoiceAmountProblem(Money? amount, PaymentMethod method) {
  if (amount == null) return 'amount_shape';
  if (!method.minAmount.isZero && amount < method.minAmount) return 'min';
  if (!method.maxAmount.isZero && amount > method.maxAmount) return 'max';
  return null;
}

/// What a refused new invoice says. [method] gives the numbers of a sentence about the amount.
List<Refusal> invoiceCreateRefusals(Failure failure, {PaymentMethod? method}) {
  if (failure.code == ApiCodes.conflict) {
    return const [
      Refusal(
        'You already have five unpaid top-up invoices. Pay one of them first, or try again later: an unpaid one counts for '
        '24 hours.',
      ),
    ];
  }
  if (failure.code == ApiCodes.idempotencyKeyReused) {
    return const [
      Refusal(
        'Your last invoice was created after all, so nothing was created now. Open your invoices, and continue only if you '
        'want one more.',
      ),
    ];
  }
  if (failure.leavesDoubt) {
    return const [
      Refusal(
        'We could not confirm your invoice, so it may have been created. Open your invoices, or try again: the same one is '
        'never created twice.',
      ),
    ];
  }
  return fieldRefusals(failure, {
    'amount': (problem) => switch (problem.code) {
      'amount_shape' => 'Enter an amount above zero, with a dot for decimals and at most 4 decimals.',
      'min' when method != null && !method.minAmount.isZero =>
        'The minimum for this method is ${formatMoney(method.minAmount)}.',
      'max' when method != null && !method.maxAmount.isZero =>
        'The maximum for this method is ${formatMoney(method.maxAmount)}.',
      'deposit_limit' => 'This is above the limit of one payment for your account. Enter a smaller amount.',
      'not_chargeable' => AmountProblem.of(problem.code).sentence,
      _ => fieldText(problem),
    },
    'gatewayId': (problem) => problem.code == 'required' ? 'Choose a payment method.' : fieldText(problem),
  });
}

/// What a refused receipt of an invoice says.
List<Refusal> invoiceReceiptRefusals(Failure failure) {
  if (failure.code == ApiCodes.conflict) {
    return const [
      Refusal(
        'A receipt cannot be added now. This invoice is no longer open, was paid online, or already has a receipt '
        'waiting for review.',
      ),
    ];
  }
  return fieldRefusals(failure, {
    ...receiptWording,
    'gatewayId': (problem) => problem.code == 'required' ? 'Choose the payment method you used.' : fieldText(problem),
  });
}
