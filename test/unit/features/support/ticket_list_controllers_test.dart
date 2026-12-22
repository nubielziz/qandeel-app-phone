import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/support/application/support_providers.dart';
import 'package:imei_hub/features/support/application/ticket_list_controllers.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'support_server.dart';

Map<String, Object?> _row(int number, {bool hasUnread = false, bool portal = false}) => {
  'number': 'T-$number',
  'subject': 'Ticket $number',
  'category': 'billing',
  'status': 'pending',
  'orderId': null,
  'createdAt': at(0),
  'updatedAt': at(2),
  'lastMessageAt': at(1),
  'lastMessageFrom': 'support',
  'hasUnread': hasUnread,
  if (portal) 'id': number else 'token': 'token-of-ticket-$number-000',
};

void main() {
  late DateTime now;
  late TestApp app;
  late SupportServer server;

  /// The tickets a list read finds now.
  late List<Map<String, Object?>> rows;

  setUp(() {
    now = DateTime.utc(2026, 11, 15);
    app = TestApp(clock: () => now);
    server = SupportServer(app);
    rows = [_row(1)];
    for (final path in ['/store/v1/me/tickets', '/client/tickets']) {
      app.api.on('GET', path, (request) => pageOf(rows, request));
    }
  });

  int reads(String path) => app.api.sent('GET', path).length;

  /// Signs in inside [time] and opens the account stream's first link.
  void signIn(FakeAsync time, AccountFamily family) {
    app.signIn(family).ignore();
    time.elapse(Duration.zero);
  }

  void send(FakeAsync time, String frames) {
    server.send(frames);
    time.elapse(Duration.zero);
  }

  group('the list', () {
    test('asks for 25 tickets, newest activity first, of the chosen statuses', () async {
      await app.signIn(AccountFamily.store);
      app.watch(ticketListProvider);
      await pumpEventQueue();
      final row = app.container.read(ticketListProvider).requireValue.items.single;
      expect(row.access, const TicketByToken('token-of-ticket-1-000'));
      expect(row.activityAt, DateTime.utc(2026, 11, 15, 10, 1));
      expect((row.lastMessageFrom, row.category), (MessageSender.support, TicketCategory.billing));
      expect(app.api.sent('GET', '/store/v1/me/tickets').single.query, {
        '_start': ['0'],
        '_end': ['25'],
        '_sort': ['updatedAt'],
        '_order': ['desc'],
      });

      app.watch(ticketStatusFilterProvider);
      app.container.read(ticketStatusFilterProvider.notifier).show({TicketStatus.newTicket, TicketStatus.open});
      await pumpEventQueue();
      expect(app.api.sent('GET', '/store/v1/me/tickets').last.query['status'], ['new', 'open']);
    });

    test('of a merchant opens its rows by id', () async {
      rows = [_row(7, portal: true)];
      await app.signIn(AccountFamily.client);
      app.watch(ticketListProvider);
      await pumpEventQueue();
      expect(app.container.read(ticketListProvider).requireValue.items.single.access, const TicketById(7));
    });

    test('is read once for a burst of events, and not when support reads', () {
      fakeAsync((time) {
        signIn(time, AccountFamily.store);
        app.watch(ticketListProvider);
        time.elapse(Duration.zero);
        send(time, readFrame('support', 1));
        time.elapse(const Duration(seconds: 5));
        expect(reads('/store/v1/me/tickets'), 1);

        for (var i = 0; i < 5; i++) {
          send(time, updatedFrame('open', i));
          send(time, messageFrame(messageJson(10 + i)));
        }
        time.elapse(const Duration(milliseconds: 399));
        expect(reads('/store/v1/me/tickets'), 1);
        time.elapse(const Duration(milliseconds: 1));
        expect(reads('/store/v1/me/tickets'), 2);

        send(time, readFrame('you', 2));
        time.elapse(const Duration(milliseconds: 1999));
        expect(reads('/store/v1/me/tickets'), 2);
        time.elapse(const Duration(milliseconds: 1));
        expect(reads('/store/v1/me/tickets'), 3);
      });
    });

    test('keeps the rows the person scrolled to when an event comes, at most 50 to a request', () {
      fakeAsync((time) {
        rows = [for (var number = 0; number < 200; number++) _row(number)];
        signIn(time, AccountFamily.store);
        app.watch(ticketListProvider);
        time.elapse(Duration.zero);
        for (var page = 0; page < 2; page++) {
          app.container.read(ticketListProvider.notifier).loadMore();
          time.elapse(Duration.zero);
        }

        rows[60] = _row(60, hasUnread: true);
        send(time, updatedFrame('open', 3));
        time.elapse(const Duration(seconds: 1));
        final list = app.container.read(ticketListProvider).requireValue.items;
        expect(list.map((row) => row.number), [for (var number = 0; number < 75; number++) 'T-$number']);
        expect(list[60].hasUnread, isTrue);
        final again = app.api.sent('GET', '/store/v1/me/tickets').skip(3);
        expect(again.map((request) => '${request.query['_start']}-${request.query['_end']}'), [
          '[0]-[50]',
          '[50]-[75]',
        ]);
      });
    });
  });

  group('the unread dot', () {
    bool dot() => app.container.read(unreadTicketsProvider);

    test('looks at the 50 most recently active tickets and follows the events', () {
      fakeAsync((time) {
        rows = [_row(1), _row(2, hasUnread: true)];
        signIn(time, AccountFamily.client);
        app.watch(unreadTicketsProvider);
        time.elapse(Duration.zero);
        expect(dot(), isTrue);
        expect(app.api.sent('GET', '/client/tickets').single.query['_end'], ['50']);

        send(time, readFrame('you', 3, number: 'T-2'));
        expect(dot(), isFalse);
        send(time, updatedFrame('open', 3, number: 'T-9', hasUnread: true));
        expect(dot(), isTrue);
        send(time, readFrame('support', 3, number: 'T-9'));
        expect(dot(), isTrue);
        send(time, updatedFrame('open', 4, number: 'T-9'));
        expect(dot(), isFalse);
        expect(reads('/client/tickets'), 1);
      });
    });

    group('knows more than an answer that is older than an event', () {
      late Completer<FakeReply> answer;

      /// Holds the next read of the list back.
      void hold() {
        answer = Completer<FakeReply>();
        app.api.on('GET', '/client/tickets', (_) => answer.future);
      }

      void answers(FakeAsync time, List<Map<String, Object?>> rows) {
        answer.complete(FakeReply(200, rows, {'x-total-count': '${rows.length}'}));
        time.elapse(Duration.zero);
      }

      /// Shows the dot and holds the read of a navigation back.
      void navigate(FakeAsync time) {
        signIn(time, AccountFamily.client);
        app.watch(unreadTicketsProvider);
        time.elapse(Duration.zero);
        hold();
        now = now.add(const Duration(seconds: 15));
        app.container.read(unreadTicketsProvider.notifier).onNavigation().ignore();
        time.elapse(Duration.zero);
        expect(reads('/client/tickets'), 2);
      }

      test('a reply that came during a read', () {
        fakeAsync((time) {
          navigate(time);
          send(time, updatedFrame('pending', 3, number: 'T-1', hasUnread: true));
          expect(dot(), isTrue);
          answers(time, [_row(1)]);
          expect(dot(), isTrue);
          expect(reads('/client/tickets'), 2);
        });
      });

      test('what the person read during a read', () {
        fakeAsync((time) {
          rows = [_row(1, hasUnread: true)];
          navigate(time);
          send(time, readFrame('you', 3, number: 'T-1'));
          expect(dot(), isFalse);
          answers(time, [_row(1, hasUnread: true)]);
          expect(dot(), isFalse);
        });
      });

      test('a reply that came during the first read, before which nothing is known', () {
        fakeAsync((time) {
          app = TestApp(clock: () => now);
          server = SupportServer(app);
          hold();
          signIn(time, AccountFamily.client);
          app.watch(unreadTicketsProvider);
          time.elapse(Duration.zero);
          send(time, updatedFrame('pending', 3, number: 'T-1', hasUnread: true));
          expect(dot(), isFalse);
          answers(time, [_row(1)]);
          expect(dot(), isTrue);
        });
      });
    });

    test('reads again on a navigation, at most every 15 seconds, and when events may be missing', () {
      fakeAsync((time) {
        signIn(time, AccountFamily.store);
        app.watch(unreadTicketsProvider);
        time.elapse(Duration.zero);
        final controller = app.container.read(unreadTicketsProvider.notifier);

        now = now.add(const Duration(seconds: 14));
        controller.onNavigation().ignore();
        time.elapse(Duration.zero);
        expect(reads('/store/v1/me/tickets'), 1);

        rows = [_row(1, hasUnread: true)];
        now = now.add(const Duration(seconds: 1));
        controller.onNavigation().ignore();
        controller.onNavigation().ignore();
        time.elapse(Duration.zero);
        expect(reads('/store/v1/me/tickets'), 2);
        expect(dot(), isTrue);

        rows = [];
        send(time, 'event: resync\ndata: {"topics":["tickets"]}\n\n');
        expect(reads('/store/v1/me/tickets'), 3);
        expect(dot(), isFalse);
      });
    });

    test('never reads twice at once: what is asked during a read is read once after it', () {
      fakeAsync((time) {
        final first = Completer<FakeReply>();
        app = TestApp(clock: () => now);
        server = SupportServer(app);
        app.api
          ..on('GET', '/store/v1/me/tickets', (_) => first.future)
          ..on('GET', '/store/v1/me/tickets', (_) => FakeReply(200, <Object>[], const {'x-total-count': '0'}));
        signIn(time, AccountFamily.store);
        app.watch(unreadTicketsProvider);
        time.elapse(Duration.zero);
        for (var i = 0; i < 3; i++) {
          send(time, 'event: resync\ndata: {"topics":["tickets"]}\n\n');
        }
        expect(reads('/store/v1/me/tickets'), 1);
        first.complete(FakeReply(200, [_row(1, hasUnread: true)], const {'x-total-count': '1'}));
        time.elapse(Duration.zero);
        expect(reads('/store/v1/me/tickets'), 2);
        expect(dot(), isFalse);
      });
    });

    test('and the list go on after an answer without a key it should have', () async {
      app.api.example('GET', '/store/v1/me');
      rows = [_row(1)..remove('lastMessageFrom')];
      await app.signIn(AccountFamily.store);
      app
        ..watch(unreadTicketsProvider)
        ..watch(ticketListProvider);
      await pumpEventQueue();
      expect(app.container.read(ticketListProvider).error, isA<InvalidResponseFailure>());
      expect(dot(), isFalse);

      rows = [_row(1, hasUnread: true)];
      now = now.add(const Duration(minutes: 1));
      await app.container.read(unreadTicketsProvider.notifier).onNavigation();
      await app.container.read(ticketListProvider.notifier).refresh();
      expect(dot(), isTrue);
      expect(app.container.read(ticketListProvider).requireValue.items, hasLength(1));
    });

    test('stops after a 401 or 403 and keeps the last value after another failure', () async {
      rows = [_row(1, hasUnread: true)];
      await app.signIn(AccountFamily.client);
      app.watch(unreadTicketsProvider);
      await pumpEventQueue();
      final controller = app.container.read(unreadTicketsProvider.notifier);

      app.api.problem('GET', '/client/tickets', 500, 'INTERNAL_ERROR');
      now = now.add(const Duration(minutes: 1));
      await controller.onNavigation();
      expect(dot(), isTrue);

      app.api.problem('GET', '/client/tickets', 403, 'RANK_NOT_ALLOWED');
      now = now.add(const Duration(minutes: 1));
      await controller.onNavigation();
      final asked = reads('/client/tickets');
      now = now.add(const Duration(minutes: 1));
      await controller.onNavigation();
      expect(reads('/client/tickets'), asked);
      expect(dot(), isTrue);

      // The refusal can have come from the network the phone was in: a return asks once more.
      app.api.reply('GET', '/client/tickets', <Object>[], headers: {'x-total-count': '0'});
      app.container.read(appActiveProvider.notifier).report(active: false);
      app.container.read(appActiveProvider.notifier).report(active: true);
      await pumpEventQueue();
      expect(reads('/client/tickets'), asked + 1);
      expect(dot(), isFalse);
      now = now.add(const Duration(minutes: 1));
      await controller.onNavigation();
      expect(reads('/client/tickets'), asked + 2);
    });

    test('is off while signed out, with no request, and goes with a sign-out', () async {
      app.watch(unreadTicketsProvider);
      await pumpEventQueue();
      await app.container.read(unreadTicketsProvider.notifier).onNavigation();
      expect(dot(), isFalse);
      expect(app.api.requests, isEmpty);

      rows = [_row(1, hasUnread: true)];
      await app.signIn(AccountFamily.store);
      await pumpEventQueue();
      expect(dot(), isTrue);
      app.api.on('POST', '/store/v1/auth/logout', (_) => FakeReply(204, null));
      await app.container.read(sessionControllerProvider.notifier).signOut();
      await pumpEventQueue();
      expect(dot(), isFalse);
    });
  });

  test('the tickets of a guest are listed newest first, and only while signed out', () async {
    final tickets = app.container.read(guestTicketsProvider);
    await tickets.remember('first-token', label: 'T-1');
    await tickets.remember('second-token', label: 'T-2');
    app.container.read(sessionControllerProvider);
    await pumpEventQueue();
    app.watch(guestTicketListProvider);
    await pumpEventQueue();
    List<String> listed() => [
      for (final ticket in app.container.read(guestTicketListProvider).requireValue) ticket.label,
    ];
    expect(listed(), ['T-2', 'T-1']);

    await app.signIn(AccountFamily.store);
    await pumpEventQueue();
    expect(listed(), isEmpty);

    app.api.on('POST', '/store/v1/auth/logout', (_) => FakeReply(204, null));
    await app.container.read(sessionControllerProvider.notifier).signOut();
    await pumpEventQueue();
    expect(listed(), ['T-2', 'T-1']);
  });

  test('a file of a message is downloaded from where the API points', () async {
    app.api
      ..on(
        'GET',
        '/store/v1/tickets/{token}/files/{fileId}',
        (_) => FakeReply(302, null, const {'location': 'https://files.example/scan'}),
      )
      ..on('GET', '/store/v1/tickets/{token}/files/{fileId}', (_) => problemReply(404, 'NOT_FOUND'));
    app.api.on('GET', '/scan', (_) => FakeReply(200, 'content', const {'content-type': 'application/pdf'}));
    const TicketFile file = (
      access: TicketByToken(token),
      file: TicketAttachment(id: 9, name: 'scan.pdf', mimeType: 'application/pdf', size: 7),
    );
    app.watch(ticketFileProvider(file));
    final controller = app.container.read(ticketFileProvider(file).notifier);
    final downloaded = await controller.download();
    expect(
      app.api.sent('GET', '/store/v1/tickets/{token}/files/{fileId}').single.path,
      '/store/v1/tickets/$token/files/9',
    );
    expect((downloaded!.name, downloaded.bytes.length), ('scan.pdf', 7));
    expect(await controller.download(), isNull);
    expect(app.container.read(ticketFileProvider(file)).failure!.code, 'NOT_FOUND');
    expect(app.container.read(ticketFileProvider(file)), isA<ActionFailed<Object?>>());
  });

  test('a merchant file comes through its ticket, and a token is one encoded part of a path', () async {
    app.api.problem('GET', '/client/tickets/{id}/files/{fileId}', 404, 'NOT_FOUND');
    server.onRead = (_) => problemReply(404, 'NOT_FOUND');
    await app.signIn(AccountFamily.client);
    final repository = app.container.read(supportRepositoryProvider);
    const attachment = TicketAttachment(id: 9, name: 'scan.pdf', mimeType: 'application/pdf', size: 7);
    await expectLater(repository.download(const TicketById(7), attachment), throwsA(isA<ApiFailure>()));
    await expectLater(repository.read(const TicketByToken('a b?c')), throwsA(isA<ApiFailure>()));
    expect(
      [for (final request in app.api.requests.skip(app.api.requests.length - 2)) request.uri.path],
      ['/client/tickets/7/files/9', '/store/v1/tickets/a%20b%3Fc'],
    );
  });

  test('a row does not show its token when it is printed', () async {
    await app.signIn(AccountFamily.store);
    app.watch(ticketListProvider);
    await pumpEventQueue();
    final row = app.container.read(ticketListProvider).requireValue.items.single;
    expect('$row ${row.access}', isNot(contains('token-of-ticket')));
  });
}
