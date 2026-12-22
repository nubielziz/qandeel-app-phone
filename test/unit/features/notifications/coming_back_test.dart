import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/notifications/application/notification_controllers.dart';
import 'package:imei_hub/features/notifications/application/notification_feed.dart';
import 'package:imei_hub/features/notifications/domain/notification_list.dart';
import 'package:imei_hub/features/orders/application/order_list_controllers.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/support/application/ticket_list_controllers.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'inbox_harness.dart';

const _stream = '/client/stream';
const _me = '/client/auth/me';

/// What a merchant has on screen or in its tabs.
const _reads = ['/client/wallet', '/client/dashboard', '/client/orders', '/client/tickets', clientInbox, _me];

/// The app of a merchant with its tabs open, on fake time.
final class _Phone {
  _Phone(this.time) {
    final clock = time.getClock(DateTime.utc(2026, 12, 7));
    app = TestApp(clock: clock.now);
    streams = Streams(app);
    for (final path in ['/client/wallet', '/client/dashboard', '/client/orders', '/client/tickets']) {
      app.api.example('GET', path);
    }
    answerItems(app, clientInbox, [itemJson(1)]);
    app.signIn(AccountFamily.client).ignore();
    time.elapse(Duration.zero);
    app
      ..watch(notificationFeedProvider)
      ..watch(walletProvider)
      ..watch(orderDashboardProvider)
      ..watch(merchantOrdersProvider)
      ..watch(ticketListProvider)
      ..watch(notificationListProvider(NotificationView.all));
    time.elapse(Duration.zero);
  }

  final FakeAsync time;
  late final TestApp app;
  late final Streams streams;

  void active(bool active) {
    app.container.read(appActiveProvider.notifier).report(active: active);
    time.elapse(Duration.zero);
  }

  /// An hour in another app, and then [then] with some time for what follows.
  void away(void Function() then) {
    active(false);
    time.elapse(const Duration(hours: 1));
    app.api.requests.clear();
    active(true);
    then();
    time.elapse(const Duration(seconds: 10));
  }

  /// How often each list and value was read since [away].
  Map<String, int> get reads => {for (final path in _reads) path: app.api.sent('GET', path).length};
}

void main() {
  void expectReadAgain(_Phone phone) {
    phone.reads.forEach((path, reads) => expect(reads, inInclusiveRange(1, 2), reason: path));
  }

  test('everything is read again at a return, whatever happened to the live stream', () {
    fakeAsync((time) {
      final phone = _Phone(time);
      phone.streams.ready();
      time.elapse(const Duration(seconds: 30));
      phone.away(phone.streams.ready);
      expectReadAgain(phone);
    });
  });

  test('also when the app was left before the stream was open', () {
    fakeAsync((time) {
      final phone = _Phone(time)..away(() {});
      expectReadAgain(phone);
    });
  });

  for (final (status, code) in [(503, 'UNAVAILABLE'), (429, 'RATE_LIMITED'), (403, 'HTTP_403')]) {
    test('also when the stream does not open again: $status', () {
      fakeAsync((time) {
        final phone = _Phone(time);
        phone.streams.ready();
        time.elapse(const Duration(seconds: 30));
        phone.app.api.problem('GET', _stream, status, code, headers: {'retry-after': '60'});
        phone.away(() {});
        expectReadAgain(phone);
      });
    });
  }

  test('and when the stream opens for the first time after minutes of refusals', () {
    fakeAsync((time) {
      final phone = _Phone(time);
      phone.app.api.problem('GET', _stream, 503, 'UNAVAILABLE');
      phone.away(() {});
      time.elapse(const Duration(minutes: 5));

      Stream<String> open() async* {
        yield 'event: ready\ndata: {}\n\n';
        await Completer<void>().future;
      }

      phone.app.api
        ..requests.clear()
        ..on('GET', _stream, (_) => FakeReply.stream(open()));
      // The next try comes within 72 seconds; one that stays silent for 45 seconds is opened again.
      for (var second = 0; second < 80 && phone.app.api.sent('GET', _stream).isEmpty; second++) {
        time.elapse(const Duration(seconds: 1));
      }
      time.elapse(const Duration(seconds: 10));
      expect(phone.reads.values, everyElement(1));
    });
  });

  test('the account is read again when the API says that it changed', () {
    fakeAsync((time) {
      final phone = _Phone(time);
      phone.streams.ready();
      time.elapse(const Duration(seconds: 10));
      final account = contractRoute('GET', _me).example! as Map<String, dynamic>;
      phone.app.api.reply('GET', _me, {...account, 'name': 'Another name'});
      phone.streams.send('bye', {'reason': 'reauth'});
      time.elapse(const Duration(seconds: 3));
      expect(phone.app.container.read(accountProvider)!.name, account['name']);
      phone.streams.ready(resumed: true);
      time.elapse(const Duration(seconds: 1));
      expect(phone.app.container.read(accountProvider)!.name, 'Another name');
    });
  });
}
