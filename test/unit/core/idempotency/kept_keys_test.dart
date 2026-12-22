import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/idempotency/kept_keys.dart';
import 'package:imei_hub/core/storage/secure_store.dart';

void main() {
  late MemorySecureStore store;
  late DateTime now;
  late KeptKeys keys;

  /// The keys as the app finds them when it is started again.
  KeptKeys restart() => KeptKeys(store, () => now);

  setUp(() {
    store = MemorySecureStore();
    now = DateTime.utc(2026, 12, 22);
    keys = restart();
  });

  test('keeps one key for each kind, also after a restart, until its answer is there', () async {
    await keys.keep('order.77.42', 'a');
    await keys.keep('order.77.43', 'b');
    final restarted = restart();
    expect(await restarted.read('order.77.42'), 'a');
    expect(await restarted.read('order.77.43'), 'b');
    expect(await restarted.read('order.78.42'), isNull);
    await restarted.forget('order.77.42', 'a');
    expect(await restarted.read('order.77.42'), isNull);
    expect(await restart().read('order.77.42'), isNull);
    expect(await restart().read('order.77.43'), 'b');
    await restarted.forget('order.77.43', 'b');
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

  test(
    'a key counts until the app ends while the device keeps its storage closed, and is stored once it opens',
    () async {
      await keys.keep('order.77.42', 'a');
      store.isLocked = true;
      expect(await keys.read('order.77.42'), 'a');
      await keys.keep('order.77.42', 'b');
      await keys.keep('order.77.43', 'c');
      expect(await keys.read('order.77.42'), 'b');
      expect(await restart().read('order.77.43'), isNull);

      store.isLocked = false;
      expect(await restart().read('order.77.42'), 'a');
      await keys.forget('order.77.43', 'c');
      expect(await restart().read('order.77.42'), 'b');
      expect(await restart().read('order.77.43'), isNull);
    },
  );

  test('a key of before is not lost when the storage was closed at the first look', () async {
    await keys.keep('order.77.42', 'a');
    store.isLocked = true;
    final restarted = restart();
    expect(await restarted.read('order.77.42'), isNull);
    await restarted.keep('order.77.43', 'b');
    store.isLocked = false;
    expect(await restarted.read('order.77.42'), 'a');
    expect(await restarted.read('order.77.43'), 'b');
  });

  test('a damaged entry stops nothing', () async {
    await keys.keep('order.77.42', 'a');
    store.values.updateAll((_, _) => 'damaged');
    expect(await restart().read('order.77.42'), isNull);
    await restart().keep('order.77.42', 'b');
    expect(await restart().read('order.77.42'), 'b');
  });

  group('a guarded write', () {
    late List<String> sent;

    setUp(() => sent = []);

    Future<String> write(Object answer, {bool Function(String answer)? isSpent, KeptKeys? by}) =>
        (by ?? keys).guard<String>('invoice.77', (key) async {
          sent.add(key);
          if (answer is Failure) throw answer;
          return answer as String;
        }, isSpent: isSpent ?? (_) => false);

    Future<void> refused(Failure failure) => expectLater(write(failure), throwsA(same(failure)));

    test('has a key of its own once the one before has its answer', () async {
      expect(await write('first'), 'first');
      expect(await write('second'), 'second');
      expect(sent.toSet(), hasLength(2));
      await pumpEventQueue();
      expect(store.values, isEmpty);
    });

    test('takes the key of the last one that got no answer, also after a restart', () async {
      await refused(const NetworkFailure());
      await refused(const ApiFailure(status: 500, code: 'INTERNAL_ERROR'));
      expect(await write('first', by: restart()), 'first');
      expect(sent, hasLength(3));
      expect(sent.toSet(), hasLength(1));
    });

    test('has its key on the device before it goes out: the app may be closed before the answer', () async {
      String? kept;
      await keys.guard<String>('invoice.77', (key) async {
        kept = await restart().read('invoice.77');
        expect(kept, key);
        return '';
      }, isSpent: (_) => false);
      expect(kept, isNotNull);
    });

    test('goes out once more, under a new key, when the answer of the last one is of no use for it', () async {
      await refused(const NetworkFailure());
      expect(await write('paid', isSpent: (_) => true), 'paid');
      final [lost, replayed, own] = sent;
      expect(replayed, lost);
      expect(own, isNot(lost));
    });

    test('does not ask that of an answer to a key of its own', () async {
      expect(await write('paid', isSpent: (_) => true), 'paid');
      expect(sent, hasLength(1));
    });

    test('leaves the key once the API has looked for it, and keeps it after what was judged before', () async {
      for (final (status, code, isKept) in const [
        (409, ApiCodes.idempotencyKeyReused, false),
        (422, ApiCodes.validationFailed, false),
        (409, ApiCodes.conflict, false),
        (409, ApiCodes.walletFrozen, false),
        (409, ApiCodes.idempotencyInProgress, true),
        (409, ApiCodes.walletDisabled, true),
        (429, ApiCodes.rateLimited, true),
        (401, ApiCodes.unauthorized, true),
        (403, ApiCodes.rankNotAllowed, true),
        (502, ApiCodes.gatewayError, true),
      ]) {
        sent.clear();
        await refused(ApiFailure(status: status, code: code));
        await write('');
        expect(sent.toSet(), hasLength(isKept ? 1 : 2), reason: code);
      }
    });
  });
}
