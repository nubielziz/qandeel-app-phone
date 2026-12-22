import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/notifications/application/notification_feed.dart';
import 'package:imei_hub/features/notifications/application/unread_count_controller.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'inbox_harness.dart';

const _storeCount = '$storeInbox/unread-count';
const _clientCount = '$clientInbox/unread-count';
const _minute = Duration(minutes: 1);
const _moment = Duration(milliseconds: 1);

/// The app on fake time, signed in, with the feed listened to as the app does.
final class _Harness {
  _Harness(this.time, {AccountFamily family = AccountFamily.store})
    : path = family.isMerchant ? _clientCount : _storeCount {
    final clock = time.getClock(DateTime.utc(2026, 12, 7));
    app = TestApp(clock: () => clock.now().subtract(_setBack));
    streams = Streams(app);
    answer(3);
    app.signIn(family).ignore();
    settle();
    app.watch(notificationFeedProvider);
    settle();
  }

  final FakeAsync time;
  late final TestApp app;
  late final Streams streams;
  ProviderSubscription<int?>? _badge;
  Duration _setBack = Duration.zero;

  /// The count route of the account that signed in first.
  final String path;

  void answer(int unread) => app.api.reply('GET', path, {'unread': unread});

  void fail(int status, {String code = 'INTERNAL_ERROR', Map<String, String> headers = const {}}) =>
      app.api.problem('GET', path, status, code, headers: headers);

  /// Lets everything run that does not wait for the time to pass.
  void settle() => time.elapse(Duration.zero);

  void listen() {
    _badge = app.container.listen(unreadCountProvider, (_, _) {});
    settle();
  }

  void leave() {
    _badge!.close();
    settle();
  }

  int? get count => app.container.read(unreadCountProvider);
  int get reads => app.api.sent('GET', path).length;

  void wait(Duration duration) => time.elapse(duration);

  /// Someone corrects the device's clock: it now shows an earlier time.
  void setClockBack(Duration by) => _setBack += by;

  /// Waits with the stream connected: the API keeps it alive with heartbeats.
  void waitLive(Duration duration) {
    var left = duration;
    const beat = Duration(seconds: 15);
    for (; left > beat; left -= beat) {
      time.elapse(beat);
      streams.send('hb', 1);
      settle();
    }
    time.elapse(left);
  }

  void frame(void Function() send) {
    send();
    settle();
  }

  void active(bool active) {
    app.container.read(appActiveProvider.notifier).report(active: active);
    settle();
  }

  Future<void> refresh() {
    final done = app.container.read(unreadCountProvider.notifier).refresh();
    settle();
    return done;
  }
}

void _run(void Function(_Harness harness) body, {AccountFamily family = AccountFamily.store}) =>
    fakeAsync((time) => body(_Harness(time, family: family)));

