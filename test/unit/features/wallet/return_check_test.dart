import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/notifications/domain/live_event.dart';
import 'package:imei_hub/features/wallet/application/return_check_controller.dart';
import 'package:imei_hub/features/wallet/application/top_up_controllers.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/domain/return_check.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'samples.dart';

/// Runs [body] with a signed-in retail account and a fake clock that the check reads too.
void _test(String description, void Function(TestApp app, FakeAsync time) body) {
  test(description, () {
    fakeAsync((time) {
      final clock = time.getClock(DateTime.utc(2026, 11, 10, 9));
      final app = TestApp(clock: clock.now);
      app.signIn(AccountFamily.store).ignore();
      time.elapse(const Duration(seconds: 1));
      body(app, time);
    });
  });
}

Map<String, Object?> _open([String status = 'awaiting_payment']) => topUpJson(status: status, kind: 'automatic');

void main() {
  int reads(TestApp app) => app.api.sent('GET', topUpRoute).length;

  void start(TestApp app, FakeAsync time) {
    app.watch(returnCheckProvider(42));
    time.elapse(Duration.zero);
    time.flushMicrotasks();
  }

  ReturnCheck state(TestApp app) => app.container.read(returnCheckProvider(42));

  void pass(FakeAsync time, int seconds) => time.elapse(Duration(seconds: seconds));

  void setActive(TestApp app, FakeAsync time, {required bool active}) {
    app.container.read(appActiveProvider.notifier).report(active: active);
    time.elapse(Duration.zero);
  }

  _test('reads at once, then every 5 seconds, and every 15 seconds in review', (app, time) {
    app.api.reply('GET', topUpRoute, _open());
    app.api.reply('GET', topUpRoute, _open());
    app.api.reply('GET', topUpRoute, _open('in_review'));
    start(app, time);
    expect(reads(app), 1);
    expect(state(app), isA<AwaitingPayment>());
    pass(time, 4);
    expect(reads(app), 1);
    pass(time, 1);
    expect(reads(app), 2);
    pass(time, 5);
    expect(reads(app), 3);
    expect(state(app), isA<PaymentInReview>());
    pass(time, 14);
    expect(reads(app), 3);
    pass(time, 1);
    expect(reads(app), 4);
  });

  _test('"check again" starts the two minutes again once they ran out, and not before', (app, time) {
    app.api.reply('GET', topUpRoute, _open());
    start(app, time);
    pass(time, 3);
    void again() => app.container.read(returnCheckProvider(42).notifier).checkAgain();
    again();
    time.elapse(Duration.zero);
    expect(reads(app), 1, reason: 'the check still runs');
    pass(time, 130);
    expect(state(app), isA<CheckTimedOut>());
    final before = reads(app);
    again();
    time.elapse(Duration.zero);
    expect(state(app), isA<AwaitingPayment>());
    expect(reads(app), before + 1);
    pass(time, 5);
    expect(reads(app), before + 2);
    pass(time, 120);
    expect(state(app), isA<CheckTimedOut>());
  });

  _test('"check again" keeps to a Retry-After', (app, time) {
    app.api.problem('GET', topUpRoute, 429, 'RATE_LIMITED', headers: {'retry-after': '600'});
    app.api.reply('GET', topUpRoute, _open());
    start(app, time);
    expect(state(app), isA<CheckTimedOut>());
    app.container.read(returnCheckProvider(42).notifier).checkAgain();
    pass(time, 599);
    expect(reads(app), 1);
    pass(time, 1);
    expect(reads(app), 2);
  });

  _test('never asks sooner than Retry-After', (app, time) {
    app.api.problem('GET', topUpRoute, 429, 'RATE_LIMITED', headers: {'retry-after': '30'});
    start(app, time);
    pass(time, 29);
    expect(reads(app), 1);
    pass(time, 1);
    expect(reads(app), 2);
    expect(state(app), isA<AwaitingPayment>());
  });

  _test('a short Retry-After does not make it faster', (app, time) {
    app.api.problem('GET', topUpRoute, 503, 'MAINTENANCE', headers: {'retry-after': '2'});
    start(app, time);
    pass(time, 4);
    expect(reads(app), 1);
    pass(time, 1);
    expect(reads(app), 2);
  });

  _test('another failure waits for the next read', (app, time) {
    app.api.problem('GET', topUpRoute, 500, 'INTERNAL_ERROR');
    app.api.reply('GET', topUpRoute, _open('credited'));
    start(app, time);
    expect(state(app), isA<AwaitingPayment>());
    pass(time, 5);
    expect(state(app), isA<PaymentCredited>());
  });

  _test('stops when the money arrived, and reads the wallet and the list again', (app, time) {
    app.api.reply('GET', walletRoute, walletJson());
    app.api.example('GET', topUpsRoute);
    app.watch(walletProvider);
    app.watch(latestTopUpsProvider);
    app.api.reply('GET', topUpRoute, _open('credited'));
    start(app, time);
    pass(time, 1);
    expect((state(app) as PaymentCredited).arrived, Money.parse('50', 'USD'));
    expect(app.api.sent('GET', walletRoute), hasLength(2));
    expect(app.api.sent('GET', topUpsRoute), hasLength(2));
    pass(time, 300);
    expect(reads(app), 1);
  });

  _test('stops on a rejection with its reason, and on a cancellation', (app, time) {
    app.api.reply('GET', topUpRoute, topUpJson(status: 'rejected', changes: {'rejectionReason': 'Wrong amount.'}));
    start(app, time);
    expect((state(app) as PaymentRejected).reason, 'Wrong amount.');
    app.api.reply('GET', '/store/v1/me/wallet/top-ups/{id}', _open('cancelled'));
    app.watch(returnCheckProvider(43));
    pass(time, 1);
    expect(app.container.read(returnCheckProvider(43)), isA<PaymentCancelled>());
    pass(time, 300);
    expect(reads(app), 2);
  });

  _test('says after two minutes that nothing came, and asks every 15 seconds from then on', (app, time) {
    app.api.reply('GET', walletRoute, walletJson());
    app.watch(walletProvider);
    app.api.reply('GET', topUpRoute, _open());
    start(app, time);
    pass(time, 119);
    expect(state(app), isA<AwaitingPayment>());
    pass(time, 1);
    expect(reads(app), 25);
    expect(state(app), isA<CheckTimedOut>());
    pass(time, 14);
    expect(reads(app), 25);
    pass(time, 46);
    expect(reads(app), 29);
    expect(state(app), isA<CheckTimedOut>());
    expect(app.api.sent('GET', walletRoute), hasLength(2));
  });

  _test('money that arrives after the two minutes is shown, also to who never left the app', (app, time) {
    app.api.reply('GET', walletRoute, walletJson());
    app.watch(walletProvider);
    app.api.reply('GET', topUpRoute, _open());
    start(app, time);
    pass(time, 200);
    expect(state(app), isA<CheckTimedOut>());
    app.api.reply('GET', topUpRoute, _open('credited'));
    pass(time, 15);
    expect(state(app), isA<PaymentCredited>());
    expect(app.api.sent('GET', walletRoute), hasLength(3));
    final all = reads(app);
    pass(time, 300);
    expect(reads(app), all);
  });

  _test('a payment that is confirmed after the two minutes is told, with two minutes of its own', (app, time) {
    app.api.reply('GET', topUpRoute, _open());
    start(app, time);
    pass(time, 120);
    expect(state(app), isA<CheckTimedOut>());
    app.api.reply('GET', topUpRoute, _open('in_review'));
    pass(time, 15);
    expect(state(app), isA<PaymentInReview>());
    pass(time, 119);
    expect(state(app), isA<PaymentInReview>());
    pass(time, 1);
    expect(state(app), isA<CheckTimedOut>());
    // The same answer again is no news.
    pass(time, 60);
    expect(state(app), isA<CheckTimedOut>());

    setActive(app, time, active: false);
    app.api.problem('GET', topUpRoute, 500, 'INTERNAL_ERROR');
    setActive(app, time, active: true);
    expect(state(app), isA<PaymentInReview>());
  });

  _test('a wait past the two minutes ends the check at once', (app, time) {
    app.api.problem('GET', topUpRoute, 429, 'RATE_LIMITED', headers: {'retry-after': '600'});
    start(app, time);
    expect(state(app), isA<CheckTimedOut>());
  });

  _test('a top-up that is not there is not available', (app, time) {
    app.api.problem('GET', topUpRoute, 404, 'NOT_FOUND');
    start(app, time);
    expect(state(app), isA<TopUpNotAvailable>());
    pass(time, 300);
    expect(reads(app), 1);
  });

  _test('reads nothing while the app is away, and at once when it comes back', (app, time) {
    app.api.reply('GET', topUpRoute, _open());
    start(app, time);
    setActive(app, time, active: false);
    pass(time, 300);
    expect(reads(app), 1);
    expect(state(app), isA<AwaitingPayment>());

    setActive(app, time, active: true);
    expect(reads(app), 2);
    pass(time, 5);
    expect(reads(app), 3);
  });

  _test('starts waiting for the app to come to the front', (app, time) {
    app.api.reply('GET', topUpRoute, _open());
    app.container.read(appActiveProvider.notifier).report(active: false);
    start(app, time);
    expect(reads(app), 0);
    setActive(app, time, active: true);
    expect(reads(app), 1);
  });

  _test('coming back does not break a Retry-After', (app, time) {
    app.api.problem('GET', topUpRoute, 429, 'RATE_LIMITED', headers: {'retry-after': '60'});
    start(app, time);
    setActive(app, time, active: false);
    pass(time, 10);
    setActive(app, time, active: true);
    expect(reads(app), 1);
    pass(time, 49);
    expect(reads(app), 1);
    pass(time, 1);
    expect(reads(app), 2);
  });

  _test('a check that ran out of time starts again when the app comes back', (app, time) {
    app.api.reply('GET', topUpRoute, _open());
    start(app, time);
    pass(time, 120);
    expect(state(app), isA<CheckTimedOut>());
    expect(reads(app), 25);

    app.api.reply('GET', topUpRoute, _open('credited'));
    setActive(app, time, active: false);
    setActive(app, time, active: true);
    expect(reads(app), 26);
    expect(state(app), isA<PaymentCredited>());
  });

  _test('a check that starts again has its two minutes again', (app, time) {
    app.api.reply('GET', topUpRoute, _open());
    start(app, time);
    pass(time, 120);
    setActive(app, time, active: false);
    setActive(app, time, active: true);
    expect(state(app), isA<AwaitingPayment>());
    expect(reads(app), 26);
    pass(time, 119);
    expect(state(app), isA<AwaitingPayment>());
    pass(time, 1);
    expect(state(app), isA<CheckTimedOut>());
  });

  _test('after the two minutes a live event about money asks at once', (app, time) {
    app.api.reply('GET', topUpRoute, _open());
    start(app, time);
    pass(time, 120);
    expect(state(app), isA<CheckTimedOut>());
    app.container.read(liveBusProvider).add(const LiveNotice(category: 'wallet'));
    pass(time, 3);
    expect(reads(app), 26);
    expect(state(app), isA<CheckTimedOut>());
    app.api.reply('GET', topUpRoute, _open('credited'));
    app.container.read(liveBusProvider).add(const LiveNotice(category: 'payment'));
    pass(time, 1);
    expect(reads(app), 27);
    expect(state(app), isA<PaymentCredited>());
    app.container.read(liveBusProvider).add(const LiveNotice(category: 'wallet'));
    pass(time, 30);
    expect(reads(app), 27);
  });

  _test('the time does not run out while the app is away', (app, time) {
    final answer = Completer<FakeReply>();
    app.api.on('GET', topUpRoute, (_) => answer.future);
    start(app, time);
    setActive(app, time, active: false);
    pass(time, 125);
    app.api.reply('GET', topUpRoute, _open('credited'));
    answer.complete(FakeReply(200, _open()));
    time.elapse(Duration.zero);
    expect(state(app), isA<AwaitingPayment>());

    setActive(app, time, active: true);
    expect(reads(app), 2);
    expect(state(app), isA<PaymentCredited>());
  });

  _test('coming back does not start a check again that the API asked to leave for longer', (app, time) {
    app.api.problem('GET', topUpRoute, 429, 'RATE_LIMITED', headers: {'retry-after': '600'});
    start(app, time);
    setActive(app, time, active: false);
    setActive(app, time, active: true);
    expect(state(app), isA<CheckTimedOut>());
    pass(time, 599);
    expect(reads(app), 1);
    pass(time, 1);
    expect(reads(app), 2);
    expect(state(app), isA<CheckTimedOut>());
  });

  _test('a sign-out on the way ends it', (app, time) {
    final answer = Completer<FakeReply>();
    app.api.on('GET', topUpRoute, (_) => answer.future);
    start(app, time);
    signOut(app).ignore();
    pass(time, 1);
    answer.complete(FakeReply(200, _open('credited')));
    pass(time, 300);
    expect(state(app), isA<TopUpNotAvailable>());
    expect(reads(app), 1);
  });

  _test('nothing is read once the screen is gone', (app, time) {
    app.api.reply('GET', topUpRoute, _open());
    final screen = app.container.listen(returnCheckProvider(42), (_, _) {});
    pass(time, 1);
    screen.close();
    pass(time, 60);
    expect(reads(app), 1);
  });

  test('a merchant account reads nothing', () {
    fakeAsync((time) {
      final app = TestApp();
      app.signIn(AccountFamily.client).ignore();
      time.elapse(const Duration(seconds: 1));
      start(app, time);
      pass(time, 60);
      expect(state(app), isA<TopUpNotAvailable>());
      expect(reads(app), 0);
    });
  });
}
