import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/antibot/turnstile_bridge.dart';
import 'package:imei_hub/core/antibot/turnstile_check.dart';
import 'package:imei_hub/core/antibot/turnstile_providers.dart';
import 'package:imei_hub/core/error/failure.dart';

import '../../../support/test_app.dart';

final class _FakeBridge extends Fake implements TurnstileBridge {
  int loads = 0;
  int resets = 0;
  bool disposed = false;
  Exception? loadFailure;
  Exception? resetFailure;
  late void Function(String message) _onMessage;
  late void Function() _onGone;

  @override
  Future<void> load({required void Function(String message) onMessage, required void Function() onGone}) async {
    loads++;
    _onMessage = onMessage;
    _onGone = onGone;
    if (loadFailure case final failure?) throw failure;
  }

  @override
  Future<void> reset() async {
    resets++;
    if (resetFailure case final failure?) throw failure;
  }

  @override
  void dispose() => disposed = true;

  void post(String event, [Map<String, String> more = const {}]) => _onMessage(jsonEncode({'event': event, ...more}));

  void solve(String token) => post('token', {'token': token});

  void send(String message) => _onMessage(message);

  /// The system ends the page.
  void gone() => _onGone();
}

/// What became of one `token()` call.
final class _Answer {
  _Answer(Future<String> call) {
    unawaited(
      call.then((value) => token = value, onError: (Object error) => failure = (error as HumanCheckFailure).reason),
    );
  }

  String? token;
  String? failure;

  bool get waits => token == null && failure == null;
}

