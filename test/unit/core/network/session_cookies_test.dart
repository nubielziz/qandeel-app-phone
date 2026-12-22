import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/network/session_cookies.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/storage/secure_store.dart';

void main() {
  final api = Uri.parse('https://api.example');
  late MemorySecureStore store;
  setUp(() => store = MemorySecureStore());

  /// The cookies as the app finds them after a start.
  SessionCookies start() => SessionCookies(store: store, apiBase: api);

  Future<void> answerSets(SessionCookies cookies, String csrf) => cookies.jar.saveFromResponse(api, [
    Cookie('csrf_token_store', csrf)
      ..path = '/'
      ..secure = true,
  ]);

  test('a session outlives the app', () async {
    await answerSets(start(), 'csrf-1');
    final next = start();
    expect(await next.csrfToken(), 'csrf-1');
    expect(await next.family(), AccountFamily.store);
  });

  test('a value is decoded, and used as it stands when it cannot be', () async {
    for (final (value, token) in [('a%2Bb', 'a+b'), ('%E0%A4%A', '%E0%A4%A'), ('%E0%A4', '%E0%A4'), ('100%', '100%')]) {
      final cookies = start();
      await answerSets(cookies, value);
      expect(await cookies.csrfToken(), token);
      expect(await cookies.family(), AccountFamily.store);
    }
  });

  test('a session taken off the device serves this run of the app, and nothing brings it back', () async {
    final cookies = start();
    // A cookie that stays on the device: with it there is a record that every later change writes again.
    await cookies.jar.saveFromResponse(api, [
      Cookie('__Host-gsm_store_link', 'browser')
        ..path = '/'
        ..secure = true,
    ]);
    await answerSets(cookies, 'csrf-1');
    await cookies.clearStored();
    expect(await cookies.csrfToken(), 'csrf-1');
    expect(await start().family(), isNull);
    await answerSets(cookies, 'csrf-2');
    expect(await cookies.csrfToken(), 'csrf-2');
    expect(await start().family(), isNull);

    await cookies.clearSession();
    expect(await cookies.family(), isNull);
    await answerSets(cookies, 'csrf-3');
    expect(await start().csrfToken(), 'csrf-3');
  });

  test('a damaged record is no session, and does not keep the next one from being stored', () async {
    for (final damaged in ['{"/":', '[]', '{"/":{"csrf_token_store":7}}']) {
      await answerSets(start(), 'csrf-1');
      final record = store.values.keys.singleWhere((key) => key.contains('api.example'));
      store.values[record] = damaged;
      final cookies = start();
      expect(await cookies.family(), isNull, reason: damaged);
      await answerSets(cookies, 'csrf-2');
      expect(await start().csrfToken(), 'csrf-2', reason: damaged);
    }
  });

  test('a store that cannot be read is told as that, and read again the next time', () async {
    await answerSets(start(), 'csrf-1');
    final cookies = start();
    store.isLocked = true;
    await expectLater(cookies.family(), throwsA(isA<StorageFailure>()));
    await expectLater(cookies.csrfToken(), throwsA(isA<StorageFailure>()));
    store.isLocked = false;
    expect(await cookies.csrfToken(), 'csrf-1');
  });

  test('cookies that cannot be stored serve until the app ends', () async {
    final cookies = start();
    await answerSets(cookies, 'csrf-1');
    store.isLocked = true;
    await answerSets(cookies, 'csrf-2');
    expect(await cookies.csrfToken(), 'csrf-2');
    await cookies.clearSession();
    expect(await cookies.csrfToken(), isNull);
  });
}
