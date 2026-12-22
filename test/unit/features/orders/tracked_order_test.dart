import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/core/storage/access_tokens.dart';
import 'package:imei_hub/core/storage/secure_store.dart';
import 'package:imei_hub/features/notifications/application/live_bus.dart';
import 'package:imei_hub/features/notifications/domain/live_event.dart';
import 'package:imei_hub/features/orders/application/order_list_controllers.dart';
import 'package:imei_hub/features/orders/application/tracked_order_controllers.dart';
import 'package:imei_hub/features/orders/domain/order_status.dart';
import 'package:imei_hub/features/orders/domain/tracked_order.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import '../wallet/samples.dart' show walletJson;

const _route = '/store/v1/orders/{token}';
const _token = 'Tq8Zr3LmV1xN7cHk2YwB5d';

Map<String, Object?> _answer(String status) => {
  ...contractRoute('GET', _route).example! as Map<String, dynamic>,
  'status': status,
};

/// A store whose writes fail, as a locked or broken keystore does.
final class _ReadOnlyStore implements SecureStore {
  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async => throw PlatformException(code: 'keystore');

  @override
  Future<void> delete(String key) async => throw PlatformException(code: 'keystore');

  @override
  Future<void> clear() async => throw PlatformException(code: 'keystore');
}

void main() {
  const second = Duration(seconds: 1);
  const half = Duration(seconds: 30);
  late FakeAsync time;
  late TestApp app;

  void settle() => time.elapse(Duration.zero);
  int reads() => app.api.sent('GET', _route).length;
  TrackedOrder? shown([String token = _token]) => app.container.read(trackedOrderProvider(token)).value;
  List<String> remembered() {
    var tokens = <String>[];
    app.container.read(guestOrdersProvider).all().then((all) => tokens = [for (final t in all) t.token]);
    settle();
    return tokens;
  }

  /// A test under fake time, signed out unless [family] says who is signed in.
  void run(String description, void Function() body, {AccountFamily? family}) => test(description, () {
    fakeAsync((async) {
      time = async;
      app = TestApp(clock: async.getClock(DateTime.utc(2026, 11, 7, 12)).now);
      if (family != null) app.signIn(family).ignore();
      app.watch(accountScopeOrNullProvider);
      settle();
      body();
    });
  });

  void open(Map<String, Object?> answer) {
    app.api.reply('GET', _route, answer);
    app.watch(trackedOrderProvider(_token));
    settle();
  }

  void signOut() {
    app.api.on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
    app.container.read(sessionControllerProvider.notifier).signOut().ignore();
    settle();
  }

  run('reads an order by its token and remembers it on the device', () {
    open(_answer('completed'));
    final order = shown()!;
    expect(order.status, OrderStatus.completed);
    expect(order.input, endsWith('0004'));
    expect(order.result?.code, isNotEmpty);
    expect(order.timeline.map((e) => e.type), [TimelineType.created, TimelineType.paid, TimelineType.completed]);
    expect(app.api.sent('GET', _route).single.path, '/store/v1/orders/$_token');
    expect(remembered(), [_token]);
    time.elapse(half * 3);
    expect(reads(), 1);
  });

  for (final family in AccountFamily.values) {
    run('opens for a signed-in ${family.name} account and remembers nothing', family: family, () {
      open(_answer('completed'));
      expect(shown(), isNotNull);
      expect(remembered(), isEmpty);
    });
  }

  run('is read again every 30 seconds and on a live event while it is open', () {
    open(_answer('processing'));
    time.elapse(half);
    expect(reads(), 2);
    app.container.read(liveBusProvider).add(const LiveNotice(category: 'order'));
    time.elapse(second);
    expect(reads(), 3);
  });

  for (final (status, code) in [(404, ApiCodes.notFound), (422, ApiCodes.validationFailed)]) {
    run('says a $status is not found and forgets the token', () {
      app.container.read(guestOrdersProvider).remember(_token, label: 'x').ignore();
      app.api.problem('GET', _route, status, code);
      app.watch(trackedOrderProvider(_token));
      settle();
      expect(app.container.read(trackedOrderProvider(_token)).requireValue, isNull);
      expect(remembered(), isEmpty);
      time.elapse(half);
      expect(reads(), 1);
    });
  }

  run('a signed-in account forgets nothing on a 404', family: AccountFamily.store, () {
    app.container.read(guestOrdersProvider).remember(_token, label: 'x').ignore();
    app.api.problem('GET', _route, 404, ApiCodes.notFound);
    app.watch(trackedOrderProvider(_token));
    settle();
    expect(remembered(), [_token]);
  });

  run('keeps the wait of a 429', () {
    app.api.problem('GET', _route, 429, ApiCodes.rateLimited, headers: {'retry-after': '40'});
    app.watch(trackedOrderProvider(_token));
    time.elapse(second);
    final error = app.container.read(trackedOrderProvider(_token)).error;
    expect((error! as ApiFailure).retryAfter, const Duration(seconds: 40));
  });

  run('is read again, not kept, after a sign-out', family: AccountFamily.store, () {
    open(_answer('completed'));
    signOut();
    time.elapse(second);
    expect(reads(), 2);
    expect(shown(), isNotNull);
    expect(remembered(), isEmpty);
  });

  run('is not kept when the session ends by itself', family: AccountFamily.store, () {
    open(_answer('completed'));
    app.container.read(sessionSignalsProvider).end(const ApiFailure(status: 401, code: ApiCodes.unauthorized));
    time.elapse(second);
    expect(reads(), 2);
    expect(shown(), isNotNull);
    expect(remembered(), isEmpty);
  });

  test('a visitor whose session is still being looked for keeps the order', () {
    fakeAsync((async) {
      time = async;
      app = TestApp();
      app.api.reply('GET', _route, _answer('completed'));
      app.watch(trackedOrderProvider(_token));
      expect(app.container.read(sessionControllerProvider), isA<SessionRestoring>());
      settle();
      expect(remembered(), [_token]);
    });
  });

  for (final (name, behind) in [
    ('list', retailOrdersProvider),
    ('newest orders', latestRetailOrdersProvider),
    ('orders in progress', retailOrdersInProgressProvider),
  ]) {
    run(
      'tells a customer\'s $name and wallet of a status they do not show, with no live stream',
      family: AccountFamily.store,
      () {
        final row =
            (contractRoute('GET', '/store/v1/me/orders').example! as List<dynamic>).first as Map<String, dynamic>;
        app.api
          ..reply('GET', '/store/v1/me/orders', [
            {...row, 'status': 'processing', 'trackingToken': _token},
          ])
          ..reply('GET', '/store/v1/me/wallet', walletJson());
        app
          ..watch<Object>(behind)
          ..watch(walletProvider);
        settle();
        open(_answer('completed'));
        time.elapse(second);
        expect(app.api.sent('GET', '/store/v1/me/orders'), hasLength(2));
        expect(app.api.sent('GET', '/store/v1/me/wallet'), hasLength(2));
      },
    );
  }

  group('a secure store that cannot be written', () {
    /// The app over a store that refuses every write.
    void broken(void Function() body) => fakeAsync((async) {
      time = async;
      final tokens = AccessTokens(_ReadOnlyStore(), 'guest', () => DateTime.utc(2026));
      app = TestApp(overrides: [guestOrdersProvider.overrideWithValue(tokens)]);
      app.watch(accountScopeOrNullProvider);
      settle();
      body();
    });

    test('does not keep the order off the screen', () {
      broken(() {
        open(_answer('completed'));
        expect(shown()?.status, OrderStatus.completed);
      });
    });

    test('does not keep "not found" off the screen', () {
      broken(() {
        app.api.problem('GET', _route, 404, ApiCodes.notFound);
        app.watch(trackedOrderProvider(_token));
        settle();
        expect(app.container.read(trackedOrderProvider(_token)).requireValue, isNull);
      });
    });
  });

  group('the orders of a guest', () {
    run('are listed newest first', () {
      final guest = app.container.read(guestOrdersProvider);
      guest.remember('first-token', label: 'a').ignore();
      settle();
      time.elapse(second);
      guest.remember('second-token', label: 'b').ignore();
      settle();
      app.watch(guestOrderListProvider);
      settle();
      final list = app.container.read(guestOrderListProvider).requireValue;
      expect([for (final t in list) t.token], ['second-token', 'first-token']);
    });

    run('list an order right after it was opened', () {
      app.watch(guestOrderListProvider);
      settle();
      open(_answer('completed'));
      expect(app.container.read(guestOrderListProvider).requireValue.single.token, _token);
    });

    run('are not listed while someone is signed in', family: AccountFamily.store, () {
      app.container.read(guestOrdersProvider).remember(_token, label: 'x').ignore();
      app.watch(guestOrderListProvider);
      settle();
      expect(app.container.read(guestOrderListProvider).requireValue, isEmpty);
    });
  });

  group('the receipt', () {
    const receipt = '$_route/receipt';

    ActionState<DownloadedFile> download() {
      app.watch(receiptProvider(_token));
      app.container.read(receiptProvider(_token).notifier).download().ignore();
      time.elapse(second);
      return app.container.read(receiptProvider(_token));
    }

    run('is downloaded as a file', () {
      app.api.on(
        'GET',
        receipt,
        (_) => FakeReply(200, Uint8List.fromList(utf8.encode('%PDF')), {'content-type': 'application/pdf'}),
      );
      final file = (download() as ActionDone<DownloadedFile>).value;
      expect(file.name, 'receipt.pdf');
      expect(file.mimeType, 'application/pdf');
    });

    for (final (status, code) in [(404, ApiCodes.notFound), (503, 'UNAVAILABLE')]) {
      run('keeps the $status for the screen', () {
        app.api.problem('GET', receipt, status, code);
        download();
        time.elapse(half);
        expect(app.container.read(receiptProvider(_token)).failure?.code, code);
      });
    }
  });
}
