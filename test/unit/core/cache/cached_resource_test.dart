import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/cache/cached_resource.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';

import '../../../support/test_app.dart';

/// What the "API" answers next.
Object? answer;

final class _Dates extends CachedNotifier<DateTime> {
  @override
  CachedResource<DateTime> resource() => CachedResource(
    store: ref.watch(jsonStoreProvider),
    key: 'dates',
    load: () async => answer,
    decode: (json) => parseTime((json! as Json)['at'] as String),
    now: ref.watch(clockProvider),
  );
}

final _datesProvider = AsyncNotifierProvider<_Dates, DateTime>(_Dates.new);

/// A choice the answer depends on, like the currency of the prices.
final class _Choice extends Notifier<String> {
  @override
  String build() => 'a';

  void choose(String choice) => state = choice;
}

final _choiceProvider = NotifierProvider<_Choice, String>(_Choice.new);

/// The resource watches what is worked out from the choice: it follows a change when it runs again, not at once.
final _keyProvider = Provider<String>((ref) => ref.watch(_choiceProvider));

/// What the "API" answers for each choice.
final _answers = <String, Future<Object?> Function()>{};

final class _ChosenDates extends CachedNotifier<DateTime> {
  @override
  CachedResource<DateTime> resource() {
    final key = ref.watch(_keyProvider);
    return CachedResource(
      store: ref.watch(jsonStoreProvider),
      key: 'dates.$key',
      load: () => _answers[key]!(),
      decode: (json) => parseTime((json! as Json)['at'] as String),
    );
  }
}

final _chosenDatesProvider = AsyncNotifierProvider<_ChosenDates, DateTime>(_ChosenDates.new);

void main() {
  const good = {'at': '2026-12-01T10:00:00.000Z'};
  const wrong = {
    'a missing key': <String, Object?>{},
    'another type': {'at': 7},
    'a text of another format': {'at': 'yesterday'},
  };

  wrong.forEach((name, json) {
    test('an answer with $name is a failure, on the first read and on a later one', () async {
      final app = TestApp();
      answer = json;
      await expectLater(app.container.read(_datesProvider.future), throwsA(isA<InvalidResponseFailure>()));

      answer = good;
      final dates = app.container.read(_datesProvider.notifier);
      expect(await dates.refresh(), isNull);
      answer = json;
      expect(await dates.refresh(), isA<InvalidResponseFailure>());
      expect(app.container.read(_datesProvider).value, DateTime.utc(2026, 12, 1, 10), reason: 'it stays on screen');
      expect((await app.jsonStore.read('dates') as Json?)?['data'], good, reason: 'the good copy stays on disk');
    });
  });

  group('coming back to the app', () {
    var now = DateTime.utc(2026);
    late TestApp app;

    Future<void> start(Object? json) async {
      now = DateTime.utc(2026);
      answer = json;
      app = TestApp(clock: () => now)..container.listen(_datesProvider, (_, _) {}, onError: (_, _) {});
      await pumpEventQueue();
    }

    Future<void> away(Duration duration) async {
      app.container.read(appActiveProvider.notifier).report(active: false);
      now = now.add(duration);
      app.container.read(appActiveProvider.notifier).report(active: true);
      await pumpEventQueue();
    }

    DateTime? shown() => app.container.read(_datesProvider).value;

    test('reads an old answer again, and leaves a young one alone', () async {
      await start(good);
      answer = {'at': '2026-12-02T10:00:00.000Z'};
      await away(const Duration(seconds: 20));
      expect(shown(), DateTime.utc(2026, 12, 1, 10));
      await away(const Duration(seconds: 20));
      expect(shown(), DateTime.utc(2026, 12, 2, 10));

      answer = {'at': '2026-12-03T10:00:00.000Z'};
      await away(const Duration(seconds: 20));
      expect(shown(), DateTime.utc(2026, 12, 2, 10), reason: 'its age counts from the last read');
      await away(const Duration(days: 2));
      expect(shown(), DateTime.utc(2026, 12, 3, 10));
    });

    test('during the first read brings an answer that stays when that read fails after all', () async {
      final first = Completer<Object?>();
      await start(first.future);
      answer = good;
      await away(Duration.zero);
      expect(shown(), DateTime.utc(2026, 12, 1, 10));

      first.completeError(const NetworkFailure());
      await pumpEventQueue();
      expect(app.container.read(_datesProvider), AsyncData(DateTime.utc(2026, 12, 1, 10)));
      expect(await app.container.read(_datesProvider.future), DateTime.utc(2026, 12, 1, 10));
      answer = {'at': '2026-12-02T10:00:00.000Z'};
      expect(await app.container.read(_datesProvider.notifier).refresh(), isNull);
      expect(shown(), DateTime.utc(2026, 12, 2, 10));
    });

    test('reads again what could not be read before', () async {
      await start(wrong.values.first);
      expect(app.container.read(_datesProvider).hasError, isTrue);
      answer = good;
      await away(Duration.zero);
      expect(shown(), DateTime.utc(2026, 12, 1, 10));
    });
  });

  test('a failure in the turn in which something else is chosen is not told of the new choice', () async {
    final app = TestApp()..container.listen(_chosenDatesProvider, (_, _) {}, onError: (_, _) {});
    _answers['a'] = () async => throw const NetworkFailure();
    await expectLater(app.container.read(_chosenDatesProvider.future), throwsA(isA<NetworkFailure>()));

    final (again, next) = (Completer<Object?>(), Completer<Object?>());
    _answers['a'] = () => again.future;
    _answers['b'] = () => next.future;
    final refreshing = app.container.read(_chosenDatesProvider.notifier).refresh();
    app.container.read(_choiceProvider.notifier).choose('b');
    again.completeError(const NetworkFailure());
    expect(await refreshing, isA<NetworkFailure>());
    await pumpEventQueue();
    expect(app.container.read(_chosenDatesProvider).isLoading, isTrue);

    next.complete(good);
    await pumpEventQueue();
    expect(app.container.read(_chosenDatesProvider).value, DateTime.utc(2026, 12, 1, 10));
  });
}
