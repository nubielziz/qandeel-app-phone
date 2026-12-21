import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/validation/field_issue.dart';

/// An IMEI as the API reads it: without spaces and dashes, in Latin digits.
String normalizeImei(String typed) => latinDigits(typed).replaceAll(RegExp(r'[\s-]'), '');

/// `imei_length` unless there are 15 digits, `imei_checksum` when the last one does not match the rest, else null.
FieldIssue? checkImei(String typed) {
  final digits = normalizeImei(typed);
  if (!RegExp(r'^\d{15}$').hasMatch(digits)) return const FieldIssue('imei_length');
  var sum = 0;
  for (var index = 0; index < digits.length; index++) {
    var digit = int.parse(digits[index]);
    if (index.isOdd) digit *= 2;
    sum += digit > 9 ? digit - 9 : digit;
  }
  return sum % 10 == 0 ? null : const FieldIssue('imei_checksum');
}

/// 15 digits with a valid Luhn check digit.
bool isValidImei(String typed) => checkImei(typed) == null;

/// All but the last four digits hidden, for a line that only has to be recognised.
String maskImei(String typed) {
  final digits = normalizeImei(typed);
  if (digits.length <= 4) return digits;
  return '${'•' * (digits.length - 4)}${digits.substring(digits.length - 4)}';
}
