import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/state/action_state.dart';

final class _Account extends Notifier<int> {
  @override
  int build() => 1;

  void change() => state++;
}

final _accountProvider = NotifierProvider<_Account, int>(_Account.new);

/// What the app's actions watch is worked out from the session too: they follow a change when they run again, not at once.
final _nameProvider = Provider<int>((ref) => ref.watch(_accountProvider));

/// Another controller that an action tells about its answer.
final class _Told extends Notifier<String?> {
  @override
  String? build() => null;

  void tell(String answer) => state = answer;
}

final _toldProvider = NotifierProvider<_Told, String?>(_Told.new);

final class _Send extends ActionNotifier<String> {
  @override
  ActionState<String> build() {
    ref.watch(_nameProvider);
    return super.build();
  }

  Future<String?> send(Future<String> Function() request) => perform(request);

  /// An action that tells another controller what the answer said.
  Future<String?> sendAndTell(Future<String> Function() request) => performToEnd(() async {
    final value = await request();
    ref.read(_toldProvider.notifier).tell(value);
    return value;
  });
}

void main() {
  late ProviderContainer container;
  final provider = NotifierProvider<_Send, ActionState<String>>(_Send.new);

  setUp(() => container = ProviderContainer.test()..listen(provider, (_, _) {}));

  ActionState<String> state() => container.read(provider);
  _Send action() => container.read(provider.notifier);

  test('runs once at a time and keeps its result', () async {
    final answer = Completer<String>();
    var sent = 0;
    Future<String> request() {
      sent++;
      return answer.future;
    }

    final first = action().send(request);
    expect(await action().send(request), isNull);
    expect(state(), isA<ActionRunning<String>>());
    answer.complete('done');
    expect(await first, 'done');
    expect(sent, 1);
    expect(state(), isA<ActionDone<String>>().having((s) => s.value, 'value', 'done'));
    action().reset();
    expect(state(), isA<ActionIdle<String>>());
  });

  test('keeps a failure for the screen; a cancelled request is none', () async {
    expect(await action().send(() async => throw const NetworkFailure()), isNull);
    expect(state().failure, isA<NetworkFailure>());
    await action().send(() async => throw const CancelledFailure());
    expect(state(), isA<ActionIdle<String>>());
  });

  test('a fault of the app itself is thrown on, and the button works again', () async {
    await expectLater(action().send(() async => throw StateError('a fault')), throwsStateError);
    expect(state(), isA<ActionIdle<String>>());
    expect(await action().send(() async => 'done'), 'done');
  });

  test('an action with a follow-up ends it although its screen is closed, and is gone afterwards', () async {
    final closing = NotifierProvider.autoDispose<_Send, ActionState<String>>(_Send.new);
    final screen = container.listen(closing, (_, _) {});
    final answer = Completer<String>();
    final running = container.read(closing.notifier).sendAndTell(() => answer.future);
    screen.close();
    await pumpEventQueue();
    answer.complete('done');
    expect(await running, 'done');
    expect(container.read(_toldProvider), 'done');
    await pumpEventQueue();
    expect(container.read(closing), isA<ActionIdle<String>>());
  });

  test('it also ends when it started while a change was not followed yet', () async {
    final closing = NotifierProvider.autoDispose<_Send, ActionState<String>>(_Send.new);
    final screen = container.listen(closing, (_, _) {});
    final held = container.read(closing.notifier);
    final answer = Completer<String>();
    container.read(_accountProvider.notifier).change();
    final running = held.sendAndTell(() => answer.future);
    screen.close();
    await pumpEventQueue();
    answer.complete('done');
    expect(await running, 'done');
    expect(container.read(_toldProvider), 'done');
  });

  test('an answer for the account before is not shown to the next one', () async {
    final answer = Completer<String>();
    final running = action().send(() => answer.future);
    container.read(_accountProvider.notifier).change();
    await pumpEventQueue();
    expect(state(), isA<ActionIdle<String>>());
    answer.complete('order of the first account');
    expect(await running, isNull);
    expect(state(), isA<ActionIdle<String>>());
  });

  test('nor when the change was not followed yet, in the same turn', () async {
    for (final answers in [true, false]) {
      final answer = Completer<String>();
      final running = action().send(() => answer.future);
      container.read(_accountProvider.notifier).change();
      answers ? answer.complete('a file') : answer.completeError(const NetworkFailure());
      expect(await running, isNull);
      expect(state(), isA<ActionIdle<String>>());
    }
  });

  test('an answer that comes after the screen was closed is handed to nobody', () async {
    final closing = NotifierProvider.autoDispose<_Send, ActionState<String>>(_Send.new);
    final screen = container.listen(closing, (_, _) {});
    final answer = Completer<String>();
    final running = container.read(closing.notifier).send(() => answer.future);
    screen.close();
    await pumpEventQueue();
    answer.complete('a file');
    expect(await running, isNull);
  });
}
