import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/account/application/telegram_controllers.dart';
import 'package:imei_hub/features/account/domain/telegram.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';

const _route = '/client/telegram/link';
final _start = DateTime.utc(2026, 12, 8, 10);

Map<String, Object?> _status({bool linked = false, bool available = true, String? username}) => {
  'available': available,
  'linked': linked,
  'username': username,
  'linkedAt': linked ? '2026-12-08T10:00:20.000Z' : null,
};

Map<String, Object?> _link({String code = 'abc', Duration end = const Duration(minutes: 10)}) => {
  'url': 'https://t.me/imei_hub_bot?start=$code',
  'expiresAt': _start.add(end).toIso8601String(),
};

/// The card of a signed-in account under a fake clock.
final class _Card {
  _Card(this.time, {AccountFamily family = AccountFamily.store, ReplyWith? status}) {
    app = TestApp(clock: () => _start.add(time.elapsed + _asleep));
    app.api.on('GET', _route, status ?? (_) => FakeReply(200, _status()));
    app.signIn(family).ignore();
    time.elapse(Duration.zero);
    app.watch(telegramProvider);
    app.watch(telegramActionProvider);
    time.elapse(Duration.zero);
  }

  final FakeAsync time;
  late final TestApp app;
  Duration _asleep = Duration.zero;

  TelegramState? get state => app.container.read(telegramProvider).value;
  Failure? get failure => app.container.read(telegramActionProvider).failure;
  int get reads => app.api.sent('GET', _route).length;

  void answer(Map<String, Object?> status) => app.api.reply('GET', _route, status);

  void connect([Map<String, Object?>? link]) {
    app.api.reply('POST', _route, link ?? _link());
    unawaited(app.container.read(telegramActionProvider.notifier).connect());
    time.elapse(Duration.zero);
  }

  /// The person leaves for Telegram and comes back after [away].
  void comeBack({Duration away = Duration.zero}) {
    final activity = app.container.read(appActiveProvider.notifier)..report(active: false);
    time.elapse(away);
    activity.report(active: true);
    time.elapse(Duration.zero);
  }

  void elapse(Duration duration) => time.elapse(duration);

  /// The phone suspends the app: the clock moves on while the timers stand still.
  void sleep(Duration duration) => _asleep += duration;
}

