import 'package:imei_hub/core/format/phone/calling_codes.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/validation/field_issue.dart';

/// The digits of a number written the international way, without its `+` or `00`; null for a local number or nothing.
String? internationalDigits(String value) {
  final text = latinDigits(value).replaceAll(_neitherDigitNorPlus, '');
  if (text.startsWith('+')) return text.replaceAll('+', '');
  if (text.startsWith('00')) return text.substring(2);
  return null;
}

/// The country of a typed number, by its calling code; null for a local number or a code no country has. Where countries share
/// a code the start of the number decides, and while it cannot, [hint] does if that country uses the code.
String? phoneCountry(String value, {String? hint}) {
  final digits = internationalDigits(value);
  if (digits == null) return null;
  final split = _splitCode(digits);
  if (split == null) return null;
  final (code, national) = split;
  final rows = sharedCodes[code];
  if (rows == null) return _mainCountries[code];
  final upper = hint?.toUpperCase();
  final hinted = callingCodes[upper] == code ? upper : null;
  final matches = [
    for (final (country, lead) in rows)
      if (lead.isNotEmpty && RegExp('^(?:$lead)').hasMatch(national)) country,
  ];
  if (matches.isNotEmpty) return matches.contains(hinted) ? hinted : matches.first;
  // In the North American plan an area code tells every other country apart: three digits that match none are the main one's.
  if (code == '1' && national.length >= 3) return _mainCountries[code];
  return hinted ?? _mainCountries[code];
}

/// What a country's row shows beside its name: `+962`, or `+1 242` with its own area code; null without a calling code.
String? dialLabel(String country) {
  final upper = country.toUpperCase();
  final code = callingCodes[upper];
  if (code == null) return null;
  final area = _fixedArea(upper);
  return area.isEmpty ? '+$code' : '+$code $area';
}

/// True while the box holds no number: nothing, a lone `+` or `00`, or only a calling code (with its area code).
bool isOnlyDialCode(String value) {
  if (value.trim().isEmpty) return true;
  final digits = internationalDigits(value);
  if (digits == null) return false;
  if (digits.isEmpty) return true;
  final split = _splitCode(digits);
  if (split == null) return false;
  final (code, national) = split;
  return national.isEmpty || (sharedCodes[code] ?? const []).any((row) => _fixedArea(row.$1) == national);
}

/// The number with the calling code of [country] in front, as `+code number`: an old code is replaced, a local number loses its
/// trunk 0 where the country dials with one. A country without a calling code leaves [value] as it is.
String withCountry(String value, String country) {
  final target = country.toUpperCase();
  final code = callingCodes[target];
  if (code == null) return value;
  final digits = internationalDigits(value);
  String national;
  if (digits == null) {
    national = latinDigits(value).replaceAll(_notDigit, '');
    if (national.startsWith('0') && trunkZeroCountries.contains(target)) national = national.substring(1);
  } else if (_splitCode(digits) case (_, final rest)) {
    final oldArea = _fixedArea(phoneCountry(value) ?? '');
    national = rest.startsWith(oldArea) ? rest.substring(oldArea.length) : rest;
  } else {
    // A few digits that are no calling code yet are a code being typed: the chosen one replaces them.
    national = digits.length <= 3 ? '' : digits;
  }
  final area = _fixedArea(target);
  if (national.startsWith(area)) national = national.substring(area.length);
  return '+$code${area.isEmpty ? '' : ' $area'} $national';
}

/// What the box holds after a change from [before] to [next]: a whole number pasted after a lone calling code replaces it.
String typedPhone(String before, String next) {
  if (before.trim().isEmpty || !isOnlyDialCode(before) || !next.startsWith(before)) return next;
  final rest = next.substring(before.length).trimLeft();
  return internationalDigits(rest) == null ? next : rest;
}

/// A number as the API reads it: Latin digits, without spaces, dashes, dots, brackets or invisible direction marks.
String cleanPhone(String raw) => latinDigits(raw).replaceAll(_separators, '');

/// True for an optional `+` and 7 to 15 digits, once cleaned.
bool isPhone(String raw) => _phoneShape.hasMatch(cleanPhone(raw));

/// What choosing a country does to the phone box: one without a number gets the country's calling code; null leaves it as it is.
String? phoneForCountry(String phone, String country) {
  if (!isOnlyDialCode(phone)) return null;
  final next = withCountry('', country);
  return next == phone ? null : next;
}

/// What is wrong with a phone box: `required` without a number, `phone_shape` for one the server would refuse, else null.
FieldIssue? checkPhone(String phone) {
  if (isOnlyDialCode(phone)) return const FieldIssue('required');
  return isPhone(phone) ? null : const FieldIssue('phone_shape');
}

final _neitherDigitNorPlus = RegExp(r'[^\d+]');
final _notDigit = RegExp(r'\D');
final _separators = RegExp('[\\s\\-.()\u200E\u200F\u202A-\u202E\u2066-\u2069]');
final _phoneShape = RegExp(r'^\+?\d{7,15}$');
final _areaCode = RegExp(r'^\d{2,}$');

/// Calling code to its one country, or to the main country of a shared code.
final _mainCountries = {
  for (final MapEntry(:key, :value) in callingCodes.entries) value: key,
  for (final MapEntry(:key, :value) in sharedCodes.entries) key: value.first.$1,
};

/// The calling code and the rest, or null while no code can be read. No code starts another, so there is one reading.
(String, String)? _splitCode(String digits) {
  for (var length = 1; length <= 3 && length <= digits.length; length++) {
    final code = digits.substring(0, length);
    if (_mainCountries.containsKey(code)) return (code, digits.substring(length));
  }
  return null;
}

/// The area code a country always has under a shared code (`242` for the Bahamas), or empty. A single leading digit is the start
/// of a number, not an area code.
String _fixedArea(String country) {
  for (final (other, lead) in sharedCodes[callingCodes[country]] ?? const <(String, String)>[]) {
    if (other == country && _areaCode.hasMatch(lead)) return lead;
  }
  return '';
}
