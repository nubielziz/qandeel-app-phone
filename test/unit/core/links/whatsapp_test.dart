import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/links/whatsapp.dart';

String? digits(String? raw) => WhatsAppNumber.tryParse(raw)?.digits;
String? display(String raw) => WhatsAppNumber.tryParse(raw)?.display;

void main() {
  test('keeps only the digits, and drops the 00 dialling prefix', () {
    expect(digits('+1 202 555 0100'), '12025550100');
    expect(digits('+1 (202) 555-0100'), '12025550100');
    expect(digits('  +962 7 9012 3456  '), '962790123456');
    expect(digits('0012025550100'), '12025550100');
    expect(digits('00 962 7 9012 3456'), '962790123456');
  });

  test('takes 8 to 15 digits', () {
    expect(digits('12345678'), '12345678');
    expect(digits('123456789012345'), '123456789012345');
    expect(digits('1234567'), isNull);
    expect(digits('1234567890123456'), isNull);
    expect(digits('+1 202'), isNull);
  });

  test('is no number when nothing usable is written', () {
    for (final raw in [null, '', '   ', 'call us', '+000 000']) {
      expect(WhatsAppNumber.tryParse(raw), isNull, reason: '$raw');
    }
  });

  test('shows a number written with a plus and spaces as it was grouped, any other as plus and digits', () {
    expect(display('+20 12 10230575'), '+20 12 10230575');
    expect(display(' +1   202 555 0100 '), '+1 202 555 0100');
    expect(display('0012025550100'), '+12025550100');
    expect(display('+1 (202) 555-0100'), '+12025550100');
    expect(display('12025550100'), '+12025550100');
    expect(display('+0 20 12 10230575'), '+201210230575');
  });

  test('opens a chat, with a message typed in when there is one', () {
    final number = WhatsAppNumber.tryParse('+1 202 555 0100')!;
    expect(number.chatLink().toString(), 'https://wa.me/12025550100');
    expect(
      number.chatLink('Hello, I would like to open a merchant account.').toString(),
      'https://wa.me/12025550100?text=Hello%2C%20I%20would%20like%20to%20open%20a%20merchant%20account.',
    );
    const text = 'a&b #1 c+d\nمرحبا';
    final link = number.chatLink(text);
    expect(link.queryParameters['text'], text);
    expect(link.hasFragment, isFalse);
  });
}
