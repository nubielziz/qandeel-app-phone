import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/live/live_connection.dart';
import 'package:imei_hub/core/live/live_events.dart';
import 'package:imei_hub/core/live/live_lifecycle.dart';
import 'package:imei_hub/core/session/account_family.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';

const _path = '/store/v1/me/stream';

/// A stream as a feature runs it: the real network code and a new connection in every build.
final _streamProvider = Provider.autoDispose<LiveConnection>((ref) {
  final api = ref.watch(apiClientProvider);
  final connection = LiveConnection(
    open: (cursor, cancellation) => api.events(_path, query: {'cursor': cursor}, cancellation: cancellation),
    clock: ref.watch(clockProvider),
  );
  ref.runLive(connection);
  return connection;
});

void main() {
  late TestApp app;
  late DateTime now;
  late List<StreamController<String>> bodies;

  setUp(() {
    now = DateTime.utc(2026, 11, 15);
    app = TestApp(clock: () => now);
    bodies = [];
  });

  void serveStreams() => app.api.on('GET', _path, (_) {
    bodies.add(StreamController<String>());
    return FakeReply.stream(bodies.last.stream);
  });

  void report({required bool active}) => app.container.read(appActiveProvider.notifier).report(active: active);

  Future<void> send(String frames) async {
    bodies.last.add(frames);
    await pumpEventQueue();
  }

  test('runs while the app is active and sends its cursor when it comes back', () async {
    serveStreams();
    final connection = app.watch(_streamProvider);
    await pumpEventQueue();
    await send('event: ready\ndata: {"resumed":false}\n\nid: i9\nevent: unread.changed\ndata: {"unread":1}\n\n');
    expect(connection.status, LiveStatus.open);

    report(active: false);
    await pumpEventQueue();
    expect(connection.status, LiveStatus.idle);
    expect(bodies.single.hasListener, isFalse);

    now = now.add(const Duration(minutes: 1));
    report(active: true);
    await pumpEventQueue();
    expect(app.api.requests.last.query, {
      'cursor': ['i9'],
    });
    expect(bodies, hasLength(2));
  });

  test('does not connect before the app is active', () async {
    serveStreams();
    report(active: false);
    final connection = app.watch(_streamProvider);
    await pumpEventQueue();
    expect(app.api.requests, isEmpty);

    report(active: true);
    await pumpEventQueue();
    expect(connection.status, LiveStatus.connecting);
    expect(app.api.requests, hasLength(1));
  });

  test('is closed with its provider', () async {
    serveStreams();
    final subscription = app.container.listen(_streamProvider, (_, _) {});
    final connection = subscription.read();
    final done = connection.events.drain<void>();
    await pumpEventQueue();

    subscription.close();
    await pumpEventQueue();
    await done;
    expect(connection.status, LiveStatus.idle);
    expect(bodies.single.hasListener, isFalse);
    report(active: false);
    report(active: true);
    await pumpEventQueue();
    expect(app.api.requests, hasLength(1));
  });

  for (final (name, cut) in <(String, Future<void> Function(StreamController<String>))>[
    ('ends', (body) => body.close()),
    ('breaks', (body) async => body.addError(const SocketException('reset'))),
  ]) {
    test('waits to reconnect when the body $name', () async {
      serveStreams();
      final connection = app.watch(_streamProvider);
      await pumpEventQueue();
      await send('event: ready\ndata: {}\n\n');

      unawaited(cut(bodies.single));
      await pumpEventQueue();
      expect(connection.status, LiveStatus.waiting);
    });
  }

  test('a 401 before the stream stops it and ends the session', () async {
    await app.storeSession(AccountFamily.store);
    final ended = <Failure>[];
    app.container.read(sessionSignalsProvider).ended.listen(ended.add);
    app.api.problem('GET', _path, 401, 'UNAUTHORIZED');

    final connection = app.watch(_streamProvider);
    await pumpEventQueue();
    expect(connection.status, LiveStatus.stopped);
    expect(ended, hasLength(1));
  });

  test('a refusal of the network the phone was in is over at the next return', () async {
    app.api.problem('GET', _path, 403, 'FORBIDDEN');
    final connection = app.watch(_streamProvider);
    final again = <ReadAgainReason>[];
    connection.readAgain.listen(again.add);
    await pumpEventQueue();
    expect(connection.status, LiveStatus.stopped);

    serveStreams();
    report(active: false);
    await pumpEventQueue();
    expect(app.api.requests, hasLength(1));
    report(active: true);
    await pumpEventQueue();
    await send('event: ready\ndata: {}\n\n');
    expect(connection.status, LiveStatus.open);
    expect(again, [ReadAgainReason.ready]);
    expect(app.api.requests, hasLength(2));
  });

  test('a 429 before the stream is waited out, not tried again at once', () async {
    app.api.problem('GET', _path, 429, 'RATE_LIMITED', headers: {'retry-after': '60'});

    final connection = app.watch(_streamProvider);
    await pumpEventQueue();
    expect(connection.status, LiveStatus.waiting);

    report(active: false);
    report(active: true);
    await pumpEventQueue();
    expect(connection.status, LiveStatus.waiting);
    expect(app.api.requests, hasLength(1));
  });
}
