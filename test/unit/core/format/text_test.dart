import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/format/text.dart';

void main() {
  test('makes a word of the API readable', () {
    expect(humanizeKind('order_hold'), 'Order hold');
    expect(humanizeKind('fx-gain__net'), 'Fx gain net');
    expect(humanizeKind('_'), '');
  });

  test('cuts a text, but never a character in half', () {
    expect(cutText('abc', 3), 'abc');
    expect(cutText('abcd', 3), 'abc');
    expect(cutText('ab🔥', 3), 'ab');
    expect(cutText('ab🔥d', 4), 'ab🔥');
  });

  test('accepts only an http or https address with a host', () {
    expect(isHttpUrl('https://pay.example.com/checkout/1'), isTrue);
    expect(isHttpUrl('HTTP://example.com'), isTrue);
    for (final value in ['javascript:alert(1)', 'data:text/html,x', '/relative', 'https://', 'ftp://example.com', '']) {
      expect(isHttpUrl(value), isFalse, reason: value);
    }
    expect(isHttpUrl('http://[broken'), isFalse);
  });
}
