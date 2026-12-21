import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/core/money/decimal_value.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:intl/number_symbols_data.dart';

/// The narrow symbols of US English and the currencies each one stands for; any other code is written as it is.
/// `intl` has symbols of its own that differ ("din" for JOD).
const _narrowSymbols = {
  '؋': 'AFN',
  '֏': 'AMD',
  'Kz': 'AOA',
  r'$': 'ARS AUD BBD BMD BND BSD BZD CAD CLP COP CUC CUP DOP FJD GYD HKD JMD KYD LRD MXN NAD NZD SBD SGD SRD TTD TWD USD UYU XCD',
  '₼': 'AZN',
  'KM': 'BAM',
  '৳': 'BDT',
  'Bs': 'BOB',
  r'R$': 'BRL',
  'P': 'BWP',
  '¥': 'CNY JPY',
  '₡': 'CRC',
  'Kč': 'CZK',
  'kr': 'DKK ISK NOK SEK',
  'E£': 'EGP',
  '€': 'EUR',
  '£': 'FKP GBP GIP SHP SSP SYP',
  '₾': 'GEL',
  'GH₵': 'GHS',
  'FG': 'GNF',
  'Q': 'GTQ',
  'L': 'HNL',
  'kn': 'HRK',
  'Ft': 'HUF',
  'Rp': 'IDR',
  '₪': 'ILS',
  '₹': 'INR',
  '⃀': 'KGS',
  '៛': 'KHR',
  'CF': 'KMF',
  '₩': 'KPW KRW',
  '₸': 'KZT',
  '₭': 'LAK',
  'L£': 'LBP',
  'Rs': 'LKR MUR NPR PKR',
  'Ar': 'MGA',
  'K': 'MMK',
  '₮': 'MNT',
  'RM': 'MYR',
  '₦': 'NGN',
  r'C$': 'NIO',
  '₱': 'PHP',
  'zł': 'PLN',
  '₲': 'PYG',
  'lei': 'RON',
  '₽': 'RUB',
  'RF': 'RWF',
  'Db': 'STN',
  '฿': 'THB',
  r'T$': 'TOP',
  '₺': 'TRY',
  '₴': 'UAH',
  '₫': 'VND',
  'FCFA': 'XAF',
  'Cg.': 'XCG',
  'F\u202FCFA': 'XOF',
  'CFPF': 'XPF',
  'R': 'ZAR',
  'ZK': 'ZMW',
};

final _symbolByCurrency = {
  for (final MapEntry(key: symbol, value: codes) in _narrowSymbols.entries)
    for (final code in codes.split(' ')) code: symbol,
};

/// An amount as "$12.49", "-€5.00" or "JOD 5.000" (with a no-break space), rounded half away from zero.
/// [decimals] is what the shop's currency says; without it the currency's usual number.
String formatMoney(Money amount, {int? decimals}) {
  final currency = amount.currency;
  // Not an ISO code (`USDT`): the exact amount and the code.
  if (!RegExp(r'^[A-Za-z]{3}$').hasMatch(currency)) return '${amount.amount} $currency';
  final number = groupedDecimal(
    BigInt.from(amount.units),
    scale: 4,
    places: decimals ?? currencyFractionDigits[currency] ?? 2,
  );
  final symbol = _symbolByCurrency[currency] ?? currency;
  // A symbol that ends in a letter or a dot is held apart from the number by a space that does not break.
  final gap = RegExp(r'\p{S}$', unicode: true).hasMatch(symbol) ? '' : '\u00A0';
  return '${amount.isNegative ? '-' : ''}$symbol$gap$number';
}

/// The fee of a top-up: a share of the amount plus a fixed part. An estimate; the invoice holds the final fee.
Money topUpFee(Money amount, {required DecimalValue percent, required Money fixed}) => amount.percent(percent) + fixed;