void main() {
  test('reads at once when somebody listens, then once a minute', () {
    _run((h) {
      expect(h.reads, 0);
      h.listen();
      expect((h.count, h.reads), (3, 1));
      h.wait(_minute - _moment);
      expect(h.reads, 1);
      h.wait(_moment);
      expect(h.reads, 2);
      h.wait(_minute);
      expect(h.reads, 3);
    });
  });

  test('each family asks its own route', () {
    _run(family: AccountFamily.client, (h) {
      h.listen();
      expect(h.reads, 1);
      expect(h.app.api.sent('GET', _storeCount), isEmpty);
    });
  });

  test('takes a count of the stream as the truth and starts the minute again', () {
    _run((h) {
      h.listen();
      h.wait(const Duration(seconds: 40));
      final seen = <int?>[];
      h.app.container.listen(unreadCountProvider, (_, count) => seen.add(count));
      h.frame(() => h.streams.send('unread.changed', {'unread': 9}));
      h.frame(() => h.streams.send('unread.changed', {'unread': 9}));
      expect(h.count, 9);
      expect(seen, [9]);
      h.frame(() => h.streams.created(itemJson(1), unread: 10));
      expect(h.count, 10);
      h.frame(() => h.streams.read(ids: [1], unread: 250));
      expect(h.count, 100);
      h.wait(_minute - _moment);
      expect(h.reads, 1);
      h.wait(_moment);
      expect(h.reads, 2);
    });
  });

  test('a count told while a request is running is newer than its answer', () {
    _run((h) {
      final answer = Completer<FakeReply>();
      h.app.api.on('GET', _storeCount, (_) => answer.future);
      // The first answer of the harness is used up by the first listener.
      h.listen();
      h.refresh();
      h.frame(() => h.streams.send('unread.changed', {'unread': 9}));
      answer.complete(FakeReply(200, {'unread': 1}));
      h.settle();
      expect((h.count, h.reads), (9, 2));
    });
  });

  test('stops asking when nobody listens, and keeps the floor for the next listener', () {
    _run((h) {
      h.listen();
      h.leave();
      h.wait(const Duration(minutes: 5));
      expect(h.reads, 1);
      h.listen();
      expect((h.count, h.reads), (3, 2));
      h.wait(const Duration(seconds: 20));
      h.leave();
      h.listen();
      expect(h.reads, 2);
      h.wait(const Duration(seconds: 40));
      expect(h.reads, 3);
    });
  });

  test('asks nothing while the app is away, and at once on return when the minute has passed', () {
    _run((h) {
      h.active(false);
      h.listen();
      h.wait(const Duration(minutes: 10));
      expect(h.reads, 0);
      h.active(true);
      expect(h.reads, 1);

      h.wait(const Duration(seconds: 20));
      h.active(false);
      h.active(true);
      expect(h.reads, 1);
      h.wait(const Duration(seconds: 40));
      expect(h.reads, 2);

      h.active(false);
      h.wait(const Duration(minutes: 5));
      expect(h.reads, 2);
      h.active(true);
      expect(h.reads, 3);
    });
  });

  group('after an action', () {
    test('asks at once inside the minute, which starts again', () {
      _run((h) {
        h.listen();
        h.wait(const Duration(seconds: 10));
        h.answer(0);
        h.refresh();
        expect((h.count, h.reads), (0, 2));
        h.wait(_minute - _moment);
        expect(h.reads, 2);
        h.wait(_moment);
        expect(h.reads, 3);
      });
    });

    test('never runs two requests at once, and asks once more for what came meanwhile', () {
      _run((h) {
        h.listen();
        final first = Completer<FakeReply>();
        h.app.api.on('GET', _storeCount, (_) => first.future);
        h.app.api.reply('GET', _storeCount, {'unread': 1});
        var done = 0;
        h.refresh().then((_) => done++);
        h.refresh().then((_) => done++);
        h.refresh().then((_) => done++);
        expect(h.reads, 2);
        first.complete(FakeReply(200, {'unread': 5}));
        h.settle();
        expect((h.count, h.reads, done), (1, 3, 3));
      });
    });

    test('is not followed by a poll that fell due while it ran', () {
      _run((h) {
        h.listen();
        h.wait(const Duration(seconds: 59));
        final answer = Completer<FakeReply>();
        h.app.api.on('GET', _storeCount, (_) => answer.future);
        h.refresh();
        h.wait(const Duration(seconds: 5));
        answer.complete(FakeReply(200, {'unread': 1}));
        h.settle();
        expect((h.count, h.reads), (1, 2));
      });
    });

    test('asks even while the app is away', () {
      _run((h) {
        h.active(false);
        h.listen();
        h.refresh();
        expect(h.reads, 1);
      });
    });
  });

  group('a failure', () {
    test('of a rate limit waits as long as the API asks, also after an action', () {
      _run((h) {
        h.listen();
        h.fail(429, code: 'RATE_LIMITED', headers: {'retry-after': '300'});
        h.refresh();
        h.refresh();
        expect((h.count, h.reads), (3, 2));
        h.wait(const Duration(minutes: 5) - _moment);
        expect(h.reads, 2);
        h.answer(1);
        h.wait(_moment);
        expect((h.count, h.reads), (1, 3));
      });
    });

    test('of a rate limit waits at least a minute and at most ten', () {
      _run((h) {
        h.listen();
        h.fail(429, code: 'RATE_LIMITED', headers: {'retry-after': '5'});
        h.refresh();
        h.wait(_minute - _moment);
        expect(h.reads, 2);
        h.fail(429, code: 'RATE_LIMITED', headers: {'retry-after': '86400'});
        h.wait(_moment);
        expect(h.reads, 3);
        h.answer(1);
        h.wait(const Duration(minutes: 10) - _moment);
        expect(h.reads, 3);
        h.wait(_moment);
        expect(h.reads, 4);
      });
    });

    test('keeps the count and doubles the wait up to ten minutes, until an answer', () {
      _run((h) {
        h.listen();
        h.fail(500);
        h.wait(_minute);
        expect((h.count, h.reads), (3, 2));
        var expected = 2;
        for (final minutes in [1, 2, 4, 8, 10, 10]) {
          h.wait(Duration(minutes: minutes) - _moment);
          expect(h.reads, expected, reason: 'before $minutes min');
          h.wait(_moment);
          expect(h.reads, ++expected, reason: 'after $minutes min');
        }
        h.answer(2);
        h.wait(const Duration(minutes: 10));
        expect((h.count, h.reads), (2, ++expected));
        h.wait(_minute);
        expect(h.reads, ++expected);
      });
    });

    for (final status in [500, 429]) {
      for (final by in const [Duration(milliseconds: 5), Duration(hours: 3)]) {
        test('$status does not end the polling when the clock is set back $by during its wait', () {
          _run((h) {
            h.listen();
            h.fail(status);
            h.refresh();
            h.answer(1);
            h.setClockBack(by);
            h.wait(_minute);
            expect((h.count, h.reads), (1, 3));
            h.wait(_minute);
            expect(h.reads, 4);
          });
        });
      }
    }

    test('that is over holds nothing back when the clock is set back later', () {
      _run((h) {
        h.listen();
        h.fail(500);
        h.refresh();
        h.answer(1);
        h.wait(_minute);
        h.setClockBack(const Duration(hours: 3));
        h.answer(0);
        h.refresh();
        expect((h.count, h.reads), (0, 4));
      });
    });

    test('of an answer without a count keeps the last one', () {
      _run((h) {
        h.listen();
        h.app.api.reply('GET', _storeCount, {'unread': 'many'});
        h.refresh();
        expect((h.count, h.reads), (3, 2));
      });
    });

    test('of a refusal stops until the stream brings a count', () {
      _run((h) {
        h.listen();
        h.fail(403, code: 'RANK_NOT_ALLOWED');
        h.waitLive(const Duration(minutes: 31));
        h.refresh();
        expect((h.count, h.reads), (3, 2));
        h.answer(4);
        h.frame(() => h.streams.send('unread.changed', {'unread': 2}));
        expect(h.count, 2);
        h.wait(_minute);
        expect((h.count, h.reads), (4, 3));
      });
    });
  });

  test('a refusal of the network the phone was in is over at the next return', () {
    _run((h) {
      h.listen();
      h.fail(403, code: 'HTTP_403');
      h.wait(_minute);
      h.wait(const Duration(minutes: 5));
      expect((h.count, h.reads), (3, 2));
      h.answer(0);
      h
        ..active(false)
        ..active(true)
        ..wait(_minute);
      expect(h.count, 0);
      h.refresh();
      expect(h.count, 0);
    });
  });

  group('the live stream', () {
    test('slows the reads to five minutes while open, and they are a minute apart again after it closes', () {
      _run((h) {
        h.listen();
        h.frame(h.streams.ready);
        h.waitLive(const Duration(minutes: 5) - _moment);
        expect(h.reads, 1);
        h.waitLive(_moment);
        expect(h.reads, 2);
        h.waitLive(const Duration(minutes: 5));
        expect(h.reads, 3);

        h.frame(() => h.streams.send('bye', {'reason': 'shutdown'}));
        h.wait(_minute - _moment);
        expect(h.reads, 3);
        h.wait(_moment);
        expect(h.reads, 4);
      });
    });

    test('that closes after the minute has passed makes it read at once', () {
      _run((h) {
        h.listen();
        h.frame(h.streams.ready);
        h.waitLive(const Duration(minutes: 3));
        expect(h.reads, 1);
        h.frame(() => h.streams.send('bye', {'reason': 'shutdown'}));
        h.settle();
        expect(h.reads, 2);
      });
    });

    test('keeps the next read five minutes after its latest count', () {
      _run((h) {
        h.frame(h.streams.ready);
        h.listen();
        h.waitLive(const Duration(minutes: 4));
        h.frame(() => h.streams.send('unread.changed', {'unread': 1}));
        h.waitLive(const Duration(minutes: 4));
        expect(h.reads, 1);
        h.waitLive(_minute);
        expect(h.reads, 2);
      });
    });
  });

  test('another account starts unknown, and no answer of the one before reaches it', () {
    _run((h) {
      h.listen();
      final late = Completer<FakeReply>();
      h.app.api.on('GET', _storeCount, (_) => late.future);
      h.refresh();

      answerSignOut(h.app);
      h.app.container.read(sessionControllerProvider.notifier).signOut().ignore();
      h.settle();
      expect(h.count, isNull);
      h.wait(const Duration(minutes: 5));
      expect(h.reads, 2);

      final next = Completer<FakeReply>();
      h.app.api.on('GET', _clientCount, (_) => next.future);
      h.app.signIn(AccountFamily.client, account: {'id': 99}).ignore();
      h.settle();
      late.complete(FakeReply(200, {'unread': 50}));
      h.settle();
      expect(h.count, isNull);
      next.complete(FakeReply(200, {'unread': 7}));
      h.settle();
      expect(h.count, 7);
    });
  });

  test('a sign-out while nobody listens leaves nothing for the next account', () {
    _run((h) {
      h.listen();
      h.leave();
      answerSignOut(h.app);
      h.app.container.read(sessionControllerProvider.notifier).signOut().ignore();
      h.settle();
      h.app.api.on('GET', _clientCount, (_) => Completer<FakeReply>().future);
      h.app.signIn(AccountFamily.client, account: {'id': 99}).ignore();
      h.settle();
      h.listen();
      expect(h.count, isNull);
    });
  });
}
