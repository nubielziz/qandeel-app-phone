import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/storage/secure_store.dart';
import 'package:imei_hub/features/checkout/application/checkout_providers.dart';
import 'package:imei_hub/features/checkout/data/secure_unfinished_checkout_store.dart';
import 'package:imei_hub/features/checkout/domain/unfinished_checkout.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/notifications/domain/live_event.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

import '../../../support/test_app.dart';
import 'checkout_fixtures.dart';

UnfinishedCheckout _checkout(String token, {int? owner}) =>
    UnfinishedCheckout(token: token, slug: slug, quantity: 2, ownerId: owner);

/// Holds the first write back until the test lets it go.
final class _SlowStore implements SecureStore {
  final memory = MemorySecureStore();
  final first = Completer<void>();
  var _writes = 0;

  @override
  Future<String?> read(String key) => memory.read(key);

  @override
  Future<void> write(String key, String value) async {
    if (_writes++ == 0) await first.future;
    await memory.write(key, value);
  }

  @override
  Future<void> delete(String key) => memory.delete(key);

  @override
  Future<void> clear() => memory.clear();
}

/// Holds the first read back until the test lets it go.
final class _SlowRead implements SecureStore {
  final memory = MemorySecureStore();
  final first = Completer<void>();
  var _reads = 0;

  @override
  Future<String?> read(String key) async {
    final value = await memory.read(key);
    if (_reads++ == 0) await first.future;
    return value;
  }

  @override
  Future<void> write(String key, String value) => memory.write(key, value);

  @override
  Future<void> delete(String key) => memory.delete(key);

  @override
  Future<void> clear() => memory.clear();
}