void main() {
  late _FakeBridge bridge;
  late TurnstileCheck check;

  void run(void Function(FakeAsync async) body) => fakeAsync((async) {
    bridge = _FakeBridge();
    check = TurnstileCheck(bridge: bridge, now: () => DateTime.utc(2026).add(async.elapsed));
    body(async);
  });

  _Answer ask(FakeAsync async) {
    final answer = _Answer(check.token());
    async.flushMicrotasks();
    return answer;
  }

  TurnstileState state() => check.state.value;

  /// The page is loaded and a token is ready.
  void prepare(FakeAsync async, {String token = 'ready'}) {
    ask(async);
    bridge.solve('first');
    bridge.solve(token);
    async.flushMicrotasks();
  }

  test('loads the widget for the first call, waits for the token and prepares the next one', () {
    run((async) {
      expect(state(), TurnstileState.idle);
      expect(bridge.loads, 0);

      final answer = ask(async);
      expect(state(), TurnstileState.solving);
      expect(bridge.loads, 1);
      expect(bridge.resets, 0);

      bridge.solve('one');
      async.flushMicrotasks();
      expect(answer.token, 'one');
      expect(bridge.resets, 1);
      expect(state(), TurnstileState.solving);
    });
  });

  test('hands out a ready token once, without loading again', () {
    run((async) {
      prepare(async);
      expect(state(), TurnstileState.solved);

      expect(ask(async).token, 'ready');
      expect(bridge.resets, 2);

      final next = ask(async);
      expect(next.waits, isTrue);
      expect(bridge.loads, 1);
    });
  });

  test('two waiting calls never share a token, and each new challenge gets the full time', () {
    run((async) {
      final first = ask(async);
      final second = ask(async);
      expect(bridge.loads, 1);

      async.elapse(const Duration(seconds: 8));
      bridge.solve('one');
      async.flushMicrotasks();
      expect(first.token, 'one');
      expect(second.waits, isTrue);
      expect(bridge.resets, 1);

      async.elapse(const Duration(seconds: 8));
      bridge.solve('two');
      async.flushMicrotasks();
      expect(second.token, 'two');
      expect(bridge.resets, 2);
    });
  });

  test('gives up after ten seconds, and a retry waits on the page that is still loading', () {
    run((async) {
      final answer = ask(async);
      async.elapse(const Duration(seconds: 9));
      expect(answer.waits, isTrue);
      async.elapse(const Duration(seconds: 1));
      expect(answer.failure, 'timeout');
      expect(state(), TurnstileState.failed);

      async.elapse(const Duration(seconds: 1));
      final retry = ask(async);
      expect(bridge.loads, 1);
      expect(state(), TurnstileState.solving);

      async.elapse(const Duration(seconds: 4));
      bridge.solve('slow');
      async.flushMicrotasks();
      expect(retry.token, 'slow');
    });
  });

  test('two time-outs in a row with nothing from the page load it again', () {
    run((async) {
      ask(async);
      async.elapse(TurnstileCheck.timeout);
      ask(async);
      async.elapse(TurnstileCheck.timeout);
      expect(bridge.loads, 1);

      ask(async);
      expect(bridge.loads, 2);
      expect(state(), TurnstileState.solving);

      // The count starts again with the new page.
      async.elapse(TurnstileCheck.timeout);
      ask(async);
      expect(bridge.loads, 2);
    });
  });

  test('a page heard from between two time-outs is kept', () {
    run((async) {
      ask(async);
      async.elapse(TurnstileCheck.timeout);
      bridge.post('before-interactive');
      bridge.post('after-interactive');
      ask(async);
      async.elapse(TurnstileCheck.timeout);

      ask(async);
      expect(bridge.loads, 1);
    });
  });

  test('a box to tap that appears after the time-out stays for the next call', () {
    run((async) {
      ask(async);
      async.elapse(TurnstileCheck.timeout + const Duration(seconds: 1));
      bridge.post('before-interactive');
      expect(state(), TurnstileState.needsPerson);

      final retry = ask(async);
      expect(bridge.loads, 1);
      expect(bridge.resets, 0);
      expect(state(), TurnstileState.needsPerson);
      async.elapse(TurnstileCheck.interactionTimeout);
      expect(retry.failure, 'timeout');

      // Nobody tapped: the box is still there for the call after that.
      ask(async);
      expect(bridge.loads, 1);
      expect(state(), TurnstileState.needsPerson);
    });
  });

  test('preparing loads the widget ahead of the first call, once', () {
    run((async) {
      check.prepare();
      check.prepare();
      expect(bridge.loads, 1);
      expect(state(), TurnstileState.solving);

      bridge.solve('early');
      check.prepare();
      expect(bridge.resets, 0);
      expect(ask(async).token, 'early');
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('preparing leaves a waiting call and its page alone', () {
    run((async) {
      final answer = ask(async);
      async.elapse(const Duration(seconds: 9));
      check.prepare();
      expect(bridge.loads, 1);
      expect(bridge.resets, 0);

      async.elapse(const Duration(seconds: 1));
      expect(answer.failure, 'timeout');
    });
  });

  test('preparing replaces a ready token that has grown old', () {
    run((async) {
      prepare(async);
      async.elapse(TurnstileCheck.tokenLifetime);
      check.prepare();
      expect(bridge.resets, 2);
      expect(state(), TurnstileState.solving);
      expect(ask(async).waits, isTrue);
    });
  });

  test('a preparation that fails is only seen in the state, and the next call tries again', () {
    run((async) {
      bridge.loadFailure = Exception('no WebView');
      check.prepare();
      async.flushMicrotasks();
      expect(state(), TurnstileState.failed);

      bridge.loadFailure = null;
      ask(async);
      expect(bridge.loads, 2);
    });
  });

  test('one call giving up leaves the page to the call that still waits', () {
    run((async) {
      final first = ask(async);
      async.elapse(const Duration(seconds: 5));
      final second = ask(async);
      async.elapse(const Duration(seconds: 5));
      expect(first.failure, 'timeout');
      expect(state(), TurnstileState.solving);

      bridge.solve('one');
      async.flushMicrotasks();
      expect(second.token, 'one');
      expect(bridge.loads, 1);
    });
  });

  test('a token that arrives after the time-out is given to the next call', () {
    run((async) {
      ask(async);
      async.elapse(TurnstileCheck.timeout);
      bridge.solve('late');
      expect(state(), TurnstileState.solved);

      expect(ask(async).token, 'late');
      expect(bridge.loads, 1);
    });
  });

  test('a late token that has grown old is not returned', () {
    run((async) {
      ask(async);
      async.elapse(TurnstileCheck.timeout);
      bridge.solve('late');
      async.elapse(TurnstileCheck.tokenLifetime);

      final answer = ask(async);
      expect(answer.waits, isTrue);
      expect(bridge.loads, 1);
      expect(bridge.resets, 1);

      bridge.solve('fresh');
      async.flushMicrotasks();
      expect(answer.token, 'fresh');
    });
  });

  test('a token that expires unused is dropped, and nothing starts until someone asks', () {
    run((async) {
      prepare(async);
      bridge.post('expired');
      async.elapse(const Duration(hours: 1));
      expect(state(), TurnstileState.idle);
      expect(bridge.loads, 1);
      expect(bridge.resets, 1);
      expect(async.pendingTimers, isEmpty);

      final answer = ask(async);
      expect(answer.waits, isTrue);
      expect(bridge.resets, 2);
      expect(state(), TurnstileState.solving);

      bridge.solve('renewed');
      async.flushMicrotasks();
      expect(answer.token, 'renewed');
    });
  });

  test('preparing after a token expired resets the widget once', () {
    run((async) {
      prepare(async);
      bridge.post('expired');
      check.prepare();
      check.prepare();
      expect(bridge.resets, 2);
      expect(state(), TurnstileState.solving);
    });
  });

  test('a call waits longer while the person has to tap', () {
    run((async) {
      final answer = ask(async);
      async.elapse(const Duration(seconds: 5));
      bridge.post('before-interactive');
      expect(state(), TurnstileState.needsPerson);

      async.elapse(const Duration(seconds: 90));
      expect(answer.waits, isTrue);
      bridge.solve('tapped');
      bridge.post('after-interactive');
      async.flushMicrotasks();
      expect(answer.token, 'tapped');
      expect(state(), TurnstileState.solving);
    });
  });

  test('a call made while the widget waits for a tap gets the longer time too', () {
    run((async) {
      ask(async);
      bridge.post('before-interactive');
      final second = ask(async);

      async.elapse(TurnstileCheck.interactionTimeout - const Duration(seconds: 1));
      expect(second.waits, isTrue);
      async.elapse(const Duration(seconds: 1));
      expect(second.failure, 'timeout');
      expect(state(), TurnstileState.failed);
    });
  });

  test('after the tap the usual time counts again', () {
    run((async) {
      final answer = ask(async);
      bridge.post('before-interactive');
      async.elapse(const Duration(seconds: 30));
      bridge.post('after-interactive');
      expect(state(), TurnstileState.solving);

      async.elapse(TurnstileCheck.timeout);
      expect(answer.failure, 'timeout');
    });
  });

  test('an error fails every waiting call, and the next call starts again', () {
    run((async) {
      final first = ask(async);
      final second = ask(async);
      bridge.post('error', {'code': '110200'});
      async.flushMicrotasks();
      expect([first.failure, second.failure], ['110200', '110200']);
      expect(state(), TurnstileState.failed);

      final third = ask(async);
      expect(bridge.loads, 2);
      bridge.solve('one');
      async.flushMicrotasks();
      expect(third.token, 'one');
    });
  });

  test('a call made on hearing of a failure is not failed with it', () {
    run((async) {
      _Answer? retry;
      check.state.addListener(() {
        if (state() == TurnstileState.failed) retry ??= _Answer(check.token());
      });
      ask(async);
      bridge.post('error', {'code': '300030'});
      async.flushMicrotasks();

      expect(retry!.waits, isTrue);
      expect(bridge.loads, 2);
    });
  });

  test('an error throws the ready token away', () {
    run((async) {
      prepare(async);
      bridge.post('error', {'code': '300030'});

      expect(ask(async).waits, isTrue);
      expect(bridge.loads, 2);
    });
  });

  test('a tap that never came fails the waiting call', () {
    run((async) {
      final answer = ask(async);
      bridge.post('before-interactive');
      bridge.post('timeout');
      async.flushMicrotasks();
      expect(answer.failure, 'interaction-timeout');
      expect(state(), TurnstileState.failed);
    });
  });

  test('a script that does not load fails the call at once', () {
    run((async) {
      final answer = ask(async);
      bridge.post('error', {'code': 'script'});
      async.flushMicrotasks();
      expect(answer.failure, 'script');
    });
  });

  test('a page that cannot be loaded fails the call, and the next one tries again', () {
    run((async) {
      bridge.loadFailure = Exception('no WebView');
      final answer = ask(async);
      expect(answer.failure, 'load');

      bridge.loadFailure = null;
      ask(async);
      expect(bridge.loads, 2);
    });
  });

  test('a reset that fails with nobody waiting leaves the page to the next call', () {
    run((async) {
      final first = ask(async);
      bridge.resetFailure = Exception('the page is gone');
      bridge.solve('one');
      async.flushMicrotasks();
      expect(first.token, 'one');
      expect(state(), TurnstileState.idle);
      expect(bridge.loads, 1);

      ask(async);
      expect(bridge.loads, 2);
    });
  });

  test('a call that finds an old token and a page that cannot reset gets a new page', () {
    run((async) {
      prepare(async);
      async.elapse(const Duration(minutes: 30));
      bridge.resetFailure = Exception('the page is gone');

      final answer = ask(async);
      expect(answer.waits, isTrue);
      expect(bridge.loads, 2);

      bridge.solve('fresh');
      async.flushMicrotasks();
      expect(answer.token, 'fresh');
    });
  });

  test('a second waiting call gets a new page when the reset after the first token fails', () {
    run((async) {
      final first = ask(async);
      final second = ask(async);
      bridge.resetFailure = Exception('the page is gone');
      async.elapse(const Duration(seconds: 8));
      bridge.solve('one');
      async.flushMicrotasks();
      expect(first.token, 'one');
      expect(second.waits, isTrue);
      expect(bridge.loads, 2);

      async.elapse(const Duration(seconds: 8));
      bridge.solve('two');
      async.flushMicrotasks();
      expect(second.token, 'two');
    });
  });

  test('a page the system ends is loaded afresh for the call that waits', () {
    run((async) {
      final answer = ask(async);
      bridge.post('before-interactive');
      bridge.gone();
      expect(bridge.loads, 2);
      expect(state(), TurnstileState.solving);

      bridge.solve('one');
      async.flushMicrotasks();
      expect(answer.token, 'one');
    });
  });

  test('a call waits through one lost page only, also when that one asks for a tap', () {
    run((async) {
      final answer = ask(async);
      bridge.post('before-interactive');
      bridge.gone();
      expect(answer.waits, isTrue);

      async.elapse(const Duration(seconds: 3));
      bridge.post('before-interactive');
      bridge.gone();
      async.flushMicrotasks();
      expect(answer.failure, 'page-gone');
      expect(state(), TurnstileState.failed);
      expect(bridge.loads, 2);
      expect(async.pendingTimers, isEmpty);

      // The next call starts afresh, with one new page of its own.
      final next = ask(async);
      bridge.gone();
      expect(next.waits, isTrue);
      expect(bridge.loads, 4);
    });
  });

  test('a reset that fails does not use up the new page of a waiting call', () {
    run((async) {
      ask(async);
      final second = ask(async);
      bridge.resetFailure = Exception('the page is gone');
      bridge.solve('one');
      async.flushMicrotasks();

      // The system's word about that page arrives after the failed reset.
      bridge.gone();
      async.flushMicrotasks();
      expect(second.waits, isTrue);
      expect(bridge.loads, 3);
    });
  });

  test('a ready token outlives its page, and the next one comes from a new page', () {
    run((async) {
      prepare(async);
      bridge.gone();
      expect(state(), TurnstileState.solved);
      expect(bridge.loads, 1);

      expect(ask(async).token, 'ready');
      expect(bridge.loads, 2);
      expect(bridge.resets, 1);
    });
  });

  test('ignores a message it does not know', () {
    run((async) {
      final answer = ask(async);
      for (final message in ['', 'not json', '[]', '"token"', '{"event":"other"}', '{"event":"token","token":""}']) {
        bridge.send(message);
      }
      async.flushMicrotasks();
      expect(answer.waits, isTrue);
      expect(state(), TurnstileState.solving);
    });
  });

  test('dispose ends the waiting calls, the page and the clocks', () {
    run((async) {
      final answer = ask(async);
      check.dispose();
      async.flushMicrotasks();
      expect(answer.failure, 'disposed');
      expect(bridge.disposed, isTrue);
      expect(async.pendingTimers, isEmpty);

      bridge.solve('late');
      bridge.post('error', {'code': '110200'});
      expect(ask(async).failure, 'disposed');
      check.prepare();
      bridge.gone();
      expect(bridge.loads, 1);
    });
  });

  test('the app builds the real check without creating a WebView before it is used', () {
    final app = TestApp();
    expect(app.container.read(turnstileCheckProvider).state.value, TurnstileState.idle);
    // No WebView exists in a unit test, so creating one here or when the check ends would fail.
    app.container.dispose();
  });
}
