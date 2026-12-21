import 'package:imei_hub/core/money/decimal_value.dart';

/// The size of `value / 10^scale` (the sign is the caller's) with [places] decimals, rounded half away from zero and
/// grouped by thousands.
String groupedDecimal(BigInt value, {int scale = 0, int places = 0}) {
  final ten = BigInt.from(10);
  var units = value.abs();
  if (places >= scale) {
    units *= ten.pow(places - scale);
  } else {
    final divisor = ten.pow(scale - places);
    units = (units + divisor ~/ BigInt.two) ~/ divisor;
  }
  final digits = units.toString().padLeft(places + 1, '0');
  final cut = digits.length - places;
  final whole = digits.substring(0, cut).replaceAll(RegExp(r'\B(?=(\d{3})+$)'), ',');
  return places == 0 ? whole : '$whole.${digits.substring(cut)}';
}

/// A whole number: "100,000".
String formatNumber(int number) => '${number < 0 ? '-' : ''}${groupedDecimal(BigInt.from(number))}';

/// A percent with at most two places: "15%", "2.5%".
String formatPercent(DecimalValue percent) {
  final text = groupedDecimal(percent.units, scale: percent.scale, places: 2).replaceFirst(RegExp(r'\.?0+$'), '');
  return '${percent.units.isNegative ? '-' : ''}$text%';
}
