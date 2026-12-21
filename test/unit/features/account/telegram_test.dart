import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/features/account/domain/telegram.dart';

final _now = DateTime.utc(2026, 12, 8, 10);
const _off = TelegramStatus(available: true, linked: false, username: null, linkedAt: null);
const _on = TelegramStatus(available: true, linked: true, username: 'zain_hub', linkedAt: null);
TelegramLink _link(Duration left) =>
    TelegramLink(url: Uri.parse('https://t.me/imei_hub_bot?start=abc'), expiresAt: _now.add(left));

void main() {
  test('opens only an https address on t.me', () {
    for (final url in [
      'https://t.me/x?start=abc',
      'https://t.me/imei_hub_bot?start=Zk3_-9',
      'https://T.ME/x',
      'https://t.me:443/x',
    ]) {
      expect(telegramAddress(url)?.host, 't.me', reason: url);
    }
    for (final url in [
      'http://t.me/x',
      'tg://resolve?domain=x',
      'javascript:alert(1)',
      'https://t.me.evil.example/x',
      'https://evil.example/t.me',
      'https://web.t.me/x',
      'https://t.me./x',
      'https://telegram.me/x',
      'https://user@t.me/x',
      'https://user:pass@t.me/x',
      'https://t.me@evil.example/x',
      'https://t.me:8443/x',
      r'https://t.me\@evil.example/x',
      ' https://t.me/x',
      'https://t.me/x ',
      'https://t.me/x\n',
      'https://t\u0000.me/x',
      't.me/x',
      '//t.me/x',
      'https://',
      '',
    ]) {
      expect(telegramAddress(url), isNull, reason: url);
    }
  });

  test('a link keeps the end of the API only while it is ahead and within its life', () {
    const near = Duration(minutes: 9, seconds: 58);
    expect(_link(near).countedFrom(_now).expiresAt, _now.add(near));
    expect(_link(telegramLinkLifetime).countedFrom(_now).expiresAt, _now.add(telegramLinkLifetime));
    for (final wrong in [Duration.zero, const Duration(hours: -1), const Duration(hours: 1)]) {
      expect(_link(wrong).countedFrom(_now).expiresAt, _now.add(telegramLinkLifetime), reason: '$wrong');
    }
  });

  test('a link has run out at its end and not before', () {
    expect(_link(const Duration(seconds: 1)).hasExpired(_now), isFalse);
    expect(_link(Duration.zero).hasExpired(_now), isTrue);
  });

  test('reads unasked at most every three seconds, and again when the clock went back', () {
    expect(mayReread(null, _now), isTrue);
    expect(mayReread(_now.subtract(const Duration(seconds: 3)), _now), isTrue);
    expect(mayReread(_now.subtract(const Duration(milliseconds: 2999)), _now), isFalse);
    expect(mayReread(_now.add(const Duration(minutes: 1)), _now), isTrue);
  });

  test('an answer moves the card from where it was', () {
    final waiting = TelegramState.waiting(_link(const Duration(minutes: 1)));
    TelegramState after(TelegramState? before, TelegramStatus status, [Duration later = Duration.zero]) =>
        telegramAfterRead(before, status, _now.add(later));

    expect(after(null, _off), const TelegramState.start());
    expect(after(waiting, _off), waiting);
    expect(after(waiting, _off, const Duration(minutes: 1)), const TelegramState.start(expired: true));
    expect(after(const TelegramState.start(expired: true), _off), const TelegramState.start(expired: true));
    // Start was pressed in the last second.
    expect(
      after(waiting, _on, const Duration(minutes: 2)),
      const TelegramState.connected(username: 'zain_hub', linkedAt: null),
    );
    expect(after(const TelegramState.connected(username: null, linkedAt: null), _off), const TelegramState.start());
    expect(after(waiting, _off.copyWith(available: false)), const TelegramState.unavailable());
  });
}
