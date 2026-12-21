import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/format/money_format.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';
import 'package:meta/meta.dart';

/// The smallest and largest amount of one top-up: the stricter of the method's limit and the wallet's. Null is no limit.
({Money? min, Money? max}) effectiveTopUpLimits(PaymentMethod? method, TopUpLimits? limits) {
  final smallest = [
    for (final amount in [method?.minAmount, limits?.minTopUp])
      if (amount != null && !amount.isZero) amount,
  ]..sort();
  final largest = [
    for (final amount in [method?.maxAmount, limits?.maxTopUp])
      if (amount != null && !amount.isZero) amount,
  ]..sort();
  return (min: smallest.lastOrNull, max: largest.firstOrNull);
}

/// What the fee takes from [amount] and what arrives, or null when the fee takes all of it. The top-up shows the final fee.
({Money fee, Money net})? topUpEstimate(Money amount, PaymentMethod method) {
  final fee = topUpFee(amount, percent: method.feePercent, fixed: method.feeFixed);
  return fee >= amount ? null : (fee: fee, net: amount - fee);
}

/// Why the API is sure to refuse an amount, with the number its sentence names.
@immutable
final class AmountProblem {
  const AmountProblem._(this.code, this.limit);

  /// The problem called [code] (the API's word for the field `amount`, or `amount_shape`) with this method and wallet.
  factory AmountProblem.of(String code, {PaymentMethod? method, TopUpLimits? limits}) =>
      AmountProblem._(code, switch (code) {
        'min' => effectiveTopUpLimits(method, limits).min,
        'max' => effectiveTopUpLimits(method, limits).max,
        'daily_amount' => limits?.amountLeftToday,
        'max_balance' => limits?.room,
        _ => null,
      });

  final String code;

  /// The smallest, the largest, what is left of 24 hours or the room left; null when unknown or when the code names none.
  final Money? limit;

  /// The sentence for the person. A limit that is not known is left out rather than guessed.
  String get sentence {
    final amount = limit == null ? null : formatMoney(limit!);
    return switch (code) {
      'min' => amount == null ? 'The amount is below the smallest top-up allowed.' : 'The smallest top-up is $amount.',
      'max' => amount == null ? 'The amount is above the largest top-up allowed.' : 'The largest top-up is $amount.',
      'fee' => 'The fee would use up the whole amount. Enter a larger amount.',
      'not_chargeable' =>
        'This payment method cannot charge this exact amount. Use fewer decimals or choose another method.',
      'daily_count' => issueText('daily_count'),
      'daily_amount' =>
        amount == null || limit!.isZero
            ? 'This would go over the amount you can add in 24 hours. Try a smaller amount or try again later.'
            : 'This would go over the limit for 24 hours. You can add up to $amount today.',
      'max_balance' => switch (limit) {
        null => 'This would take your balance over the most it can hold. Try a smaller amount.',
        Money(isZero: true) => 'Your wallet is full. Spend some of your balance first.',
        _ => 'This would take your balance over the most it can hold. You can add up to $amount more.',
      },
      'amount_shape' || 'format' || 'range' => issueText('amount_shape'),
      _ => issueText(code),
    };
  }
}

/// The first reason a top-up of [amount] would be refused, or null. The order is: no amount, no top-up left today, below the
/// smallest, above the largest, the fee, the room left (for what arrives), what is left of 24 hours (for what is paid).
AmountProblem? topUpAmountProblem(Money? amount, {required PaymentMethod? method, required TopUpLimits limits}) {
  AmountProblem problem(String code) => AmountProblem.of(code, method: method, limits: limits);
  if (amount == null) return problem('amount_shape');
  if (limits.topUpsLeftToday <= 0) return problem('daily_count');
  final (:min, :max) = effectiveTopUpLimits(method, limits);
  if (min != null && amount < min) return problem('min');
  if (max != null && amount > max) return problem('max');
  var arriving = amount;
  if (method != null) {
    final estimate = topUpEstimate(amount, method);
    if (estimate == null) return problem('fee');
    arriving = estimate.net;
  }
  if (arriving > limits.room) return problem('max_balance');
  if (amount > limits.amountLeftToday) return problem('daily_amount');
  return null;
}
