import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/state/refreshable_notifier.dart';

/// Null while nobody is signed in.
final class _Account extends Notifier<String?> {
  @override
  String? build() => 'a';

  void change(String? account) => state = account;
}

final _accountProvider = NotifierProvider<_Account, String?>(_Account.new);

/// What the app's controllers watch is worked out from the session too: they follow a change when they run again, not at once.
final _nameProvider = Provider<String?>((ref) => ref.watch(_accountProvider));

final class _Balance extends RefreshableNotifier<String> {
  _Balance(this.ask);

  final Future<String> Function(String account, RequestCancellation cancellation) ask;

  @override
  Read<String> source() {
    final account = ref.watch(_nameProvider);
    if (account == null) throw const ApiFailure(status: 401, code: ApiCodes.unauthorized);
    return (cancellation) => ask(account, cancellation);
  }

  void paid(String value) => show(value);
}

void main() {
  late ProviderContainer container;
  late NotifierProvider<_Balance, AsyncValue<String>> provider;
  late List<AsyncValue<String>> seen;

  /// Every read that was asked, in order; the test answers them.
  late List<({String account, Completer<String> answer, RequestCancellation cancellation})> reads;

  setUp(() {
    reads = [];
    seen = [];
    provider = NotifierProvider(
      () => _Balance((account, cancellation) {
        final answer = Completer<String>();
        cancellation.onCancel(() {
          if (!answer.isCompleted) answer.completeError(const CancelledFailure());
        });
        reads.add((account: account, answer: answer, cancellation: cancellation));
        return answer.future;
      }),
    );
    container = ProviderContainer.test(retry: (_, _) => null)
      ..listen(provider, (_, next) => seen.add(next), fireImmediately: true);
  });

  _Balance balance() => container.read(provider.notifier);
  AsyncValue<String> state() => container.read(provider);
  void signedIn(String? account) => container.read(_accountProvider.notifier).change(account);

  Future<void> firstRead(String value) async {
    reads.single.answer.complete(value);
    await pumpEventQueue();
  }

  test('loads, then shows the answer', () async {
    expect(state(), const AsyncLoading<String>());
    await firstRead('10');
    expect(seen, [const AsyncLoading<String>(), const AsyncData('10')]);
  });

  test('keeps the value while it reads again, and after a failure', () async {
    await firstRead('10');
    final refreshed = balance().refresh();
    expect(state(), const AsyncData('10'));
    reads.last.answer.completeError(const NetworkFailure());
    expect(await refreshed, isA<NetworkFailure>());
    expect(state(), const AsyncData('10'));
  });

  test('a refresh after a failed first read shows the value, and a second failure stays a failure', () async {
    reads.single.answer.completeError(const NetworkFailure());
    await pumpEventQueue();
    expect(state().error, isA<NetworkFailure>());
    var refreshed = balance().refresh();
    reads.last.answer.completeError(const NetworkFailure(timedOut: true));
    await refreshed;
    expect(state().error, isA<NetworkFailure>().having((f) => f.timedOut, 'timedOut', isTrue));
    refreshed = balance().refresh();
    reads.last.answer.complete('10');
    expect(await refreshed, isNull);
    expect(state(), const AsyncData('10'));
  });

  test('a failure says nothing while a newer read still runs', () async {
    final refreshed = balance().refresh();
    reads.first.answer.completeError(const NetworkFailure());
    await pumpEventQueue();
    expect(state(), const AsyncLoading<String>());
    reads.last.answer.complete('11');
    await refreshed;
    expect(seen, [const AsyncLoading<String>(), const AsyncData('11')]);
  });

  test('an older answer never replaces a newer one', () async {
    await firstRead('10');
    final older = balance().refresh();
    final newer = balance().refresh();
    reads[2].answer.complete('30');
    await newer;
    reads[1].answer.complete('20');
    await older;
    expect(state(), const AsyncData('30'));
  });

  test('an answer of an action outlives the reads that ran before it', () async {
    await firstRead('10');
    final refreshed = balance().refresh();
    balance().paid('5');
    reads.last.answer.complete('10');
    await refreshed;
    expect(state(), const AsyncData('5'));
  });

  test('another account starts empty and cancels the reads of the one before', () async {
    await firstRead('10');
    final refreshed = balance().refresh();
    signedIn('b');
    await pumpEventQueue();
    expect(reads[1].cancellation.isCancelled, isTrue);
    expect(await refreshed, isNull);
    expect(state().value, isNull);
    expect(reads.last.account, 'b');
    reads.last.answer.complete('77');
    await pumpEventQueue();
    expect(state(), const AsyncData('77'));
  });

  test('an answer that comes before the change of the account was followed belongs to nobody', () async {
    // Both happen in one turn: `build` has not run again when the answer is there.
    signedIn('b');
    reads.first.answer.completeError(const NetworkFailure());
    await pumpEventQueue();
    expect(state(), const AsyncLoading<String>());
    reads.last.answer.complete('77');
    signedIn('c');
    await pumpEventQueue();
    expect(state(), const AsyncLoading<String>());
    expect(seen.where((state) => state.hasError || state.hasValue), isEmpty);
  });

  test('a sign-out leaves nothing of the account behind', () async {
    await firstRead('10');
    signedIn(null);
    await pumpEventQueue();
    expect(state(), isA<AsyncError<String>>().having((state) => state.value, 'value', isNull));
    expect(await balance().refresh(), isA<ApiFailure>());
    expect(reads, hasLength(1));
  });
}
