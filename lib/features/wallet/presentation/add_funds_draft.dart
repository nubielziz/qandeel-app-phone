import 'package:imei_hub/core/format/money_format.dart';
import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/invoices/domain/invoice_rules.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:imei_hub/features/wallet/domain/top_up_amount.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';
import 'package:meta/meta.dart';

/// What was typed so far, measured by the rules of the family that adds the funds.
@immutable
final class FundsDraft {
  const FundsDraft({required this.typed, required this.method, required this.wallet});

  final String typed;
  final PaymentMethod? method;

  /// What a customer's wallet allows; null for a merchant, whose invoice only follows the method.
  final TopUpLimits? wallet;

  /// The round amounts on offer. The first four that the method and the wallet take are shown.
  static const _round = [25, 50, 100, 250, 500, 1000, 2500, 5000];

  Money? get amount => Money.tryParseInput(typed, accountCurrency);

  /// The amount as it is typed: "$1,250.5".
  String get shown {
    final [whole, ...decimals] = typed.split('.');
    return ['\$${groupedDecimal(BigInt.parse(whole.isEmpty ? '0' : whole))}', ...decimals].join('.');
  }

  ({Money? min, Money? max}) get limits => effectiveTopUpLimits(method, wallet);

  /// The API's word for why [amount] is sure to be refused, or null.
  String? _problemOf(Money? amount) => switch ((wallet, method)) {
    (final wallet?, final method) => topUpAmountProblem(amount, method: method, limits: wallet)?.code,
    (null, final method?) => invoiceAmountProblem(amount, method),
    (null, null) => amount == null ? 'amount_shape' : null,
  };

  /// Whether the amount lies between the smallest and the largest one. What else is wrong is said after a try to send.
  bool get isInRange => !const {'amount_shape', 'min', 'max'}.contains(_problemOf(amount));

  List<Money> get quickAmounts => [
    for (final whole in _round)
      if (Money.fromUnits(whole * Money.scale, accountCurrency) case final amount when _problemOf(amount) == null)
        amount,
  ].take(4).toList();

  /// What the fee takes and what arrives, or null without a method.
  ({Money fee, Money net})? get estimate {
    const nothing = Money.zero(accountCurrency);
    final method = this.method;
    if (method == null) return null;
    final amount = this.amount;
    if (amount == null) return (fee: nothing, net: nothing);
    return topUpEstimate(amount, method) ??
        (fee: topUpFee(amount, percent: method.feePercent, fixed: method.feeFixed), net: nothing);
  }

  /// The words of the button while the amount is out of range.
  String get hint => switch (limits) {
    (:final min?, :final max?) => 'Enter an amount from ${short(min)} to ${short(max)}',
    (:final min?, max: null) => 'Enter an amount from ${short(min)}',
    (min: null, :final max?) => 'Enter an amount up to ${short(max)}',
    (min: null, max: null) => 'Enter an amount',
  };

  /// "$50" for a whole amount, for a button.
  static String short(Money amount) => formatMoney(amount, decimals: amount.units % Money.scale == 0 ? 0 : null);

  /// What is typed for one of [quickAmounts].
  static String typedFor(Money amount) => '${amount.units ~/ Money.scale}';

  /// [typed] after one more key, or the same when the key has no place: an amount has six digits and two decimals.
  static String after(String typed, String key) {
    final point = typed.indexOf('.');
    if (key == '.') return point < 0 ? '${typed.isEmpty ? '0' : typed}.' : typed;
    if (point < 0 ? typed.length >= maxWhole : typed.length - point > maxDecimals) return typed;
    return typed == '0' ? key : '$typed$key';
  }

  static const maxWhole = 6;
  static const maxDecimals = 2;
}
