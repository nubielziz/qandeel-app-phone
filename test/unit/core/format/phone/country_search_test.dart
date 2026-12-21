import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/format/phone/calling_codes.dart';
import 'package:imei_hub/core/format/phone/country.dart';
import 'package:imei_hub/core/format/phone/country_search.dart';

void main() {
  test('the phone list has every country with a calling code, each with its code', () {
    expect(dialCountries, hasLength(callingCodes.length));
    final jordan = dialCountries.singleWhere((row) => row.code == 'JO');
    expect((jordan.name, jordan.dialLabel), ('Jordan', '+962'));
    expect(dialCountries.any((row) => row.code == 'AQ'), isFalse);
  });

  group('searchCountries', () {
    const rows = [
      DialCountry('JO', 'Jordan', '+962'),
      DialCountry('US', 'United States', '+1'),
      DialCountry('AE', 'United Arab Emirates', '+971'),
      DialCountry('AX', 'Åland Islands', '+358 18'),
      DialCountry('SA', 'Saudi Arabia', '+966'),
    ];
    List<String> codes(String query) => [for (final row in searchCountries(rows, query)) row.code];

    test('keeps every row for an empty search', () {
      expect(codes('  '), ['JO', 'US', 'AE', 'AX', 'SA']);
    });

    test('finds by name, the names that start with the words first, without minding case or accents', () {
      expect(codes('united'), ['US', 'AE']);
      expect(codes('ARAB'), ['AE', 'SA']);
      expect(codes('aland'), ['AX']);
      expect(codes('A\u030Aland'), ['AX']);
      expect(codes('zz'), isEmpty);
    });

    test('finds by the two-letter code', () {
      expect(codes('jo'), ['JO']);
    });

    test('finds by calling code, with or without the +, in any digits', () {
      expect(codes('+96'), ['JO', 'SA']);
      expect(codes('962'), ['JO']);
      expect(codes('\u0669\u0666\u0662'), ['JO']);
      expect(codes('358 1'), ['AX']);
    });

    test('puts the exact calling code first, the main country of the code at the top', () {
      List<String> found(String query) => [for (final row in searchCountries(dialCountries, query)) row.code];
      // By name Guernsey (+44 1481) comes before the United Kingdom: a search for +44 must still lead with the latter.
      expect(found('+44'), ['GB', 'IM', 'GG', 'JE']);
      expect(found('1').take(2), ['US', 'CA']);
      expect(found('+7').take(2), ['RU', 'KZ']);
      expect(found('+962').first, 'JO');
    });

    test('finds by name, not by code, in a list that has no calling codes', () {
      const plain = [Country('JO', 'Jordan')];
      expect(searchCountries(plain, 'jor'), plain);
      expect(searchCountries(plain, '962'), isEmpty);
    });

    test('finds every country by the plain ASCII spelling of its name', () {
      const spellings = {
        'Åland Islands': 'Aland Islands',
        'Côte d’Ivoire': "Cote d'Ivoire",
        'Curaçao': 'Curacao',
        'Réunion': 'Reunion',
        'São Tomé & Príncipe': 'Sao Tome & Principe',
        'St. Barthélemy': 'St. Barthelemy',
        'Türkiye': 'Turkiye',
      };
      for (final country in countries) {
        final typed = spellings[country.name] ?? country.name;
        expect(typed.codeUnits, everyElement(lessThan(128)), reason: country.name);
        expect(searchCountries(countries, typed), contains(country), reason: typed);
      }
    });

    test('drops an accent from what is typed, also one no name has', () {
      const typed = {
        'Perú': 'PE',
        'PANAMÁ': 'PA',
        'Canadá': 'CA',
        'România': 'RO',
        'Haïti': 'HT',
        'İran': 'IR',
        'Pakistán': 'PK',
        'Taïwan': 'TW',
        'Việt': 'VN',
      };
      for (final MapEntry(key: query, value: code) in typed.entries) {
        expect(searchCountries(countries, query).firstOrNull?.code, code, reason: query);
      }
    });

    test('finds a name typed with its own apostrophe', () {
      expect(searchCountries(countries, 'd’ivoire').single.code, 'CI');
    });
  });
}
