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

final class _Send extends ActionNotifier<String> {
  @override
  ActionState<String> build() {
    ref.watch(_accountProvider);
    return super.build();
  }

  Future<String?> send(Future<String> Function() request) => perform(request);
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

  test('an answer for the account before is not shown to the next one', () async {
    final answer = Completer<String>();
    final running = action().send(() => answer.future);
    container.read(_accountProvider.notifier).change();
    await pumpEventQueue();
    expect(state(), isA<ActionIdle<String>>());
    answer.complete('order of the first account');
    await running;
    expect(state(), isA<ActionIdle<String>>());
  });
}
