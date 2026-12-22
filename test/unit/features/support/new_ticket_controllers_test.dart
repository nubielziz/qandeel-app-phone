import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/support/application/new_ticket_controllers.dart';
import 'package:imei_hub/features/support/application/ticket_list_controllers.dart';
import 'package:imei_hub/features/support/domain/attachments.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_forms.dart';

import '../../../support/contract.dart';
import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import '../orders/orders_fixtures.dart' show orderRow;
import 'support_server.dart';

const _orderToken = 'T7kq2Zp9Xw4Ld1Hn6Rb3Yc';
const _public = '/store/v1/tickets';

const _form = GuestTicketForm(email: ' guest@example.com ', subject: ' A question ', message: ' Hello ');
const _account = AccountTicketForm(subject: ' A question ', message: ' Hello ');

/// The answer to opening a ticket.
Map<String, Object?> _created({String? token, int? id}) => {
  ...ticketJson(messages: [messageJson(1, from: 'you')]),
  'resolvedAt': null,
  'seenBySupportAt': null,
  'token': ?token,
  'id': ?id,
};

void main() {
  late TestApp app;

  setUp(() => app = TestApp());

  Future<void> start() async {
    app.container.read(sessionControllerProvider);
    await pumpEventQueue();
  }

  Future<void> signOut(String path) async {
    app.api.on('POST', path, (_) => FakeReply(204, null));
    await app.container.read(sessionControllerProvider.notifier).signOut();
    await pumpEventQueue();
  }

  group('a ticket without an account', () {
    GuestTicketController form() {
      app.watch(guestTicketProvider);
      return app.container.read(guestTicketProvider.notifier);
    }

    ActionState<SentTicket> stateOf() => app.container.read(guestTicketProvider);

    void accept({String? token}) => app.api.on('POST', _public, (_) => FakeReply(201, _created(token: token)));

    Future<List<String>> saved() async => [
      for (final ticket in await app.container.read(guestTicketsProvider).all()) ticket.token,
    ];

    test('is sent with an anti-bot token; without an order it has no link, only the email', () async {
      accept();
      await start();
      final sent = await form().send(_form);
      expect(sent, const SentTicket(number: 'T-1042', page: null, email: 'guest@example.com'));
      final request = app.api.sent('POST', _public).single;
      expect(request.body, {
        'email': 'guest@example.com',
        'subject': 'A question',
        'message': 'Hello',
        'category': 'other',
      });
      expect(request.headers['x-turnstile-token'], 'token-1');
      expect(await saved(), isEmpty);
    });

    test('of an order opens its conversation and is remembered on the device', () async {
      accept(token: token);
      await start();
      app.watch(guestTicketListProvider);
      final sent = await form().send(
        const GuestTicketForm(
          name: ' Sara ',
          subject: 'A question',
          message: 'Hello',
          category: TicketCategory.wrongImei,
          order: 'https://shop.example/en/account/orders/$_orderToken',
        ),
      );
      await pumpEventQueue();
      expect(sent!.page, const AppDestination.guestTicket(token));
      expect(app.api.sent('POST', _public).single.body, {
        'name': 'Sara',
        'subject': 'A question',
        'message': 'Hello',
        'category': 'wrong_imei',
        'orderToken': _orderToken,
      });
      expect(await saved(), [token]);
      expect(app.container.read(guestTicketListProvider).requireValue.single.label, 'T-1042');
    });

    test('that the device cannot remember is still opened', () async {
      app = TestApp(overrides: [unwritableGuestTickets]);
      accept(token: token);
      await start();
      final sent = await form().send(_form);
      expect((sent!.number, sent.page), ('T-1042', const AppDestination.guestTicket(token)));
      expect(stateOf(), isA<ActionDone<SentTicket>>());
    });

    test('of somebody signed in is not remembered', () async {
      accept(token: token);
      await app.signIn(AccountFamily.store);
      expect((await form().send(_form))!.page, const AppDestination.guestTicket(token));
      expect(await saved(), isEmpty);
    });

    test('is remembered even when the form is left while it is sent', () async {
      final answer = Completer<FakeReply>();
      app.api.on('POST', _public, (_) => answer.future);
      await start();
      final screen = app.container.listen(guestTicketProvider, (_, _) {});
      final sending = app.container.read(guestTicketProvider.notifier).send(_form);
      await pumpEventQueue();
      screen.close();
      await pumpEventQueue();
      answer.complete(FakeReply(201, _created(token: token)));
      await sending;
      expect(await saved(), [token]);
    });

    test('that is answered after somebody signed in adds nothing', () async {
      final answer = Completer<FakeReply>();
      app.api.on('POST', _public, (_) => answer.future);
      await start();
      final sending = form().send(_form);
      await pumpEventQueue();
      await app.signIn(AccountFamily.store);
      answer.complete(FakeReply(201, _created(token: token)));
      await sending;
      expect(await saved(), isEmpty);
      expect(stateOf(), isA<ActionIdle<SentTicket>>());
    });

    test('asks for a new anti-bot token for every attempt', () async {
      app.api.problem('POST', _public, 403, 'TURNSTILE_FAILED');
      accept();
      await start();
      final controller = form();
      await controller.send(_form);
      expect(stateOf().failure!.code, 'TURNSTILE_FAILED');
      await controller.send(_form);
      expect(
        [for (final request in app.api.sent('POST', _public)) request.headers['x-turnstile-token']],
        ['token-1', 'token-2'],
      );
    });

    test('is not sent without the anti-bot token or with a form that is not complete', () async {
      await start();
      app.human.failure = const HumanCheckFailure(reason: 'closed');
      await form().send(_form);
      expect(stateOf().failure, isA<HumanCheckFailure>());

      app.human.failure = null;
      await form().send(const GuestTicketForm(subject: 'A question'));
      final failure = stateOf().failure! as ValidationFailure;
      expect([for (final field in failure.fields) field.field], ['email', 'message']);
      expect(app.human.asked, 0);
      expect(app.api.sent('POST', _public), isEmpty);
    });

    test('is sent once for two taps and is never repeated', () async {
      final answer = Completer<FakeReply>();
      app.api.on('POST', _public, (_) => answer.future);
      await start();
      final controller = form();
      final first = controller.send(_form);
      expect(await controller.send(_form), isNull);
      await pumpEventQueue();
      answer.complete(FakeReply.unreachable());
      expect(await first, isNull);
      expect(stateOf().failure, isA<NetworkFailure>());
      expect(app.api.sent('POST', _public), hasLength(1));
    });

    test('says in its own words that too many were sent, and that the order link is not known', () async {
      app.api
        ..problem('POST', _public, 429, 'RATE_LIMITED', headers: const {'retry-after': '600'})
        ..problem('POST', _public, 422, 'VALIDATION_FAILED', errors: [(field: 'orderToken', code: 'unknown_order')]);
      await start();
      final controller = form();
      await controller.send(_form);
      expect(
        failureText(stateOf().failure!),
        'You have sent several tickets in the last hour. Please wait before sending another.',
      );
      await controller.send(_form.copyWith(order: _orderToken));
      final refused = stateOf().failure! as ApiFailure;
      expect(
        fieldText(refused.field('orderToken')!),
        'We could not find an order for this link. Check it or leave it empty.',
      );
    });
  });

  group('the orders a ticket can be about', () {
    const retail = '/store/v1/me/orders';
    const merchant = '/client/orders';

    List<Object?> retailRows(List<int> ids) => [
      for (final id in ids)
        {...(contractRoute('GET', retail).example! as List<dynamic>).first as Map<String, dynamic>, 'id': id},
    ];

    FakeReply page(List<Object?> rows) => FakeReply(200, rows, {'x-total-count': '${rows.length}'});

    Future<List<(int, String)>> choices(int? named) async {
      app.watch(ticketOrderChoicesProvider(named));
      await pumpEventQueue();
      return [
        for (final choice in app.container.read(ticketOrderChoicesProvider(named)).requireValue)
          (choice.id, choice.number),
      ];
    }

    test('are the 50 newest of a customer, with the named one that is not among them first', () async {
      app.api.on('GET', retail, (_) => page(retailRows([12, 9])));
      await app.signIn(AccountFamily.store);
      expect(await choices(3), [(3, 'SF-3'), (12, 'SF-12'), (9, 'SF-9')]);
      expect(app.api.sent('GET', retail).single.query, {
        '_start': ['0'],
        '_end': ['50'],
      });
      expect(app.api.sent('GET', merchant), isEmpty);
    });

    test('are the 50 newest of a merchant', () async {
      app.api.on('GET', merchant, (_) => page([orderRow(id: 12), orderRow(id: 9)]));
      await app.signIn(AccountFamily.client);
      expect(await choices(9), [(12, '#12'), (9, '#9')]);
      expect(app.api.sent('GET', merchant).single.query, {
        '_start': ['0'],
        '_end': ['50'],
        '_sort': ['createdAt'],
        '_order': ['desc'],
      });
      final first = app.container.read(ticketOrderChoicesProvider(9)).requireValue.first;
      expect(first.service, isNotEmpty);
      expect(first.date, isNotNull);
    });

    test('are only the named one when the orders cannot be read', () async {
      app.api.problem('GET', retail, 500, 'INTERNAL_ERROR');
      await app.signIn(AccountFamily.store);
      expect(await choices(5), [(5, 'SF-5')]);
      expect(await choices(null), isEmpty);
    });

    test('stay as they were when a later read fails', () async {
      app.api
        ..on('GET', retail, (_) => page(retailRows([12])))
        ..problem('GET', retail, 500, 'INTERNAL_ERROR');
      await app.signIn(AccountFamily.store);
      await choices(null);
      await app.container.read(ticketOrderChoicesProvider(null).notifier).refresh();
      expect(await choices(null), [(12, 'SF-12')]);
    });

    test('are read in silence when the form is closed meanwhile', () async {
      final answer = Completer<FakeReply>();
      app.api.on('GET', '/store/v1/me/orders', (_) => answer.future);
      await app.signIn(AccountFamily.store);
      final form = app.container.listen(ticketOrderChoicesProvider(null), (_, _) {});
      await pumpEventQueue();
      form.close();
      await pumpEventQueue();
      answer.complete(problemReply(500, 'INTERNAL_ERROR'));
      await pumpEventQueue();
      expect(app.api.sent('GET', '/store/v1/me/orders'), hasLength(1));
    });

    test('start empty for another account, and an answer of the one before is dropped', () async {
      final late = Completer<FakeReply>();
      app.api
        ..on('GET', retail, (_) => page(retailRows([12])))
        ..on('GET', retail, (_) => late.future)
        ..on('GET', merchant, (_) => page([orderRow(id: 4)]));
      await app.signIn(AccountFamily.store);
      await choices(null);
      app.container.read(ticketOrderChoicesProvider(null).notifier).refresh().ignore();
      await pumpEventQueue();
      await signOut('/client/auth/logout');
      expect(app.container.read(ticketOrderChoicesProvider(null)).value, isNull);
      await app.signIn(AccountFamily.client);
      late.complete(page(retailRows([12])));
      expect(await choices(null), [(4, '#4')]);
    });
  });

  group('a ticket of an account', () {
    /// What the form of a screen shows: the files and the submission.
    NewTicketController form() {
      app
        ..watch(newTicketFilesProvider)
        ..watch(newTicketProvider);
      return app.container.read(newTicketProvider.notifier);
    }

    NewTicketFilesController files() => app.container.read(newTicketFilesProvider.notifier);
    Attachments chips() => app.container.read(newTicketFilesProvider);
    Failure? failure() => app.container.read(newTicketProvider).failure;

    test('of a customer carries its files and opens by its token', () async {
      app.api
        ..on('POST', '/store/v1/files', (_) => FakeReply(201, storedFile(901)))
        ..on('POST', '/store/v1/me/tickets', (_) => FakeReply(201, _created(token: token)));
      await app.signIn(AccountFamily.store);
      final controller = form();
      files().pick([pdf()]);
      await pumpEventQueue();
      final sent = await controller.send(_account.copyWith(orderId: 7));
      expect(sent, const SentTicket(number: 'T-1042', page: AppDestination.guestTicket(token)));
      expect(app.api.sent('POST', '/store/v1/me/tickets').single.body, {
        'subject': 'A question',
        'message': 'Hello',
        'category': 'other',
        'orderId': 7,
        'fileIds': [901],
      });
      expect(chips().chips, isEmpty);
    });

    test('of a merchant goes to the portal and opens by its id; the order named in advance goes along', () async {
      app.api
        ..on('POST', '/client/files', (_) => FakeReply(201, storedFile(905)))
        ..on('POST', '/client/tickets', (_) => FakeReply(201, _created(id: 7)));
      await app.signIn(AccountFamily.client);
      final controller = form();
      files().pick([pdf()]);
      await pumpEventQueue();
      final sent = await controller.send(const AccountTicketForm(subject: 'A question', orderId: 7));
      expect(sent!.page, const AppDestination.ticket(7));
      expect(app.api.sent('POST', '/client/tickets').single.body, {
        'subject': 'A question',
        'message': '',
        'category': 'other',
        'orderId': 7,
        'fileIds': [905],
      });
    });

    test('needs a message without a file, and waits for the uploads', () async {
      final answer = Completer<FakeReply>();
      app.api.on('POST', '/store/v1/files', (_) => answer.future);
      await app.signIn(AccountFamily.store);
      final controller = form();
      await controller.send(const AccountTicketForm(subject: 'A question'));
      expect((failure()! as ValidationFailure).fields.single.field, 'message');

      files().pick([pdf()]);
      await controller.send(_account);
      expect((failure()! as ValidationFailure).fields.single.code, 'uploads_running');
      expect(app.api.sent('POST', '/store/v1/me/tickets'), isEmpty);
    });

    test('keeps the files after a refusal and says the limit in its own words', () async {
      app.api
        ..on('POST', '/store/v1/files', (_) => FakeReply(201, storedFile(901)))
        ..problem('POST', '/store/v1/me/tickets', 429, 'RATE_LIMITED');
      await app.signIn(AccountFamily.store);
      final controller = form();
      files().pick([pdf()]);
      await pumpEventQueue();
      expect(await controller.send(_account), isNull);
      expect(failure()!.code, 'TICKET_LIMIT');
      expect(chips().fileIds, [901]);
    });

    test('is sent once for two taps, and the list is read again', () async {
      final answer = Completer<FakeReply>();
      app.api
        ..on('GET', '/store/v1/me/tickets', (_) => FakeReply(200, <Object>[], const {'x-total-count': '0'}))
        ..on('GET', '/store/v1/me/stream', (_) => FakeReply.stream(const Stream.empty()))
        ..on('POST', '/store/v1/me/tickets', (_) => answer.future);
      await app.signIn(AccountFamily.store);
      app.watch(ticketListProvider);
      await pumpEventQueue();
      final controller = form();
      final first = controller.send(_account);
      expect(await controller.send(_account), isNull);
      await pumpEventQueue();
      answer.complete(FakeReply(201, _created(token: token)));
      await first;
      await pumpEventQueue();
      expect(app.api.sent('POST', '/store/v1/me/tickets'), hasLength(1));
      expect(app.api.sent('GET', '/store/v1/me/tickets'), hasLength(2));
    });

    test('whose answer is lost has the list read again: it may be there', () async {
      app.api
        ..on('GET', '/store/v1/me/tickets', (_) => FakeReply(200, <Object>[], const {'x-total-count': '0'}))
        ..on('POST', '/store/v1/me/tickets', (_) => FakeReply.unreachable());
      await app.signIn(AccountFamily.store);
      app
        ..watch(ticketListProvider)
        ..watch(newTicketProvider);
      await pumpEventQueue();
      expect(await app.container.read(newTicketProvider.notifier).send(_account), isNull);
      await pumpEventQueue();
      expect(app.api.sent('GET', '/store/v1/me/tickets'), hasLength(2));
      expect(app.api.sent('POST', '/store/v1/me/tickets'), hasLength(1));
    });

    test('leaves nothing after a sign-out: the files go and a late answer changes nothing', () async {
      final upload = Completer<FakeReply>();
      final answer = Completer<FakeReply>();
      app.api
        ..on('POST', '/store/v1/files', (_) => FakeReply(201, storedFile(901)))
        ..on('POST', '/store/v1/files', (_) => upload.future)
        ..on('POST', '/store/v1/me/tickets', (_) => answer.future);
      await app.signIn(AccountFamily.store);
      final controller = form();
      files().pick([pdf()]);
      await pumpEventQueue();
      final sending = controller.send(_account);
      files().pick([pdf('second.pdf')]);
      await pumpEventQueue();
      await signOut('/store/v1/auth/logout');
      upload.complete(FakeReply(201, storedFile(902)));
      answer.complete(FakeReply(201, _created(token: token)));
      await sending;
      await pumpEventQueue();
      expect(chips().chips, isEmpty);
      expect(app.container.read(newTicketProvider), isA<ActionIdle<SentTicket>>());
    });
  });
}
