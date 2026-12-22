import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/decimal_value.dart';
import 'package:imei_hub/core/money/money.dart';

part 'payment_method.freezed.dart';

/// Whether staff review a receipt, or the gateway confirms the payment itself.
enum MethodKind implements WireEnum {
  manual('manual'),
  automatic('automatic'),
  unknown('');

  const MethodKind(this.wire);

  @override
  final String wire;
}

enum MethodType implements WireEnum {
  bank('bank'),
  card('card'),
  usdt('usdt'),
  wise('wise'),
  unknown('');

  const MethodType(this.wire);

  @override
  final String wire;
}

/// The icon of a method that has no picture.
enum PaymentIconKind { bank, crypto, transfer, card }

/// The type of each ready-made method of the shop.
const _presetTypes = {
  'bank_transfer': MethodType.bank,
  'crypto_transfer': MethodType.usdt,
  'vodafone_cash': MethodType.bank,
  'fawry_transfer': MethodType.bank,
  'instapay': MethodType.bank,
  'binance_pay': MethodType.usdt,
  'nowpayments': MethodType.usdt,
  'daftar_cash': MethodType.bank,
  'binance_pay_auto': MethodType.usdt,
};

/// A way to pay money in.
@freezed
abstract class PaymentMethod with _$PaymentMethod {
  const factory PaymentMethod({
    required int id,
    required String code,
    required String name,
    required MethodKind kind,
    required MethodType type,
    required DecimalValue feePercent,
    required Money feeFixed,

    /// Zero means the method sets no smallest amount.
    required Money minAmount,

    /// Zero means the method sets no largest amount.
    required Money maxAmount,
    required int holdHours,

    /// The transfer details of a manual method; empty for an automatic one.
    required String instructions,

    /// The path of the picture staff uploaded, or null.
    required String? logoPath,

    /// The ready-made method this one was made from, or null.
    required String? preset,
  }) = _PaymentMethod;

  const PaymentMethod._();

  /// Online payments are not taken while the balance is on hold.
  bool isUsable({bool walletOnHold = false}) => !(walletOnHold && kind == MethodKind.automatic);

  /// By the type, else by the ready-made method, else by the words of the code.
  PaymentIconKind get iconKind => switch (type == MethodType.unknown ? _presetTypes[preset] : type) {
    MethodType.bank => PaymentIconKind.bank,
    MethodType.usdt => PaymentIconKind.crypto,
    MethodType.wise => PaymentIconKind.transfer,
    MethodType.card => PaymentIconKind.card,
    MethodType.unknown || null =>
      RegExp('crypto|usdt|btc', caseSensitive: false).hasMatch(code)
          ? PaymentIconKind.crypto
          : RegExp('bank', caseSensitive: false).hasMatch(code)
          ? PaymentIconKind.bank
          : PaymentIconKind.card,
  };
}

/// The method a form starts with: the only one that can be used, else none.
PaymentMethod? preselectedMethod(List<PaymentMethod> methods, {bool walletOnHold = false}) {
  final usable = [
    for (final method in methods)
      if (method.isUsable(walletOnHold: walletOnHold)) method,
  ];
  return usable.length == 1 ? usable.single : null;
}