void main() {
  test('shows the first step, or the connected chat with its name', () {
    fakeAsync((time) {
      expect(_Card(time).state, const TelegramState.start());
      final connected = _Card(
        time,
        family: AccountFamily.client,
        status: (_) => FakeReply(200, _status(linked: true, username: 'zain_hub')),
      );
      expect(
        connected.state,
        TelegramState.connected(username: 'zain_hub', linkedAt: DateTime.utc(2026, 12, 8, 10, 0, 20)),
      );
    });
  });

  test('is not available without a bot, and when the first read fails', () {
    fakeAsync((time) {
      expect(
        _Card(time, status: (_) => FakeReply(200, _status(available: false))).state,
        const TelegramState.unavailable(),
      );
      final failed = _Card(time, status: (_) => problemReply(500, 'INTERNAL_ERROR'));
      expect(failed.state, const TelegramState.unavailable());
      failed.answer(_status());
      unawaited(failed.app.container.read(telegramProvider.notifier).refresh());
      time.elapse(Duration.zero);
      expect(failed.state, const TelegramState.start());
    });
  });

  test('a failed read keeps what is shown and is told to the person who asked', () {
    fakeAsync((time) {
      final card = _Card(time)..connect();
      final waiting = card.state;
      card.app.api.problem('GET', _route, 500, 'INTERNAL_ERROR');
      Failure? told;
      unawaited(card.app.container.read(telegramProvider.notifier).refresh().then((failure) => told = failure));
      time.elapse(Duration.zero);
      expect(told, isA<ApiFailure>());
      expect(card.state, waiting);
    });
  });

  test('a new link waits until its end', () {
    fakeAsync((time) {
      final card = _Card(time)..connect(_link(end: const Duration(hours: 1)));
      final state = card.state! as TelegramWaiting;
      expect(state.link.url.toString(), 'https://t.me/imei_hub_bot?start=abc');
      expect(state.link.expiresAt, _start.add(telegramLinkLifetime));
    });
  });

  test('a link that is not Telegram\'s is refused and nothing waits', () {
    fakeAsync((time) {
      final card = _Card(time)..connect({..._link(), 'url': 'https://t.me.evil.example/x'});
      expect(card.failure, isA<InvalidResponseFailure>());
      expect(card.state, const TelegramState.start());
    });
  });

  test('reads again when the app comes back, only while a link waits and at most every three seconds', () {
    fakeAsync((time) {
      final card = _Card(time)..comeBack(away: const Duration(seconds: 5));
      expect(card.reads, 1);
      card
        ..connect()
        ..comeBack();
      expect(card.reads, 2);
      card.comeBack(away: const Duration(seconds: 2));
      expect(card.reads, 2);
      card.comeBack(away: const Duration(seconds: 1));
      expect(card.reads, 3);

      // "I have connected" is not held to the gap.
      card.answer(_status(linked: true));
      unawaited(card.app.container.read(telegramProvider.notifier).refresh());
      time.elapse(Duration.zero);
      expect(card.reads, 4);
      expect(card.state, isA<TelegramConnected>());
      card
        ..comeBack(away: const Duration(minutes: 1))
        ..elapse(const Duration(hours: 1));
      expect(card.reads, 4);
      expect(card.state, isA<TelegramConnected>());
    });
  });

  test('reads once when the link runs out, then says that it expired', () {
    fakeAsync((time) {
      final card = _Card(time)..connect();
      card.elapse(const Duration(minutes: 10));
      expect(card.reads, 1);
      card.elapse(const Duration(seconds: 1));
      expect(card.reads, 2);
      expect(card.state, const TelegramState.start(expired: true));
      card.elapse(const Duration(hours: 1));
      expect(card.reads, 2);

      card.connect(_link(code: 'new', end: const Duration(hours: 3)));
      expect(card.state, isA<TelegramWaiting>());
    });
  });

  test('a link that was used in its last moment ends connected', () {
    fakeAsync((time) {
      final card = _Card(time)..connect();
      card.answer(_status(linked: true));
      card.elapse(const Duration(minutes: 11));
      expect(card.state, isA<TelegramConnected>());
    });
  });

  test('a link ends by the clock when the last read fails or comes too soon after another', () {
    fakeAsync((time) {
      final card = _Card(time)..connect();
      card.app.api.problem('GET', _route, 500, 'INTERNAL_ERROR');
      card.elapse(const Duration(minutes: 11));
      expect(card.state, const TelegramState.start(expired: true));

      final other = _Card(time)..connect(_link(end: time.elapsed + const Duration(minutes: 10)));
      other.comeBack(away: const Duration(minutes: 9, seconds: 59));
      expect(other.reads, 2);
      other.elapse(const Duration(seconds: 2));
      expect(other.reads, 2);
      expect(other.state, const TelegramState.start(expired: true));
    });
  });

  test('a link that ran out while the app slept ends on return, although the read fails', () {
    fakeAsync((time) {
      final card = _Card(time)..connect();
      final waiting = card.state;
      card.app.api.problem('GET', _route, 500, 'INTERNAL_ERROR');
      card
        ..sleep(const Duration(minutes: 5))
        ..comeBack();
      expect(card.state, waiting);
      card
        ..sleep(const Duration(minutes: 25))
        ..comeBack();
      expect(card.reads, 3);
      expect(card.state, const TelegramState.start(expired: true));
    });
  });

  test('a newer link is not ended by the clock of the one before', () {
    fakeAsync((time) {
      final card = _Card(time)..connect();
      card.elapse(const Duration(minutes: 5));
      card
        ..connect(_link(code: 'new', end: const Duration(minutes: 15)))
        ..elapse(const Duration(minutes: 6));
      expect(card.state, isA<TelegramWaiting>());
      card.elapse(const Duration(minutes: 5));
      expect(card.state, const TelegramState.start(expired: true));
    });
  });

  test('an answer that was asked for before the link was made does not replace it', () {
    fakeAsync((time) {
      final card = _Card(time);
      final slow = Completer<FakeReply>();
      card.app.api.on('GET', _route, (_) => slow.future);
      unawaited(card.app.container.read(telegramProvider.notifier).refresh());
      time.elapse(Duration.zero);
      card.connect();
      slow.complete(FakeReply(200, _status()));
      time.elapse(Duration.zero);
      expect(card.state, isA<TelegramWaiting>());
    });
  });

  test('disconnects and goes back to the first step', () {
    fakeAsync((time) {
      final card = _Card(time, status: (_) => FakeReply(200, _status(linked: true)));
      card.app.api.reply('DELETE', _route, null);
      unawaited(card.app.container.read(telegramActionProvider.notifier).disconnect());
      time.elapse(Duration.zero);
      expect(card.state, const TelegramState.start());
      expect(card.app.api.sent('DELETE', _route), hasLength(1));
    });
  });

  test('a disconnection whose answer was lost shows what the API says now', () {
    fakeAsync((time) {
      final card = _Card(time, status: (_) => FakeReply(200, _status(linked: true)));
      void disconnect() {
        unawaited(card.app.container.read(telegramActionProvider.notifier).disconnect());
        time.elapse(Duration.zero);
      }

      card.app.api.on('DELETE', _route, (_) => FakeReply.unreachable());
      disconnect();
      expect(card.state, isA<TelegramConnected>());
      expect(card.failure, isA<NetworkFailure>());

      card.answer(_status());
      disconnect();
      expect(card.state, const TelegramState.start());
      expect(card.failure, isNull);
      expect(card.app.api.sent('DELETE', _route), hasLength(2), reason: 'a write is never repeated');
    });
  });

  test('the link of an account that signed out meanwhile never shows', () {
    fakeAsync((time) {
      final card = _Card(time);
      final slow = Completer<FakeReply>();
      card.app.api
        ..on('POST', _route, (_) => slow.future)
        ..reply('POST', '/client/auth/logout', null);
      unawaited(card.app.container.read(telegramActionProvider.notifier).connect());
      time.elapse(Duration.zero);
      unawaited(card.app.container.read(sessionControllerProvider.notifier).signOut());
      time.elapse(Duration.zero);
      card.app.signIn(AccountFamily.store, account: {'id': 99}).ignore();
      time.elapse(Duration.zero);
      slow.complete(FakeReply(201, _link()));
      time.elapse(Duration.zero);
      expect(card.state, const TelegramState.start());
      expect(card.failure, isNull);
    });
  });

  test('a waiting link leaves with the account', () {
    fakeAsync((time) {
      final card = _Card(time)..connect();
      card.app.api.reply('POST', '/client/auth/logout', null);
      unawaited(card.app.container.read(sessionControllerProvider.notifier).signOut());
      time.elapse(Duration.zero);
      expect(card.app.container.read(telegramProvider), isA<AsyncError<TelegramState>>());
      expect(card.state, isNull);
      card.elapse(const Duration(hours: 1));
      expect(card.reads, 1);
    });
  });
}
