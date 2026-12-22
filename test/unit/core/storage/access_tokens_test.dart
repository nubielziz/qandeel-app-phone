import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/storage/access_tokens.dart';
import 'package:imei_hub/core/storage/secure_store.dart';

void main() {
  late MemorySecureStore store;
  late AccessTokens tokens;

  setUp(() {
    store = MemorySecureStore();
    tokens = AccessTokens(store, 'guest.orders', () => DateTime.utc(2026, 11, 15));
  });

  Future<List<String>> kept() async => [for (final token in await tokens.all()) token.label];

  test('lists the newest first and keeps each token once', () async {
    await tokens.remember('a', label: 'SF-1');
    await tokens.remember('b', label: 'SF-2');
    await tokens.remember('a', label: 'SF-1 again');
    expect(await kept(), ['SF-1 again', 'SF-2']);
    expect((await tokens.all()).first.savedAt, DateTime.utc(2026, 11, 15));
  });

  test('never keeps what was kept out, and leaves what it has', () async {
    await tokens.remember('a', label: 'SF-1');
    tokens
      ..keepOut('a')
      ..keepOut('b');
    await tokens.remember('a', label: 'SF-1 again');
    await tokens.remember('b', label: 'SF-2');
    await tokens.remember('c', label: 'SF-3');
    expect(await kept(), ['SF-3', 'SF-1']);
  });

  test('changes that come together lose nothing', () async {
    tokens.remember('a', label: 'SF-1').ignore();
    tokens.remember('b', label: 'SF-2').ignore();
    tokens.forget('a').ignore();
    expect(await kept(), ['SF-2']);
  });

  test('speaks after a change is stored, whoever made it', () async {
    final heard = <List<String>>[];
    final listening = tokens.changed.listen((_) async => heard.add(await kept()));
    addTearDown(listening.cancel);
    await tokens.remember('a', label: 'SF-1');
    await pumpEventQueue();
    expect(heard, [
      ['SF-1'],
    ]);
    await tokens.forget('a');
    await pumpEventQueue();
    expect(heard.last, isEmpty);
  });

  test('a change that ends after the app let go of them is still stored', () async {
    final change = tokens.remember('a', label: 'SF-1');
    tokens.dispose();
    await change;
    expect(await kept(), ['SF-1']);
  });

  test('the oldest ones make room', () async {
    for (var order = 1; order <= 25; order++) {
      await tokens.remember('token-$order', label: 'SF-$order');
    }
    expect(await kept(), hasLength(20));
    expect((await kept()).last, 'SF-6');
  });

  test('a record that cannot be read is an empty one', () async {
    store.values['guest.orders'] = 'not json';
    expect(await kept(), isEmpty);
    await tokens.remember('a', label: 'SF-1');
    expect(await kept(), ['SF-1']);
  });
}
