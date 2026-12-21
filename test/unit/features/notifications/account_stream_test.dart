import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/live/live_events.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/notifications/application/account_stream.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';

void main() {
  late TestApp app;
  late List<StreamController<String>> bodies;

  setUp(() {
    app = TestApp();
    bodies = [];
    for (final path in ['/store/v1/me/stream', '/client/stream']) {
      app.api.on('GET', path, (_) {
        bodies.add(StreamController<String>());
        return FakeReply.stream(bodies.last.stream);
      });
    }
  });

  List<String> opened() => [
    for (final request in app.api.requests)
      if (request.path.endsWith('/stream')) request.path,
  ];

  test('opens the stream of the account family, and none while nobody is signed in', () async {
    app.watch(accountStreamProvider);
    await pumpEventQueue();
    expect(app.container.read(accountStreamProvider), isNull);
    expect(opened(), isEmpty);

    await app.signIn(AccountFamily.client);
    await pumpEventQueue();
    expect(opened(), ['/client/stream']);
  });

  test('leaves with a sign-out, and another account gets a stream of its own', () async {
    app.watch(accountStreamProvider);
    await app.signIn(AccountFamily.store);
    await pumpEventQueue();
    bodies.single.add('id: i7\nevent: unread.changed\ndata: {"unread":1}\n\n');
    await pumpEventQueue();

    app.api.on('POST', '/client/auth/logout', (_) => FakeReply(204, null));
    await app.container.read(sessionControllerProvider.notifier).signOut();
    await pumpEventQueue();
    expect(app.container.read(accountStreamProvider), isNull);
    expect(bodies.single.hasListener, isFalse);

    await app.signIn(AccountFamily.client);
    await pumpEventQueue();
    expect(opened(), ['/store/v1/me/stream', '/client/stream']);
    // The cursor of the account before stays behind.
    expect(app.api.requests.last.query, isEmpty);
  });

  test('delivers a notification and a message once, and everything else each time', () async {
    await app.signIn(AccountFamily.store);
    final seen = <String>[];
    app.watch(accountStreamProvider)!.events.listen((LiveStreamEvent event) => seen.add(event.name));
    await pumpEventQueue();
    for (var time = 0; time < 2; time++) {
      bodies.single
        ..add('event: notification.created\ndata: {"item":{"id":41},"unread":3,"live":true}\n\n')
        ..add('event: ticket.message.created\ndata: {"number":"T-1","message":{"id":41}}\n\n')
        ..add('event: unread.changed\ndata: {"unread":3}\n\n');
    }
    await pumpEventQueue();
    expect(seen, ['notification.created', 'ticket.message.created', 'unread.changed', 'unread.changed']);
  });
}
