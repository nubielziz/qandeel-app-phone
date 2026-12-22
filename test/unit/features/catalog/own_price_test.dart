import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/catalog/application/own_price_controllers.dart';
import 'package:imei_hub/features/catalog/domain/own_price.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/notifications/domain/live_event.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';

const _route = '/client/services';

Map<String, dynamic> _row(int id, [String? price]) => {
  ...(contractRoute('GET', _route).example! as List).first as Map<String, dynamic>,
  'id': id,
  'price': price ?? '$id.5000',
  'currency': 'USD',
};

/// Answers with the asked ids, without those in [missing].
FakeReply _prices(SentRequest request, {Set<int> missing = const {}, String? price}) {
  final ids = request.query['ids']!.single.split(',').map(int.parse).where((id) => !missing.contains(id));
  final rows = [for (final id in ids) _row(id, price)];
  return FakeReply(200, rows, {'x-total-count': '${rows.length}'});
}

OwnPriceState _own(String amount) => OwnPriceState.own(Money.parse(amount, 'USD'));

void main() {
  late TestApp app;

  List<SentRequest> reads() => app.api.sent('GET', _route);

  OwnPriceState price(int id) => app.container.read(ownPriceProvider(id));

  ProviderSubscription<OwnPriceState> card(int id) => app.container.listen(ownPriceProvider(id), (_, _) {});

  setUp(() => app = TestApp());

  group('a guest and a retail account', () {
    test('see the public price at once and nothing is read', () async {
      card(3);
      await pumpEventQueue();
      expect(price(3), const OwnPriceState.public());
      expect(app.container.read(publicPricesShownProvider), isTrue);

      await app.signIn(AccountFamily.store);
      await pumpEventQueue();
      expect(price(3), const OwnPriceState.public());
      expect(app.container.read(publicPricesShownProvider), isTrue);
      await app.container.read(ownPricesProvider.notifier).refresh();
      expect(reads(), isEmpty);
    });
  });

  group('a merchant', () {
    test('never sees the public price, from the start of the app on', () async {
      app.api.reply(
        'GET',
        '/client/auth/me',
        contractRoute('GET', '/client/auth/me').example,
        headers: {'x-csrf-token': 'csrf-1'},
      );
      app.api.on('GET', _route, _prices);
      await app.storeSession(AccountFamily.client);
      final seen = <OwnPriceState>[];
      final shown = <bool>[];
      app.container.listen(ownPriceProvider(3), (_, next) => seen.add(next), fireImmediately: true);
      app.container.listen(publicPricesShownProvider, (_, next) => shown.add(next), fireImmediately: true);
      await pumpEventQueue();
      expect(seen, [const OwnPriceState.pending(), _own('3.5')]);
      expect(shown, everyElement(isFalse));
    });

    test('has one call for the ids of one turn, each once and ascending', () async {
      app.api.on('GET', _route, _prices);
      await app.signIn(AccountFamily.client);
      for (final id in [7, 3, 5, 3]) {
        card(id);
      }
      expect(price(7), const OwnPriceState.pending());
      await pumpEventQueue();
      expect(reads().single.query, {
        'ids': ['3,5,7'],
        '_start': ['0'],
        '_end': ['3'],
      });
      expect(price(7), _own('7.5'));
      expect(price(7).allowsBuying, isTrue);
    });

    test('reads at most 100 ids a call', () async {
      app.api.on('GET', _route, _prices);
      await app.signIn(AccountFamily.client);
      for (var id = 130; id >= 1; id--) {
        card(id);
      }
      await pumpEventQueue();
      expect([for (final read in reads()) read.query['ids']!.single.split(',').length], [100, 30]);
      expect(reads().first.query['ids']!.single, startsWith('1,2,3,'));
      expect(price(130), _own('130.5'));
    });

    test('cannot buy a service the answer leaves out or prices badly', () async {
      app.api.on('GET', _route, (request) {
        return FakeReply(200, [_row(3), _row(5, '')], {'x-total-count': '2'});
      });
      await app.signIn(AccountFamily.client);
      for (final id in [3, 4, 5]) {
        card(id);
      }
      await pumpEventQueue();
      expect(price(3), _own('3.5'));
      expect(price(4), const OwnPriceState.unavailable());
      expect(price(5), const OwnPriceState.unavailable());
      expect(price(4).allowsBuying, isFalse);
    });

    test('sees no price after a failed read, and another try only 10 seconds later', () {
      fakeAsync((time) {
        app = TestApp(clock: () => DateTime.utc(2026).add(time.elapsed));
        app.api.problem('GET', _route, 500, 'INTERNAL_ERROR');
        app.api.on('GET', _route, _prices);
        app.signIn(AccountFamily.client).ignore();
        time.flushMicrotasks();
        var shown = card(7);
        time.elapse(const Duration(seconds: 1));
        expect(price(7), const OwnPriceState.failed());
        expect(price(7).allowsBuying, isTrue);

        // The card leaves the screen and comes back.
        void comeBack() {
          shown.close();
          time.elapse(Duration.zero);
          shown = card(7);
          time.elapse(const Duration(milliseconds: 1));
        }

        time.elapse(const Duration(seconds: 7));
        comeBack();
        expect(reads(), hasLength(1));
        time.elapse(const Duration(seconds: 2));
        comeBack();
        expect(reads(), hasLength(2));
        expect(price(7), _own('7.5'));
      });
    });

    test('keeps a price for 5 minutes, and keeps showing it when the next read fails', () {
      fakeAsync((time) {
        app = TestApp(clock: () => DateTime.utc(2026).add(time.elapsed));
        app.api.on('GET', _route, _prices);
        app.signIn(AccountFamily.client).ignore();
        time.flushMicrotasks();
        var shown = card(7);
        time.elapse(const Duration(seconds: 1));

        void comeBack() {
          shown.close();
          time.elapse(Duration.zero);
          shown = card(7);
          time.elapse(const Duration(milliseconds: 1));
        }

        time.elapse(const Duration(minutes: 4, seconds: 50));
        comeBack();
        expect(reads(), hasLength(1));

        app.api.problem('GET', _route, 500, 'INTERNAL_ERROR');
        time.elapse(const Duration(seconds: 20));
        comeBack();
        expect(reads(), hasLength(2));
        expect(price(7), _own('7.5'));
      });
    });

    test('reads the shown prices again after a price event, not after another one', () {
      fakeAsync((time) {
        app = TestApp(clock: () => DateTime.utc(2026).add(time.elapsed));
        app.api.on('GET', _route, _prices);
        app.signIn(AccountFamily.client).ignore();
        time.flushMicrotasks();
        card(3);
        final gone = card(7);
        time.elapse(const Duration(seconds: 1));
        gone.close();
        time.elapse(Duration.zero);

        final bus = app.container.read(liveBusProvider)..add(const LiveNotice(category: 'order'));
        time.elapse(const Duration(seconds: 5));
        expect(reads(), hasLength(1));

        app.api.on('GET', _route, (request) => _prices(request, price: '1.0000'));
        bus.add(const LiveNotice(category: 'price'));
        time.elapse(const Duration(seconds: 5));
        expect(reads().last.query['ids'], ['3']);
        expect(price(3), _own('1'));
      });
    });

    test('reads the shown prices again when the person asks, and waits for the answer', () async {
      app.api
        ..on('GET', _route, (request) => _prices(request, price: '3.0000'))
        ..on('GET', _route, (request) => _prices(request, price: '4.0000'));
      await app.signIn(AccountFamily.client);
      card(3);
      card(5).close();
      await pumpEventQueue();
      expect(price(3), _own('3.0000'));

      final refreshing = app.container.read(ownPricesProvider.notifier).refresh();
      expect(price(3), _own('3.0000'), reason: 'it stays until the answer is there');
      await refreshing;
      expect(price(3), _own('4.0000'));
      expect(reads(), hasLength(2));
      expect(reads().last.query['ids'], ['3']);
    });

    test('drops an answer that was on its way when the prices changed', () {
      fakeAsync((time) {
        app = TestApp(clock: () => DateTime.utc(2026).add(time.elapsed));
        final late = Completer<FakeReply>();
        SentRequest? first;
        app.api.on('GET', _route, (request) {
          first = request;
          return late.future;
        });
        app.api.on('GET', _route, (request) => _prices(request, price: '2.0000'));
        app.signIn(AccountFamily.client).ignore();
        time.flushMicrotasks();
        card(3);
        time.elapse(const Duration(seconds: 1));
        app.container.read(liveBusProvider).add(const LiveNotice(category: 'price'));
        time.elapse(const Duration(seconds: 5));
        expect(price(3), _own('2'));
        late.complete(_prices(first!, price: '9.0000'));
        time.elapse(const Duration(seconds: 1));
        expect(price(3), _own('2'));
      });
    });

    test('takes no price over a sign-out, also one that was still being read', () async {
      final late = Completer<FakeReply>();
      SentRequest? first;
      app.api.on('GET', _route, (request) {
        first = request;
        return late.future;
      });
      app.api.on('GET', _route, (request) => _prices(request, price: '2.0000'));
      app.api.on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
      await app.signIn(AccountFamily.client);
      card(3);
      await pumpEventQueue();

      await app.container.read(sessionControllerProvider.notifier).signOut();
      await pumpEventQueue();
      expect(price(3), const OwnPriceState.public());
      late.complete(_prices(first!, price: '9.0000'));
      await pumpEventQueue();
      expect(price(3), const OwnPriceState.public());

      final seen = <OwnPriceState>[];
      app.container.listen(ownPriceProvider(3), (_, next) => seen.add(next));
      await app.signIn(AccountFamily.client, account: {'id': 99});
      await pumpEventQueue();
      expect(seen, isNot(contains(_own('9'))));
      expect(price(3), _own('2'));
    });

    test('forgets the prices of the account before', () async {
      app.api.on('GET', _route, _prices);
      await app.signIn(AccountFamily.client);
      card(3);
      await pumpEventQueue();
      expect(price(3), _own('3.5'));

      app.api.on('GET', _route, (request) => _prices(request, price: '8.0000'));
      final seen = <OwnPriceState>[];
      app.container.listen(ownPriceProvider(3), (_, next) => seen.add(next));
      await app.signIn(AccountFamily.client, account: {'id': 99});
      await pumpEventQueue();
      expect(seen, [const OwnPriceState.pending(), _own('8')]);
    });

    test('shows no price while the session cannot be read', () async {
      app.api.on('GET', '/client/auth/me', (_) => FakeReply.unreachable());
      await app.storeSession(AccountFamily.client);
      card(3);
      await pumpEventQueue();
      expect(price(3), const OwnPriceState.failed());
      expect(app.container.read(publicPricesShownProvider), isFalse);
      expect(reads(), isEmpty);
    });
  });
}
