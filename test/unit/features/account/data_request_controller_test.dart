import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/account/application/data_request_controller.dart';
import 'package:imei_hub/features/account/domain/data_request.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';

const _export = '/store/v1/me/data-export';
const _erase = '/store/v1/me/data-delete';

void main() {
  late TestApp app;
  setUp(() => app = TestApp());

  Future<void> signIn(AccountFamily family) async {
    await app.signIn(family);
    app
      ..watch(dataRequestProvider(DataRequestKind.export))
      ..watch(dataRequestProvider(DataRequestKind.erasure));
  }

  ActionState<DataRequest> state(DataRequestKind kind) => app.container.read(dataRequestProvider(kind));
  DataRequestController controller(DataRequestKind kind) => app.container.read(dataRequestProvider(kind).notifier);

  for (final family in AccountFamily.values) {
    test('a ${family.name} account may ask for a copy of its data', () async {
      await signIn(family);
      app.api.example('POST', _export);
      await controller(DataRequestKind.export).requestExport();
      final request = (state(DataRequestKind.export) as ActionDone<DataRequest>).value;
      expect(request.kind, DataRequestKind.export);
      expect(request.status, DataRequestStatus.open);
      expect(request.dueAt, DateTime.utc(2026, 12, 6, 9));
    });
  }

  test('a request that already waits is told as it is', () async {
    await signIn(AccountFamily.store);
    app.api.reply('POST', _erase, {
      'id': 4,
      'kind': 'erasure',
      'status': 'in_progress',
      'requestedAt': '2026-11-06T09:00:00.000Z',
      'dueAt': '2026-12-06T09:00:00.000Z',
    });
    await controller(DataRequestKind.erasure).requestErasure();
    final request = (state(DataRequestKind.erasure) as ActionDone<DataRequest>).value;
    expect(request.status, DataRequestStatus.inProgress);
    expect(request.requestedAt, DateTime.utc(2026, 11, 6, 9));
    expect(state(DataRequestKind.export), isA<ActionIdle<DataRequest>>(), reason: 'each kind has its own answer');
  });

  test('a merchant account sends no request for erasure', () async {
    await signIn(AccountFamily.client);
    await controller(DataRequestKind.erasure).requestErasure();
    expect(app.api.sent('POST', _erase), isEmpty);
    expect(state(DataRequestKind.erasure), isA<ActionIdle<DataRequest>>());
  });

  test('the answer to a request of an account that signed out is dropped', () async {
    await signIn(AccountFamily.store);
    final slow = Completer<FakeReply>();
    app.api
      ..on('POST', _export, (_) => slow.future)
      ..reply('POST', '/client/auth/logout', null);
    final asking = controller(DataRequestKind.export).requestExport();
    await pumpEventQueue();
    await app.container.read(sessionControllerProvider.notifier).signOut();
    await pumpEventQueue();
    slow.complete(
      FakeReply(201, {
        'id': 3,
        'kind': 'export',
        'status': 'open',
        'requestedAt': '2026-11-06T09:00:00.000Z',
        'dueAt': '2026-12-06T09:00:00.000Z',
      }),
    );
    await asking;
    expect(state(DataRequestKind.export), isA<ActionIdle<DataRequest>>());
  });
}
