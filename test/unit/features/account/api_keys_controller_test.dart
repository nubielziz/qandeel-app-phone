import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/paging/paged_notifier.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/account/application/api_keys_controller.dart';
import 'package:imei_hub/features/account/domain/api_key.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';

const _route = '/client/api-keys';

Map<String, Object?> _key(int id, {String? expiresAt, String? revokedAt}) => {
  ...(contractRoute('GET', _route).example! as List).first as Map<String, dynamic>,
  'id': id,
  'expiresAt': expiresAt,
  'revokedAt': revokedAt,
};

void main() {
  late TestApp app;
  setUp(() => app = TestApp());

  Future<AsyncValue<PagedState<ApiKey>>> open() async {
    app.watch(apiKeysProvider);
    await pumpEventQueue();
    return app.container.read(apiKeysProvider);
  }

  test('reads the keys of a merchant page by page, in the order of the API', () async {
    await app.signIn(AccountFamily.client);
    app.api
      ..reply('GET', _route, [_key(9), _key(8)], headers: {'x-total-count': '3'})
      ..reply('GET', _route, [_key(3, revokedAt: '2026-11-01T00:00:00.000Z')], headers: {'x-total-count': '3'});
    expect((await open()).requireValue.items.map((key) => key.id), [9, 8]);
    await app.container.read(apiKeysProvider.notifier).loadMore();
    expect(app.container.read(apiKeysProvider).requireValue.items.map((key) => key.id), [9, 8, 3]);
    expect(app.api.sent('GET', _route).map((request) => request.query), [
      {
        '_start': ['0'],
        '_end': ['25'],
      },
      {
        '_start': ['2'],
        '_end': ['27'],
      },
    ]);
  });

  test('says by the clock whether a key still works', () async {
    await app.signIn(AccountFamily.client);
    app.api.reply(
      'GET',
      _route,
      [
        _key(1, expiresAt: '2026-12-01T00:00:00.000Z'),
        _key(2, expiresAt: '2026-12-01T00:00:00.000Z', revokedAt: '2026-11-01T00:00:00.000Z'),
        _key(3),
      ],
      headers: {'x-total-count': '3'},
    );
    final [dated, revoked, endless] = (await open()).requireValue.items;
    expect(dated.stateAt(DateTime.utc(2026, 12)), ApiKeyState.active);
    expect(dated.stateAt(DateTime.utc(2026, 12, 2)), ApiKeyState.expired);
    expect(revoked.stateAt(DateTime.utc(2026, 11)), ApiKeyState.revoked);
    expect(endless.stateAt(DateTime.utc(2100)), ApiKeyState.active);
  });

  test('a retail account never asks for keys', () async {
    await app.signIn(AccountFamily.store);
    final state = await open();
    expect(state.error, isA<ApiFailure>().having((failure) => failure.code, 'code', 'RANK_NOT_ALLOWED'));
    expect(app.api.sent('GET', _route), isEmpty);
  });

  test('no key stays after a sign-out', () async {
    await app.signIn(AccountFamily.client);
    app.api
      ..example('GET', _route)
      ..on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
    await open();
    await app.container.read(sessionControllerProvider.notifier).signOut();
    await pumpEventQueue();
    expect(app.container.read(apiKeysProvider).value, isNull);
  });
}
