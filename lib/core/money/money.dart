import 'package:imei_hub/core/money/decimal_value.dart';
import 'package:meta/meta.dart';

/// The currency of the accounts: of every wallet, invoice and merchant price, and of every amount the API sends without a
/// currency of its own.
const accountCurrency = 'USD';

/// An amount in a currency, exact to four decimals. The API sends amounts as text (`12.4900`); this never becomes a floating
/// number. Only balances and statement lines can be negative.
@immutable
final class Money implements Comparable<Money> {
  const Money.fromUnits(this.units, this.currency);

  const Money.zero(this.currency) : units = 0;

  /// Reads the API's text. Throws a [FormatException] for anything else.
  factory Money.parse(String amount, String currency) {
    final value = tryParse(amount, currency);
    if (value == null) throw const FormatException('Not an amount');
    return value;
  }

  static Money? tryParse(String? amount, String currency) {
    final match = amount == null ? null : _pattern.firstMatch(amount.trim());
    if (match == null) return null;
    final units = int.parse(match.group(2)!) * scale + int.parse((match.group(3) ?? '').padRight(4, '0'));
    return Money.fromUnits(match.group(1) == '-' ? -units : units, currency);
  }

  /// Reads an amount a person typed: digits with an optional `.` (or the Arabic decimal mark) and at most [maxDecimals]
  /// places. Arabic and Persian digits are read as Latin ones. A comma is refused on purpose: `1,000` could mean one thousand
  /// or one. Null when it is not an amount above zero.
  static Money? tryParseInput(String text, String currency, {int maxDecimals = 4}) {
    final latin = latinDigits(text.trim()).replaceAll('\u066B', '.');
    final match = RegExp(r'^(\d{0,14})(?:\.(\d*))?$').firstMatch(latin);
    if (match == null) return null;
    final whole = match.group(1)!;
    final fraction = match.group(2) ?? '';
    if (whole.isEmpty && fraction.isEmpty) return null;
    if (fraction.length > maxDecimals) return null;
    final units = int.parse(whole.isEmpty ? '0' : whole) * scale + int.parse(fraction.padRight(4, '0'));
    return units > 0 ? Money.fromUnits(units, currency) : null;
  }

  static final _pattern = RegExp(r'^(-)?(\d{1,14})(?:\.(\d{1,4}))?$');

  /// Units in one whole of the currency.
  static const scale = 10000;

  /// Ten-thousandths. The database holds 18 digits, which fit in 64 bits.
  final int units;

  /// ISO 4217 (or `USDT`-like) code, as the API sends it.
  final String currency;

  bool get isZero => units == 0;
  bool get isNegative => units < 0;
  bool get isPositive => units > 0;

  /// The API's text: `12.4900`.
  String get amount {
    final absolute = units.abs();
    return '${units < 0 ? '-' : ''}${absolute ~/ scale}.${(absolute % scale).toString().padLeft(4, '0')}';
  }

  Money operator +(Money other) => Money.fromUnits(units + _same(other).units, currency);
  Money operator -(Money other) => Money.fromUnits(units - _same(other).units, currency);
  Money operator -() => Money.fromUnits(-units, currency);
  Money operator *(int quantity) => Money.fromUnits(units * quantity, currency);
  bool operator <(Money other) => units < _same(other).units;
  bool operator >(Money other) => units > _same(other).units;
  bool operator <=(Money other) => units <= _same(other).units;
  bool operator >=(Money other) => units >= _same(other).units;

  /// `this × percent / 100`, rounded half away from zero to four places.
  Money percent(DecimalValue percent) {
    final divisor = BigInt.from(10).pow(percent.scale + 2);
    return Money.fromUnits(_divideRounded(BigInt.from(units) * percent.units, divisor), currency);
  }

  /// Rounded half away from zero to whole cents, as the shop charges them.
  Money toCents() => Money.fromUnits(_divideRounded(BigInt.from(units), BigInt.from(100)) * 100, currency);

  Money _same(Money other) {
    if (other.currency != currency) throw ArgumentError('Two currencies: $currency and ${other.currency}');
    return other;
  }

  @override
  int compareTo(Money other) => units.compareTo(_same(other).units);

  @override
  bool operator ==(Object other) => other is Money && other.units == units && other.currency == currency;

  @override
  int get hashCode => Object.hash(units, currency);

  @override
  String toString() => '$amount $currency';
}

int _divideRounded(BigInt value, BigInt divisor) {
  final quotient = value.abs() ~/ divisor;
  final remainder = value.abs().remainder(divisor);
  final rounded = remainder * BigInt.two >= divisor ? quotient + BigInt.one : quotient;
  return (value.isNegative ? -rounded : rounded).toInt();
}

/// Turns Arabic-Indic and Persian digits into 0-9 and leaves everything else: an Arabic keyboard types them, and the API only
/// takes Latin digits.
String latinDigits(String text) => text.replaceAllMapped(
  RegExp('[\u0660-\u0669\u06F0-\u06F9]'),
  (match) => ((match.group(0)!.codeUnitAt(0) & 0xf) % 10).toString(),
);
