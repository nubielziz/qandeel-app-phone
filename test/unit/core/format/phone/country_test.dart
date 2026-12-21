import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/format/phone/country.dart';

List<(String, String)> rows(List<Country> list) => [for (final country in list) (country.code, country.name)];

void main() {
  group('the list of countries', () {
    test('holds each code once, as two capital letters', () {
      final codes = [for (final country in countries) country.code];
      expect(codes, hasLength(250));
      expect(codes.toSet(), hasLength(codes.length));
      expect(codes, everyElement(matches(RegExp(r'^[A-Z]{2}$'))));
    });

    test('is in the order of the names, accents and case aside', () {
      for (var i = 1; i < countries.length; i++) {
        final (before, after) = (countries[i - 1].name, countries[i].name);
        expect(foldName(before).compareTo(foldName(after)), lessThan(0), reason: '$before, $after');
      }
    });

    test('puts an accented name where its plain letters belong', () {
      final names = [for (final country in countries) country.name];
      List<String> around(String name) => names.sublist(names.indexOf(name) - 1, names.indexOf(name) + 2);
      expect(around('Åland Islands'), ['Afghanistan', 'Åland Islands', 'Albania']);
      expect(around('Côte d’Ivoire'), ['Costa Rica', 'Côte d’Ivoire', 'Croatia']);
      expect(around('Curaçao'), ['Cuba', 'Curaçao', 'Cyprus']);
      expect(around('Réunion'), ['Qatar', 'Réunion', 'Romania']);
      expect(around('São Tomé & Príncipe'), ['San Marino', 'São Tomé & Príncipe', 'Saudi Arabia']);
      expect(around('Türkiye'), ['Tunisia', 'Türkiye', 'Turkmenistan']);
    });
  });

  group('countryName', () {
    test('names a country in any case of its code', () {
      expect(countryName('JO'), 'Jordan');
      expect(countryName('jo'), 'Jordan');
      expect(countryName('XK'), 'Kosovo');
    });

    test('gives the code itself when it is unknown or empty', () {
      expect(countryName('zz'), 'zz');
      expect(countryName(''), '');
    });
  });

  group('shopCountries', () {
    test('is the countries of the tax rates, each once and sorted by name', () {
      expect(rows(shopCountries(['US', 'JO', 'US', 'GB'])), [
        ('JO', 'Jordan'),
        ('GB', 'United Kingdom'),
        ('US', 'United States'),
      ]);
    });

    test('reads a code in any case as the upper-case code the API wants', () {
      expect(rows(shopCountries(['jo'])), [('JO', 'Jordan')]);
    });

    test('sorts an accented name among the others', () {
      expect(
        [
          for (final country in shopCountries(['AL', 'AX'])) country.code,
        ],
        ['AX', 'AL'],
      );
    });

    test('keeps a code the list does not have, under the code', () {
      expect(rows(shopCountries(['US', 'uk', 'UG'])), [('UG', 'Uganda'), ('UK', 'UK'), ('US', 'United States')]);
    });

    test('offers every country while the shop has no tax rate, so the menu is never empty', () {
      expect(shopCountries(const []), countries);
    });
  });

  group('checkCountry', () {
    final offered = shopCountries(['JO', 'US', 'GB']);

    test('accepts a country the menu offers', () {
      expect(checkCountry('JO', offered), isNull);
    });

    test('asks for a choice when nothing is chosen or the menu does not offer it', () {
      for (final country in ['', 'FR', 'jo']) {
        expect(checkCountry(country, offered)?.code, 'country_choice', reason: country);
      }
    });
  });
}