void main() {
  group('the record in the secure store', () {
    test('keeps one checkout and reads it back', () async {
      final store = SecureUnfinishedCheckoutStore(MemorySecureStore());
      await store.keep(_checkout('one'));
      await store.keep(_checkout('two', owner: 7));
      expect(await store.read(), _checkout('two', owner: 7));
    });

    test('a slow older write never replaces a newer one', () async {
      final slow = _SlowStore();
      final store = SecureUnfinishedCheckoutStore(slow);
      final older = store.keep(_checkout('one'));
      final newer = store.keep(_checkout('two'));
      slow.first.complete();
      await Future.wait([older, newer]);
      expect((await store.read())!.token, 'two');
    });

    test('forgets only the checkout it is asked about', () async {
      final store = SecureUnfinishedCheckoutStore(MemorySecureStore());
      await store.keep(_checkout('two'));
      expect(await store.forget('one'), isNull);
      expect((await store.read())!.token, 'two');
      expect(await store.forget('two'), _checkout('two'));
      expect(await store.read(), isNull);
    });

    test('notes a payment page on the checkout it was handed out for', () async {
      final store = SecureUnfinishedCheckoutStore(MemorySecureStore());
      await store.keep(_checkout('two'));
      await store.markPaymentStarted('one');
      expect((await store.read())!.paymentStarted, isFalse);
      await store.markPaymentStarted('two');
      expect((await store.read())!.paymentStarted, isTrue);
    });

    test('a record it cannot read is none', () async {
      final secure = MemorySecureStore()..values['checkout.unfinished'] = '{"token": 1';
      expect(await SecureUnfinishedCheckoutStore(secure).read(), isNull);
    });
  });

  group('the offer on a screen', () {
    late TestApp app;
    late List<UnfinishedCheckout?> offers;

    final paid = checkoutJson({'status': 'paid', 'trackingToken': orderToken});

    setUp(() {
      app = checkoutApp();
      offers = [];
    });

    /// A guest's checkout of an earlier run, and what a screen offers of it from its first moment on.
    Future<void> start() async {
      await app.container.read(unfinishedCheckoutStoreProvider).keep(_checkout(token));
      app.container.listen(checkoutOfferProvider, (_, offer) => offers.add(offer), fireImmediately: true);
      await settle();
    }

    Future<UnfinishedCheckout?> stored() => app.container.read(unfinishedCheckoutStoreProvider).read();

    Future<List<String>> orders() async => [
      for (final order in await app.container.read(guestOrdersProvider).all()) order.token,
    ];

    test('waits for the word of the shop', () async {
      app.api.reply('GET', session, checkoutJson());
      await start();
      expect(offers, [null, _checkout(token)]);
      expect(app.api.sent('GET', session), hasLength(1));
    });

    test('is never made for a checkout that was paid without the app noticing, whose order is kept', () async {
      app.api.reply('GET', session, paid);
      await start();
      expect(offers.toSet(), {null});
      expect(await stored(), isNull);
      expect(await orders(), [orderToken]);
    });

    test('stands when the shop cannot be reached', () async {
      app.api.problem('GET', session, 500, 'INTERNAL_ERROR');
      await start();
      expect(offers.last, _checkout(token));
      expect(await stored(), isNotNull);
    });

    test('ends with a checkout that is gone', () async {
      app.api.problem('GET', session, 404, 'NOT_FOUND');
      await start();
      expect(offers.toSet(), {null});
      expect(await stored(), isNull);
    });

    test('ends when the checkout was paid while the app was away', () async {
      app.api
        ..reply('GET', session, checkoutJson())
        ..reply('GET', session, paid);
      await start();
      expect(offers.last, isNotNull);
      app.container.read(liveBusProvider).add(const LiveResync());
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await settle();
      expect(offers.last, isNull);
      expect(await stored(), isNull);
    });

    test('waits for the order of a checkout that is paid, and whoever pulls asks again', () async {
      app.api
        ..reply('GET', session, checkoutJson({'status': 'paid'}))
        ..reply('GET', session, paid);
      await start();
      expect(offers.toSet(), {null});
      // The record says whose order it will be.
      expect(await stored(), isNotNull);
      await app.container.read(checkoutOfferProvider.notifier).refresh();
      await settle();
      expect(await stored(), isNull);
      expect(await orders(), [orderToken]);
    });

    test('stays while a payment is started', () async {
      app.api.reply('GET', session, checkoutJson());
      await start();
      await app.container.read(unfinishedCheckoutProvider.notifier).paymentStarted(token);
      await settle();
      expect(offers.skip(1), everyElement(isNotNull));
      expect(offers.last!.paymentStarted, isTrue);
    });
  });

  group('the offer to resume', () {
    late TestApp app;

    setUp(() => app = checkoutApp());

    Future<UnfinishedCheckout?> offered() async {
      app.watch(unfinishedCheckoutProvider);
      await settle();
      return app.container.read(unfinishedCheckoutProvider);
    }

    Future<UnfinishedCheckout?> stored() => app.container.read(unfinishedCheckoutStoreProvider).read();

    Future<void> keptBefore(UnfinishedCheckout checkout) =>
        app.container.read(unfinishedCheckoutStoreProvider).keep(checkout);

    Future<int> accountId() async {
      await signInRetail(app);
      return app.container.read(accountProvider)!.id;
    }

    test('a guest gets back the checkout of a guest', () async {
      await keptBefore(_checkout(token));
      expect(await offered(), _checkout(token));
    });

    test('the checkout of an account is dropped while nobody is signed in', () async {
      await keptBefore(_checkout(token, owner: 7));
      expect(await offered(), isNull);
      expect(await stored(), isNull);
    });

    test('its own account gets it back', () async {
      final id = await accountId();
      await keptBefore(_checkout(token, owner: id));
      expect(await offered(), _checkout(token, owner: id));
    });

    test('another account that signs in drops it, and a guest checkout too', () async {
      final id = await accountId();
      for (final owner in [id + 1, null]) {
        await keptBefore(_checkout(token, owner: owner));
        app.container.invalidate(unfinishedCheckoutProvider);
        expect(await offered(), isNull, reason: '$owner');
        expect(await stored(), isNull, reason: '$owner');
      }
    });

    test('a sign-out keeps no record of the account', () async {
      final id = await accountId();
      await keptBefore(_checkout(token, owner: id));
      expect(await offered(), isNotNull);
      app.api.reply('POST', '/client/auth/logout', null, status: 204);
      await app.container.read(sessionControllerProvider.notifier).signOut();
      await settle();
      expect(app.container.read(unfinishedCheckoutProvider), isNull);
      expect(await stored(), isNull);
    });

    test('nothing is dropped while the session cannot be read', () async {
      await keptBefore(_checkout(token, owner: 7));
      app.api.problem('GET', '/store/v1/me', 500, 'INTERNAL_ERROR');
      await app.storeSession(AccountFamily.store);
      expect(await offered(), isNull);
      expect(await stored(), isNotNull);
    });

    test('a payment page noted while the record is still being read is not lost', () async {
      final slow = _SlowRead();
      final app = TestApp(
        overrides: [unfinishedCheckoutStoreProvider.overrideWithValue(SecureUnfinishedCheckoutStore(slow))],
      );
      await SecureUnfinishedCheckoutStore(slow.memory).keep(_checkout(token));
      app.watch(unfinishedCheckoutProvider);
      await settle();
      final noting = app.container.read(unfinishedCheckoutProvider.notifier).paymentStarted(token);
      await settle();
      slow.first.complete();
      await noting;
      await settle();
      expect(app.container.read(unfinishedCheckoutProvider)!.paymentStarted, isTrue);
    });

    test('a new record is not replaced by the older one that was still being read', () async {
      await keptBefore(_checkout('old'));
      app.watch(unfinishedCheckoutProvider);
      await app.container.read(unfinishedCheckoutProvider.notifier).keep(_checkout('new'));
      await settle();
      expect(app.container.read(unfinishedCheckoutProvider)!.token, 'new');
    });
  });
}
