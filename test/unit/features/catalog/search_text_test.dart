import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/features/catalog/domain/recent_searches.dart';
import 'package:imei_hub/features/catalog/domain/search_text.dart';

void main() {
  test('a text of only markup, emoji and separators is no search', () {
    const nothing = [
      '&',
      '()',
      '😀',
      '&amp;',
      '&#38;',
      '&#x26;',
      ' [ ] { } < > | , ; : ',
      '👨‍👩‍👧',
      '\u0000\t',
      '&lt;&gt;',
      '（）：',
      '&nbsp;',
    ];
    for (final text in nothing) {
      expect(searchText(text), isEmpty, reason: 'text: $text');
    }
  });

  test('a search text is read as the API reads it', () {
    const read = {
      'AT&amp;T': 'att',
      'AT&T': 'att',
      'Samsung FRP (1-24 hours)': 'samsung frp 1-24 hours',
      'iPhone 15 📱 Pro': 'iphone 15 pro',
      'O&#39;Brien &quot;x&quot;': 'o\'brien "x"',
      '&amp;amp;': 'amp',
      '&unknown;': 'unknown',
      'ＳＭ-Ａ525Ｆ': 'sm-a525f',
      'a\u0000b': 'a b',
    };
    for (final MapEntry(key: typed, value: searched) in read.entries) {
      expect(searchText(typed), searched, reason: typed);
    }
  });

  test('only a text without personal or order numbers is kept', () {
    for (final term in ['icloud', 'samsung frp', 'a525f', 'SM-A525F', 'iphone 15 pro max', 'at&t', 'ab', 'x' * 64]) {
      expect(isRecordableTerm(term), isTrue, reason: term);
    }
    const refused = [
      '490154203237518',
      '4901 5420 3237 518',
      '+962791234567',
      '0791234567',
      '٠٧٩١٢٣٤٥٦٧',
      'someone@mail.example',
      'order 123456',
      'https://example.com',
      'www.example.com',
      '12345',
      'a',
      'a1 b2 c3 d4 e5 f6',
    ];
    for (final term in refused) {
      expect(isRecordableTerm(term), isFalse, reason: term);
    }
    expect(isRecordableTerm('a1 b2 c3 d4 e5'), isTrue);
    expect(isRecordableTerm('x' * 65), isFalse);
  });

  test('finds the IMEI a search text holds', () {
    const imei = '490154203237518';
    for (final typed in [
      imei,
      '4901 5420 3237 518',
      '490154-203237-518',
      '49.015420.323751/8',
      '٤٩٠١٥٤٢٠٣٢٣٧٥١٨',
      // An IMEISV: the last two digits are the software version.
      '4901542032375112',
    ]) {
      expect(imeiFromQuery(typed), imei, reason: typed);
    }
    for (final typed in ['490154203237519', '49015420323751', 'samsung $imei', '']) {
      expect(imeiFromQuery(typed), isNull, reason: typed);
    }
  });

  test('a typed text is sent without what the API cannot take, its last space kept', () {
    expect(typedQuery('samsung '), 'samsung ');
    expect(typedQuery('sam\u0000sung\n'), 'samsung');
    expect(typedQuery('   '), '');
    expect(typedQuery('x' * 150), 'x' * 100);
    expect(typedQuery('${'x' * 99}\u{1F600}'), 'x' * 99);
  });

  group('recent searches', () {
    test('keeps eight, newest first, each once whatever the case', () {
      var recent = <String>[];
      for (var i = 1; i <= 10; i++) {
        recent = withRecentSearch(recent, 'search $i');
      }
      expect(recent, [for (var i = 10; i >= 3; i--) 'search $i']);
      recent = withRecentSearch(recent, 'SEARCH 5');
      expect(recent.first, 'SEARCH 5');
      expect(recent.where((text) => text.toLowerCase() == 'search 5'), hasLength(1));
      expect(recent, hasLength(8));
    });

    test('tidies a text and leaves out what may not be kept', () {
      var recent = withRecentSearch(const [], '  samsung    frp ');
      for (final refused in ['490154203237518', '+962791234567', 'someone@mail.example', ' ']) {
        recent = withRecentSearch(recent, refused);
      }
      expect(recent, ['samsung frp']);
    });

    test('a damaged value is read as the searches it still holds', () {
      expect(readRecentSearches('not a list'), isEmpty);
      expect(readRecentSearches({'a': 1}), isEmpty);
      expect(readRecentSearches([1, 2, null]), isEmpty);
      expect(readRecentSearches(['ok', 5, '']), ['ok']);
      expect(readRecentSearches(['x' * 120]).single, hasLength(100));
    });
  });
}
