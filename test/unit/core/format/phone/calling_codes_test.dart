import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/format/phone/calling_codes.dart';
import 'package:imei_hub/core/format/phone/country.dart';

void main() {
  test('every country has a calling code, apart from the seven without telephone numbering', () {
    final without = [
      for (final country in countries)
        if (!callingCodes.containsKey(country.code)) country.code,
    ];
    expect(without, unorderedEquals(['AQ', 'BV', 'GS', 'HM', 'PN', 'TF', 'UM']));
    expect(callingCodes, hasLength(countries.length - without.length));
    for (final code in callingCodes.values) {
      expect(code, matches(RegExp(r'^[1-9]\d{0,2}$')));
    }
  });

  test('no code starts another, so a number has one reading', () {
    final codes = callingCodes.values.toSet();
    for (final a in codes) {
      expect(codes.where((b) => b != a && b.startsWith(a)), isEmpty, reason: a);
    }
  });

  test('a shared code lists exactly the countries that use it, and only shared codes are listed', () {
    for (final code in callingCodes.values.toSet()) {
      final users = [
        for (final entry in callingCodes.entries)
          if (entry.value == code) entry.key,
      ];
      final listed = [for (final (country, _) in sharedCodes[code] ?? const <(String, String)>[]) country];
      expect(listed, users.length > 1 ? unorderedEquals(users) : isEmpty, reason: code);
    }
  });

  test('only countries with a calling code are dialled with a trunk zero', () {
    expect(callingCodes.keys, containsAll(trunkZeroCountries));
  });
}
