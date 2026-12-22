import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/idempotency/kept_keys.dart';
import 'package:imei_hub/core/storage/secure_store.dart';

void main() {
  late MemorySecureStore store;
  late DateTime now;
  late KeptKeys keys;

  setUp(() {
    store = MemorySecureStore();
    now = DateTime.utc(2026, 12, 22);
    keys = KeptKeys(store, () => now);
  });

  test('keeps one key for each kind, also after a restart, until its answer is there', () async {
    await keys.keep('order.77.42', 'a');
    await keys.keep('order.77.43', 'b');
    final restarted = KeptKeys(store, () => now);
    expect(await restarted.read('order.77.42'), 'a');
    expect(await restarted.read('order.77.43'), 'b');
    expect(await restarted.read('order.78.42'), isNull);
    await restarted.forget('order.77.42', 'a');
    expect(await keys.read('order.77.42'), isNull);
    expect(await keys.read('order.77.43'), 'b');
    await keys.forget('order.77.43', 'b');
    expect(store.values, isEmpty);
  });

  test('a late answer does not take away the key of a newer write', () async {
    await keys.keep('order.77.42', 'old');
    await keys.keep('order.77.42', 'new');
    await keys.forget('order.77.42', 'old');
    expect(await keys.read('order.77.42'), 'new');
  });

  test('changes that come together lose nothing, and a read waits for them', () async {
    keys.keep('order.77.42', 'a').ignore();
    keys.keep('order.77.43', 'b').ignore();
    keys.forget('order.77.42', 'a').ignore();
    expect(await keys.read('order.77.43'), 'b');
    expect(await keys.read('order.77.42'), isNull);
  });

  test('a key counts for the seven days the API remembers it, from the last send', () async {
    await keys.keep('order.77.42', 'a');
    now = now.add(const Duration(days: 6));
    await keys.keep('order.77.42', 'a');
    now = now.add(const Duration(days: 6));
    expect(await keys.read('order.77.42'), 'a');
    now = now.add(const Duration(days: 1));
    expect(await keys.read('order.77.42'), isNull);
    await keys.keep('order.77.43', 'b');
    expect(store.values.values.single, isNot(contains('order.77.42')));
  });

  test('a store that is closed or damaged stops nothing', () async {
    await keys.keep('order.77.42', 'a');
    store.isLocked = true;
    expect(await keys.read('order.77.42'), isNull);
    await keys.keep('order.77.42', 'b');
    store.isLocked = false;
    expect(await keys.read('order.77.42'), 'a');
    store.values.updateAll((_, _) => 'damaged');
    expect(await keys.read('order.77.42'), isNull);
    await keys.keep('order.77.42', 'c');
    expect(await keys.read('order.77.42'), 'c');
  });
}
