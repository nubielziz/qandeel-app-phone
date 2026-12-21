import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/cache/cached_resource.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/json/json.dart';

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
  );
}

final _datesProvider = AsyncNotifierProvider<_Dates, DateTime>(_Dates.new);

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
}
