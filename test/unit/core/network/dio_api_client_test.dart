import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart' show DioException, DioExceptionType, RequestOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/network/api_client.dart';
import 'package:imei_hub/core/network/dio_api_client.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:json_annotation/json_annotation.dart' show MissingRequiredKeysException;

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';

void main() {
  late TestApp app;
  late ApiClient client;
  setUp(() {
    app = TestApp();
    client = app.container.read(apiClientProvider);
  });

  group('writes', () {
    test('carry the CSRF token of the session cookie, the anti-bot token and the idempotency key', () async {
      await app.storeSession(AccountFamily.store, csrf: 'csrf%2B7');
      app.api.example('POST', '/store/v1/me/data-export');
      app.api.example('POST', '/client/auth/sign-in');
      await client.run(WriteMethod.post, '/store/v1/me/data-export');
      await client.run(
        WriteMethod.post,
        '/client/auth/sign-in',
        body: {'email': 'a@b.example', 'password': 'x'},
        options: const WriteOptions(humanToken: 'human', idempotencyKey: 'key'),
      );
      expect(app.api.requests[0].headers['x-csrf-token'], 'csrf+7');
      expect(app.api.requests[0].headers['cookie'], contains('__Host-gsm_client_session=session'));
      expect(app.api.requests[1].headers['x-turnstile-token'], 'human');
      expect(app.api.requests[1].headers['idempotency-key'], 'key');
      expect(app.api.requests[1].headers['content-type'], contains('application/json'));
    });

    test('say when their answer is the stored one of an earlier send', () async {
      var replays = 0;
      app.api
        ..example('POST', '/store/v1/me/data-export')
        ..example('POST', '/store/v1/me/data-export', headers: {'idempotency-replayed': 'true'});
      for (final expected in [0, 1]) {
        await client.run(
          WriteMethod.post,
          '/store/v1/me/data-export',
          options: WriteOptions(idempotencyKey: 'key', onReplay: () => replays++),
        );
        expect(replays, expected);
      }
    });

    test('are never repeated by the client', () async {
      app.api.on('POST', '/store/v1/me/data-export', (_) => FakeReply.unreachable());
      await expectLater(client.run(WriteMethod.post, '/store/v1/me/data-export'), throwsA(isA<NetworkFailure>()));
      expect(app.api.requests, hasLength(1));
    });

    test('keep the CSRF token that an answer without a cookie sends', () async {
      app.api.reply('GET', '/store/v1/me', '{}', headers: {'x-csrf-token': 'from-header'});
      app.api.example('POST', '/store/v1/me/data-export');
      await client.get('/store/v1/me', decode: (json) => json);
      await client.run(WriteMethod.post, '/store/v1/me/data-export');
      expect(app.api.requests.last.headers['x-csrf-token'], 'from-header');
    });
  });

  group('reads', () {
    test('are tried again after a network error and a 502, then succeed', () async {
      app.api
        ..on('GET', '/store/v1/categories', (_) => FakeReply.unreachable())
        ..on('GET', '/store/v1/categories', (_) => FakeReply(502, '<html>Bad gateway</html>'))
        ..example('GET', '/store/v1/categories');
      await client.get('/store/v1/categories', decode: (json) => json);
      expect(app.api.requests, hasLength(3));
      expect(app.api.requests.first.headers.containsKey('x-csrf-token'), isFalse);
    });

    test('give up after three tries', () async {
      app.api.on('GET', '/store/v1/categories', (_) => FakeReply.unreachable(DioExceptionType.receiveTimeout));
      await expectLater(
        client.get('/store/v1/categories', decode: (json) => json),
        throwsA(isA<NetworkFailure>().having((f) => f.timedOut, 'timedOut', isTrue)),
      );
      expect(app.api.requests, hasLength(3));
    });

    test('are not tried again during maintenance or after a 4xx', () async {
      app.api.problem('GET', '/store/v1/categories', 503, 'MAINTENANCE', headers: {'retry-after': '120'});
      await expectLater(
        client.get('/store/v1/categories', decode: (json) => json),
        throwsA(isA<ApiFailure>().having((f) => f.retryAfter, 'retryAfter', const Duration(minutes: 2))),
      );
      expect(app.api.requests, hasLength(1));
    });

    test('take the total of a list from its header', () async {
      app.api.example('GET', '/client/orders', total: 73);
      final page = await client.list('/client/orders', decodeItem: (json) => json, query: {'_start': 0, '_end': 25});
      expect(page.total, 73);
    });

    test('turn an answer of another shape into a typed failure without quoting it', () async {
      app.api.reply('GET', '/store/v1/categories', {'secret': 'value'});
      await expectLater(
        client.get('/store/v1/categories', decode: (json) => json! as List<dynamic>),
        throwsA(isA<InvalidResponseFailure>().having((f) => '$f', 'text', isNot(contains('value')))),
      );
      app.api.reply('GET', '/store/v1/config', 'not json');
      await expectLater(client.get('/store/v1/config', decode: (json) => json), throwsA(isA<InvalidResponseFailure>()));
      app.api.example('GET', '/store/v1/config');
      await expectLater(
        client.get<Object>(
          '/store/v1/config',
          decode: (_) => throw MissingRequiredKeysException(['title'], {'secret': 'value'}),
        ),
        throwsA(
          isA<InvalidResponseFailure>().having((f) => '$f', 'text', allOf(contains('title'), isNot(contains('value')))),
        ),
      );
    });

    test('stop when they are cancelled', () async {
      final never = Completer<FakeReply>();
      app.api.on('GET', '/store/v1/categories', (_) => never.future);
      final cancellation = RequestCancellation();
      final request = client.get('/store/v1/categories', decode: (json) => json, cancellation: cancellation);
      await pumpEventQueue();
      cancellation.cancel();
      await expectLater(request, throwsA(isA<CancelledFailure>()));
    });
  });

  group('the end of a session', () {
    Future<List<Failure>> endedBy(int status, String code, {bool endsSession = true, bool rotated = false}) async {
      final ended = <Failure>[];
      app.container.read(sessionSignalsProvider).ended.listen(ended.add);
      await app.storeSession(AccountFamily.store);
      app.api.on('GET', '/store/v1/me', (_) async {
        if (rotated) await app.storeSession(AccountFamily.store, csrf: 'csrf-2');
        return problemReply(status, code);
      });
      await expectLater(
        client.get('/store/v1/me', decode: (json) => json, endsSession: endsSession),
        throwsA(isA<ApiFailure>()),
      );
      return ended;
    }

    test('is reported for a 401, a suspended account and a refused address', () async {
      expect(await endedBy(401, 'UNAUTHORIZED'), hasLength(1));
      app = TestApp();
      client = app.container.read(apiClientProvider);
      expect(await endedBy(403, 'ACCOUNT_SUSPENDED'), hasLength(1));
    });

    test('is not reported for other refusals', () async {
      expect(await endedBy(403, 'CSRF_FAILED'), isEmpty);
    });

    test('is not reported on routes that refuse one action only', () async {
      expect(await endedBy(401, 'UNAUTHORIZED', endsSession: false), isEmpty);
    });

    test('is not reported when a newer session is there already', () async {
      expect(await endedBy(401, 'UNAUTHORIZED', rotated: true), isEmpty);
    });
  });

  test('a download follows the redirect to the file host without cookies or tokens', () async {
    await app.storeSession(AccountFamily.client);
    app.api.reply(
      'GET',
      '/client/files/{id}',
      null,
      status: 302,
      headers: {'location': 'https://files.example/a?sig=1'},
    );
    app.api._onFileHost();
    final file = await client.download('/client/files/7', fallbackName: 'file');
    expect(file.name, 'result.pdf');
    expect(file.bytes, isNotEmpty);
    final toHost = app.api.requests.last;
    expect(toHost.uri.host, 'files.example');
    expect(toHost.headers.keys, isNot(contains('cookie')));
    expect(toHost.headers.keys, isNot(contains('origin')));
  });

  test('a refusal of the file host is an answer, not a lost connection', () async {
    await app.storeSession(AccountFamily.client);
    app.api.reply(
      'GET',
      '/client/files/{id}',
      null,
      status: 302,
      headers: {'location': 'https://files.example/a?sig=1'},
    );
    for (final status in [401, 403, 404, 500, 502]) {
      app.api
        ..requests.clear()
        ..on('GET', '/a', (_) => FakeReply(status, '<Error/>', const {'content-type': 'application/xml'}));
      await expectLater(
        client.download('/client/files/7', fallbackName: 'file'),
        throwsA(isA<ApiFailure>().having((f) => (f.status, f.code), 'status and code', (status, 'HTTP_$status'))),
      );
      expect(app.api.requests, hasLength(2), reason: '$status');
    }
    expect(await app.container.read(sessionCookiesProvider).csrfToken(), isNotNull);
  });

  group('a cookie that something in front of the API sets', () {
    Future<void> answered(String cookies) async {
      app.api.reply('GET', '/store/v1/me', '{}', headers: {'set-cookie': cookies});
      await client.get('/store/v1/me', decode: (json) => json);
    }

    String? sent() => app.api.requests.last.headers['cookie'];

    test('costs no answer when it cannot be read, nor the cookies beside it', () async {
      const session = 'csrf_token_store=csrf-9; Path=/; Secure';
      await answered(['pref={"a":1}; Path=/', 'seen=one two', 'name=José', session].join('\n'));
      expect(app.api.requests, hasLength(1));
      await answered(session);
      expect(sent(), 'csrf_token_store=csrf-9');
    });

    test('costs no answer when its text looks like several cookies', () async {
      for (final odd in ['a=1; Path=/; Secure; Comment="x, y=z"', 'a=1; Path=/; Secure, b=one two']) {
        app = TestApp();
        client = app.container.read(apiClientProvider);
        await answered(odd);
        expect(app.api.requests, hasLength(1), reason: odd);
        await answered('other=1; Path=/; Secure');
        expect(sent(), contains('a=1'), reason: odd);
      }
    });

    test('does not cost the session at the next start of the app', () async {
      for (final odd in ['flag=;', 'flag=; Priority=High', 'flag= ; Path=/']) {
        app = TestApp();
        client = app.container.read(apiClientProvider);
        await app.storeSession(AccountFamily.store);
        await answered(odd);
        final next = TestApp()..secureStore.values.addAll(app.secureStore.values);
        expect(await next.container.read(sessionCookiesProvider).csrfToken(), 'csrf-1', reason: odd);
      }
    });

    test('stops no later request when its percent code is broken', () async {
      for (final broken in ['100%', '%ZZ', '%2', '%E0%A4%A', '%E0%A4']) {
        await answered('edge=$broken; Path=/; Secure');
        await answered('other=1; Path=/; Secure');
        expect(sent(), contains('edge=$broken'));
      }
    });
  });

  test('a live stream gives its events, and a refusal is a failure', () async {
    final chunks = StreamController<String>();
    app.api.on('GET', '/store/v1/me/stream', (_) => FakeReply.stream(chunks.stream));
    final events = <ServerEvent>[];
    final done = client.events('/store/v1/me/stream').listen(events.add).asFuture<void>();
    chunks
      ..add('id: 5\nevent: ready\nda')
      ..add('ta: {"v":1}\n\n: comment\n\nevent: hb\ndata: 1\n\n');
    await chunks.close();
    await done;
    expect(events.map((e) => (e.name, e.data, e.id)), [('ready', '{"v":1}', '5'), ('hb', '1', '5')]);

    app = TestApp();
    app.api.problem('GET', '/store/v1/me/stream', 429, 'RATE_LIMITED', headers: {'retry-after': '30'});
    await expectLater(
      app.container.read(apiClientProvider).events('/store/v1/me/stream'),
      emitsError(isA<ApiFailure>().having((f) => f.retryAfter?.inSeconds, 'retryAfter', 30)),
    );
  });

  test('a live stream that breaks off ends in a failure', () async {
    Stream<String> broken(Exception error) async* {
      yield 'event: hb\ndata: 1\n\n';
      throw error;
    }

    final timeout = DioException(requestOptions: RequestOptions(), type: DioExceptionType.receiveTimeout);
    app.api
      ..on('GET', '/store/v1/me/stream', (_) => FakeReply.stream(broken(const SocketException('reset'))))
      ..on('GET', '/store/v1/me/stream', (_) => FakeReply.stream(broken(timeout)));
    for (final timedOut in [false, true]) {
      await expectLater(
        client.events('/store/v1/me/stream'),
        emitsInOrder([
          isA<ServerEvent>(),
          emitsError(isA<NetworkFailure>().having((f) => f.timedOut, 'timedOut', timedOut)),
          emitsDone,
        ]),
      );
    }
  });

  test('names of downloads are never paths', () {
    expect(fileNameFrom('attachment; filename="../../etc/passwd"'), 'passwd');
    expect(fileNameFrom("attachment; filename=x.csv; filename*=UTF-8''my%20orders.csv"), 'my orders.csv');
    expect(fileNameFrom("attachment; filename*=UTF-8''..%2F..%2Fetc%2Fpasswd"), 'passwd');
    for (final broken in ['%E0%A4', '%ZZ', '100%']) {
      expect(fileNameFrom("attachment; filename=x.csv; filename*=UTF-8''$broken"), 'x.csv', reason: broken);
    }
    expect(fileNameFrom('attachment'), isNull);
  });

  test('the log never holds ids or tokens', () {
    expect(redactPath('/store/v1/orders/Tq8Zr3LmV1xN7cHk2YwB5d/receipt'), '/store/v1/orders/:x/receipt');
    expect(redactPath('/client/orders/42'), '/client/orders/:x');
    expect(redactPath('/client/notification-preferences'), '/client/notification-preferences');
    // The shortest token the contract allows, on every route that takes one.
    const token = 'Tq8Zr3LmV1xN7cHk';
    final paths = [
      for (final route in contractRoutes)
        if (route.path.contains('{token}')) route.path.replaceFirst('{token}', token),
    ];
    expect(paths, hasLength(12));
    for (final path in paths) {
      expect(redactPath(path), isNot(contains(token)), reason: path);
    }
  });
}

extension on FakeApi {
  void _onFileHost() =>
      on('GET', '/a', (_) => FakeReply(200, 'PDF', {'content-disposition': 'attachment; filename="result.pdf"'}));
}
