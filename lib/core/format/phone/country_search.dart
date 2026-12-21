import 'package:imei_hub/core/format/phone/calling_codes.dart';
import 'package:imei_hub/core/format/phone/country.dart';
import 'package:imei_hub/core/format/phone/phone_number.dart';
import 'package:imei_hub/core/money/money.dart';

/// A row of the phone box's list: a country with its calling code as shown (`+962`).
final class DialCountry extends Country {
  const DialCountry(super.code, super.name, this.dialLabel);

  final String dialLabel;
}

/// Every country that has a calling code, by name.
final List<DialCountry> dialCountries = List.unmodifiable([
  for (final country in countries)
    if (dialLabel(country.code) case final label?) DialCountry(country.code, country.name, label),
]);

/// The rows that answer a search, best first. Digits search the calling codes of [DialCountry] rows: the exact code first, its
/// main country at the top. Other text searches names (those that start with it first) and two-letter codes.
List<T> searchCountries<T extends Country>(List<T> rows, String query) {
  final wanted = foldName(latinDigits(query).trim());
  if (wanted.isEmpty) return rows;
  if (_codeQuery.hasMatch(wanted)) return _byCallingCode(rows, wanted.replaceAll(_notDigit, ''));
  final starts = <T>[];
  final holds = <T>[];
  for (final row in rows) {
    final name = foldName(row.name);
    if (name.startsWith(wanted) || row.code.toLowerCase() == wanted) {
      starts.add(row);
    } else if (name.contains(wanted)) {
      holds.add(row);
    }
  }
  return [...starts, ...holds];
}

List<T> _byCallingCode<T extends Country>(List<T> rows, String digits) {
  String? codeOf(T row) => row is DialCountry ? row.dialLabel.replaceAll(_notDigit, '') : null;
  final main = sharedCodes[digits]?.first.$1;
  final exact = [
    for (final row in rows)
      if (codeOf(row) == digits) row,
  ];
  return [
    ...exact.where((row) => row.code == main),
    ...exact.where((row) => row.code != main),
    for (final row in rows)
      if (codeOf(row) case final code? when code != digits && code.startsWith(digits)) row,
  ];
}

final _codeQuery = RegExp(r'^[+\d][\d\s]*$');
final _notDigit = RegExp(r'\D');
