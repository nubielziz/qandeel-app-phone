import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/support/application/conversation_controller.dart';
import 'package:imei_hub/features/support/application/support_providers.dart';
import 'package:imei_hub/features/support/application/ticket_list_controllers.dart';
import 'package:imei_hub/features/support/data/ticket_dto.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/domain/ticket_access.dart';
import 'package:imei_hub/features/support/domain/ticket_chat.dart';

import '../../../support/fake_api.dart';
import '../../../support/test_app.dart';
import 'support_server.dart';

const _link = TicketByToken(token);
const _portal = TicketById(7);

/// Lets everything that is due now happen.
void settle(FakeAsync time) => time.elapse(Duration.zero);

void main() {
  late TestApp app;
  late SupportServer server;

  setUp(() {
    app = TestApp();
    server = SupportServer(app);
  });

  ConversationState stateOf(TicketAccess access) => app.container.read(conversationProvider(access));
  TicketChat chatOf([TicketAccess access = _link]) => (stateOf(access) as ConversationReady).chat;
  ConversationController controllerOf([TicketAccess access = _link]) =>
      app.container.read(conversationProvider(access).notifier);
  List<int> messagesOf([TicketAccess access = _link]) => [
    for (final message in chatOf(access).conversation.messages) message.id,
  ];

  /// A portal ticket without a session: nothing of it is shown, and a sign-in is asked for.
  void expectSignInAsked(TicketAccess access) {
    final failure = (stateOf(access) as ConversationFailed).failure as ApiFailure;
    expect((failure.status, failure.code), (401, ApiCodes.unauthorized));
  }

  void guest(FakeAsync time) {
    app.container.read(sessionControllerProvider);
    settle(time);
  }

  void signIn(FakeAsync time, AccountFamily family, {Map<String, Object?> account = const {}}) {
    app.signIn(family, account: account).ignore();
    settle(time);
  }

  void signOut(FakeAsync time, AccountFamily family) {
    final path = family == AccountFamily.client ? '/client/auth/logout' : '/store/v1/auth/logout';
    app.api.on('POST', path, (_) => FakeReply(204, null));
    app.container.read(sessionControllerProvider.notifier).signOut().ignore();
    settle(time);
  }

  /// Opens the conversation as a screen would.
  void open(FakeAsync time, [TicketAccess access = _link]) {
    app.watch(conversationProvider(access));
    settle(time);
  }

  /// A guest reading a conversation whose stream is live.
  void openLive(FakeAsync time) {
    guest(time);
    open(time);
    server.send(ready);
    time.elapse(const Duration(seconds: 1));
  }

  void sendOnStream(FakeAsync time, String frames) {
    server.send(frames);
    settle(time);
  }

  /// A screen that has drawn the conversation to its last message.
  void seeEnd(FakeAsync time, {bool onScreen = true, TicketAccess access = _link}) {
    controllerOf(access).seeEnd(onScreen: onScreen, lastMessageId: messagesOf(access).last);
    settle(time);
  }

  group('a link ticket', () {
    test('is read, opens its own stream and is read again when that becomes live', () {
      fakeAsync((time) {
        server.ticket = ticketJson(orderId: 12);
        guest(time);
        open(time);
        final chat = chatOf();
        expect(chat.ticket.number, 'T-1042');
        expect(chat.conversation.status, TicketStatus.open);
        expect(messagesOf(), [1, 2]);
        expect(chat.link, LinkStatus.idle);
        expect(chat.order, (reference: 'SF-12', page: null));
        expect(chat.newTicket, const AppDestination.support());
        expect(app.api.sent('GET', '/store/v1/tickets/{token}/stream'), hasLength(1));
        expect(server.reads, 1);

        server.ticket = ticketJson(messages: [messageJson(3)]);
        sendOnStream(time, ready);
        expect(chatOf().link, LinkStatus.live);
        time.elapse(const Duration(milliseconds: 400));
        expect(server.reads, 2);
        expect(messagesOf(), [1, 2, 3]);
      });
    });

    test('is read again when the stream says that events were missed', () {
      fakeAsync((time) {
        openLive(time);
        time.elapse(const Duration(seconds: 3));
        final reads = server.reads;
        sendOnStream(time, 'event: resync\ndata: {"topics":["tickets"]}\n\n');
        time.elapse(const Duration(milliseconds: 400));
        expect(server.reads, reads + 1);
      });
    });

    test('takes the events of its ticket, once each', () {
      fakeAsync((time) {
        openLive(time);
        sendOnStream(time, messageFrame(messageJson(3)));
        sendOnStream(time, messageFrame(messageJson(3)));
        sendOnStream(time, messageFrame(messageJson(9), number: 'T-2000'));
        sendOnStream(time, readFrame('support', 1));
        sendOnStream(time, updatedFrame('pending', 3));
        sendOnStream(time, 'event: ticket.updated\ndata: {"number":"T-1042","status":"new"}\n\n');
        final conversation = chatOf().conversation;
        expect(messagesOf(), [1, 2, 3]);
        expect(conversation.status, TicketStatus.pending);
        expect(conversation.receipt, (messageId: 1, seen: true));
      });
    });

    test('while the stream is lost it is read every 30 seconds, and not while it is live', () {
      fakeAsync((time) {
        openLive(time);
        sendOnStream(time, heartbeat);
        time.elapse(const Duration(seconds: 35));
        expect(server.reads, 2);

        server.streams.last.close().ignore();
        settle(time);
        expect(chatOf().link, LinkStatus.lost);
        server.onStream = (_) => problemReply(503, 'UNAVAILABLE');
        time.elapse(const Duration(seconds: 61));
        expect(server.reads, 4);

        server.onStream = null;
        while (server.streams.length == 1) {
          time.elapse(const Duration(seconds: 1));
        }
        sendOnStream(time, ready);
        expect(chatOf().link, LinkStatus.live);
        time.elapse(const Duration(seconds: 3));
        final reads = server.reads;
        sendOnStream(time, heartbeat);
        time.elapse(const Duration(seconds: 40));
        expect(server.reads, reads);
      });
    });

    test('a stream that is refused for good leaves the reading, until the ticket itself is gone', () {
      fakeAsync((time) {
        server.onStream = (_) => problemReply(404, 'NOT_FOUND');
        guest(time);
        open(time);
        time.elapse(const Duration(seconds: 1));
        final reads = server.reads;
        time.elapse(const Duration(seconds: 61));
        expect(server.reads, reads + 2);
        expect(app.api.sent('GET', '/store/v1/tickets/{token}/stream'), hasLength(1));

        server.onRead = (_) => problemReply(404, 'NOT_FOUND');
        time.elapse(const Duration(seconds: 31));
        expect(stateOf(_link), isA<ConversationEnded>());
        final last = server.reads;
        time.elapse(const Duration(minutes: 5));
        expect(server.reads, last);
      });
    });

    test('a stream limit leaves the reading every 30 seconds', () {
      fakeAsync((time) {
        server.onStream = (_) => problemReply(429, 'RATE_LIMITED');
        guest(time);
        open(time);
        time.elapse(const Duration(seconds: 91));
        expect(server.reads, 4);
        expect(chatOf().link, LinkStatus.idle);
      });
    });

    test('is not read while the app is away, and at once when it comes back', () {
      fakeAsync((time) {
        openLive(time);
        app.container.read(appActiveProvider.notifier).report(active: false);
        time.elapse(const Duration(minutes: 5));
        expect(server.reads, 2);
        expect(server.streams.single.hasListener, isFalse);

        app.container.read(appActiveProvider.notifier).report(active: true);
        time.elapse(const Duration(seconds: 1));
        expect(server.reads, 3);
      });
    });

    test('keeps what is on screen when a later read fails, and says why the first one did', () {
      fakeAsync((time) {
        server.onRead = (_) => problemReply(429, 'RATE_LIMITED', headers: const {'retry-after': '40'});
        guest(time);
        open(time);
        final failed = stateOf(_link) as ConversationFailed;
        expect((failed.failure as ApiFailure).retryAfter, const Duration(seconds: 40));

        server.onRead = null;
        controllerOf().refresh().ignore();
        settle(time);
        expect(messagesOf(), [1, 2]);

        server.onRead = (_) => problemReply(500, 'INTERNAL_ERROR');
        controllerOf().refresh().ignore();
        settle(time);
        expect(messagesOf(), [1, 2]);
      });
    });

    test('whose link has ended says so and forgets the saved token', () {
      for (final refusal in [problemReply(404, 'NOT_FOUND'), problemReply(422, 'VALIDATION_FAILED')]) {
        fakeAsync((time) {
          app = TestApp();
          server = SupportServer(app);
          server.onRead = (_) => refusal;
          final tickets = app.container.listen(guestTicketListProvider, (_, _) {});
          guest(time);
          final saved = app.secureStore.values;
          saved['guest.tickets'] = '[{"token":"$token","label":"T-1042","savedAt":"${at(0)}"}]';
          open(time);
          expect(stateOf(_link), isA<ConversationEnded>());
          expect(saved['guest.tickets'], '[]');
          expect(tickets.read().requireValue, isEmpty);
          expect(server.streams.where((stream) => stream.hasListener), isEmpty);
        });
      }
    });

    test('whose link has ended says so even when the device cannot forget the token', () {
      fakeAsync((time) {
        app = TestApp(overrides: [unwritableGuestTickets]);
        server = SupportServer(app);
        server.onRead = (_) => problemReply(404, 'NOT_FOUND');
        guest(time);
        open(time);
        expect(stateOf(_link), isA<ConversationEnded>());
      });
    });

    test('closes when somebody signs in, and asks nothing more', () {
      fakeAsync((time) {
        openLive(time);
        signIn(time, AccountFamily.store);
        expect(stateOf(_link), isA<ConversationClosed>());
        final reads = server.reads;
        time.elapse(const Duration(minutes: 2));
        controllerOf().refresh().ignore();
        settle(time);
        expect(server.reads, reads);
        expect(server.streams.single.hasListener, isFalse);
      });
    });

    test('of a customer closes on sign-out, and a read that was on its way is not heard', () {
      fakeAsync((time) {
        signIn(time, AccountFamily.store);
        final late = Completer<FakeReply>();
        server.onRead = (_) => late.future;
        open(time);
        signOut(time, AccountFamily.store);
        late.complete(FakeReply(200, ticketJson()));
        settle(time);
        expect(stateOf(_link), isA<ConversationClosed>());
      });
    });
  });

  group('a portal ticket', () {
    test('listens to the account stream and takes only its own events', () {
      fakeAsync((time) {
        signIn(time, AccountFamily.client);
        server.ticket = ticketJson(orderId: 12);
        open(time, _portal);
        final chat = chatOf(_portal);
        expect(chat.order, (reference: '#12', page: const AppDestination.order('12')));
        expect(chat.newTicket, const AppDestination.newTicket(order: 12));
        expect(app.api.sent('GET', '/client/stream'), hasLength(1));
        expect(app.api.sent('GET', '/store/v1/tickets/{token}/stream'), isEmpty);
        sendOnStream(time, ready);
        time.elapse(const Duration(seconds: 1));
        expect(chatOf(_portal).link, LinkStatus.live);

        sendOnStream(time, messageFrame(messageJson(3), ticketId: 8, number: 'T-2000'));
        sendOnStream(time, messageFrame(messageJson(4), ticketId: 7));
        expect(messagesOf(_portal), [1, 2, 4]);
      });
    });

    test('is read again for an event that came before its first answer', () {
      fakeAsync((time) {
        signIn(time, AccountFamily.client);
        app.watch(unreadTicketsProvider);
        app.api.on('GET', '/client/tickets', (_) => FakeReply(200, <Object>[], const {'x-total-count': '0'}));
        settle(time);
        sendOnStream(time, ready);

        final first = Completer<FakeReply>();
        server.onRead = (_) => first.future;
        open(time, _portal);
        sendOnStream(time, messageFrame(messageJson(3), ticketId: 7));
        server.onRead = null;
        server.ticket = ticketJson(messages: [messageJson(1), messageJson(3)]);
        first.complete(FakeReply(200, {...ticketJson(), 'id': 7, 'seenBySupportAt': null}));
        time.elapse(const Duration(seconds: 1));
        expect(server.reads, 2);
        expect(messagesOf(_portal), [1, 2, 3]);
      });
    });

    test('opened while signed out asks for a sign-in and is read once the merchant signs in', () {
      fakeAsync((time) {
        guest(time);
        open(time, _portal);
        expectSignInAsked(_portal);
        controllerOf(_portal).refresh().ignore();
        settle(time);
        expect(server.reads, 0);

        signIn(time, AccountFamily.client);
        expect(messagesOf(_portal), [1, 2]);
      });
    });

    test('is not asked for while a customer is signed in, and is read once a merchant is', () {
      fakeAsync((time) {
        signIn(time, AccountFamily.store);
        open(time, _portal);
        final failure = (stateOf(_portal) as ConversationFailed).failure as ApiFailure;
        expect((failure.status, failure.code), (403, ApiCodes.rankNotAllowed));
        controllerOf(_portal).refresh().ignore();
        time.elapse(const Duration(minutes: 2));
        expect(server.reads, 0);

        signOut(time, AccountFamily.store);
        signIn(time, AccountFamily.client);
        expect(messagesOf(_portal), [1, 2]);
      });
    });

    test('keeps nothing after a sign-out, and asks nothing more', () {
      fakeAsync((time) {
        signIn(time, AccountFamily.client);
        open(time, _portal);
        signOut(time, AccountFamily.client);
        expectSignInAsked(_portal);
        final reads = server.reads;
        time.elapse(const Duration(minutes: 2));
        controllerOf(_portal).refresh().ignore();
        settle(time);
        expect(server.reads, reads);
      });
    });

    test('is read again when the merchant signs in after the session expired', () {
      fakeAsync((time) {
        signIn(time, AccountFamily.client);
        server.ticket = ticketJson(orderId: 12);
        open(time, _portal);
        server.onRead = (_) => problemReply(401, 'UNAUTHORIZED');
        controllerOf(_portal).refresh().ignore();
        settle(time);
        expectSignInAsked(_portal);

        server.onRead = null;
        signIn(time, AccountFamily.client);
        expect(messagesOf(_portal), [1, 2]);
        expect(chatOf(_portal).newTicket, const AppDestination.newTicket(order: 12));
        sendOnStream(time, ready);
        time.elapse(const Duration(seconds: 1));
        expect(chatOf(_portal).link, LinkStatus.live);
      });
    });

    test('shows another merchant only what the API answers to them', () {
      fakeAsync((time) {
        signIn(time, AccountFamily.client);
        open(time, _portal);
        signOut(time, AccountFamily.client);
        server.onRead = (_) => problemReply(404, 'NOT_FOUND');
        final seen = <ConversationState>[];
        app.container.listen(conversationProvider(_portal), (_, next) => seen.add(next));
        signIn(time, AccountFamily.client, account: {'id': 99});
        expect(seen.whereType<ConversationReady>(), isEmpty);
        expect(stateOf(_portal), isA<ConversationEnded>());
      });
    });
  });

  group('an answer that arrives in the very turn in which the session ends', () {
    const over = ApiFailure(status: 401, code: ApiCodes.unauthorized);
    late HeldAnswers held;
    late Ticket ticket;

    setUp(() {
      held = HeldAnswers();
      app = TestApp(overrides: [supportRepositoryProvider.overrideWithValue(held)]);
      server = SupportServer(app);
      ticket = TicketDto.fromJson(ticketJson()).toDomain();
    });

    /// Signs in and opens the conversation; its first read waits for [held].
    Future<ProviderSubscription<ConversationState>> openAs(AccountFamily family, TicketAccess access) async {
      await app.signIn(family);
      final screen = app.container.listen(conversationProvider(access), (_, _) {});
      await pumpEventQueue();
      return screen;
    }

    /// Ends the session before anything has run since the answer was given.
    void end() => app.container.read(sessionSignalsProvider).end(over);

    for (final (name, access, family, after) in [
      ('a portal ticket', _portal, AccountFamily.client, isA<ConversationFailed>()),
      ('a link ticket', _link, AccountFamily.store, isA<ConversationClosed>()),
    ]) {
      test('shows nothing of $name that was read', () async {
        await openAs(family, access);
        held.reading.complete(ticket);
        end();
        await pumpEventQueue();
        expect(stateOf(access), after);
      });

      test('keeps $name as the sign-out left it when its read is refused', () async {
        await openAs(family, access);
        held.reading.completeError(over);
        end();
        await pumpEventQueue();
        expect(stateOf(access), after);
      });
    }

    test('does not call a link ended for a message that was refused', () async {
      final screen = await openAs(AccountFamily.store, _link);
      held.reading.complete(ticket);
      await pumpEventQueue();
      final seen = <ConversationState>[];
      app.container.listen(conversationProvider(_link), (_, next) => seen.add(next));
      controllerOf().write('Hi');
      final sent = controllerOf().send();
      held.sending.completeError(const ApiFailure(status: 404, code: ApiCodes.notFound));
      end();
      expect(await sent, isFalse);
      await pumpEventQueue();
      expect(seen.whereType<ConversationEnded>(), isEmpty);
      expect(screen.read(), isA<ConversationClosed>());
    });
  });

  group('a screen that is left while the ticket is being read', () {
    test('hears nothing of the answer', () async {
      final held = HeldAnswers();
      app = TestApp(overrides: [supportRepositoryProvider.overrideWithValue(held)]);
      server = SupportServer(app);
      final screen = app.container.listen(conversationProvider(_link), (_, _) {});
      await pumpEventQueue();
      screen.close();
      await pumpEventQueue();
      held.reading.complete(TicketDto.fromJson(ticketJson()).toDomain());
      // A state that is read after the provider is gone would throw here.
      await pumpEventQueue();
    });
  });

  group('sending', () {
    /// Answers the message route; the message of the answer has [id].
    void accept([int id = 3]) =>
        app.api.on('POST', '/store/v1/tickets/{token}/messages', (_) => FakeReply(201, messageJson(id, from: 'you')));

    Completer<FakeReply> hold() {
      final answer = Completer<FakeReply>();
      app.api.on('POST', '/store/v1/tickets/{token}/messages', (_) => answer.future);
      return answer;
    }

    List<Object?> bodies() => [
      for (final request in app.api.sent('POST', '/store/v1/tickets/{token}/messages')) request.body,
    ];

    /// Writes [text] and sends it; the result is filled in once the answer is there.
    List<bool> send(FakeAsync time, String text, [TicketAccess access = _link]) {
      final result = <bool>[];
      controllerOf(access).write(text);
      controllerOf(access).send().then(result.add).ignore();
      settle(time);
      return result;
    }

    test('adds the answer, moves a pending ticket to open and empties the box', () {
      fakeAsync((time) {
        server.ticket = ticketJson(status: 'pending');
        openLive(time);
        accept();
        expect(send(time, '  Thank you  '), [true]);
        expect(bodies(), [
          {'body': 'Thank you'},
        ]);
        final chat = chatOf();
        expect(messagesOf(), [1, 2, 3]);
        expect(chat.conversation.status, TicketStatus.open);
        expect((chat.reply.draft, chat.sending, chat.sendFailure), ('', false, null));
        expect(chat.conversation.receipt, (messageId: 3, seen: false));
      });
    });

    test('gives one message when the stream brings it first', () {
      fakeAsync((time) {
        openLive(time);
        final answer = hold();
        send(time, 'Hi');
        sendOnStream(time, messageFrame(messageJson(3, from: 'you')));
        answer.complete(FakeReply(201, messageJson(3, from: 'you')));
        settle(time);
        expect(messagesOf(), [1, 2, 3]);
      });
    });

    test('gives one message when the stream brings it after the answer', () {
      fakeAsync((time) {
        openLive(time);
        accept();
        send(time, 'Hi');
        sendOnStream(time, messageFrame(messageJson(3, from: 'you')));
        expect(messagesOf(), [1, 2, 3]);
      });
    });

    test('happens once for two taps', () {
      fakeAsync((time) {
        openLive(time);
        final answer = hold();
        send(time, 'Hi');
        controllerOf().send().ignore();
        settle(time);
        expect(chatOf().sending, isTrue);
        answer.complete(FakeReply(201, messageJson(3, from: 'you')));
        settle(time);
        expect(bodies(), hasLength(1));
      });
    });

    for (final (written, kept) in [
      ('First, and more', ', and more'),
      ('First\n\nSecond', 'Second'),
      ('Other', 'Other'),
    ]) {
      test('keeps only what was written while the answer was on its way: "$written"', () {
        fakeAsync((time) {
          openLive(time);
          final answer = hold();
          send(time, 'First');
          controllerOf().write(written);
          answer.complete(FakeReply(201, messageJson(3, from: 'you', body: 'First')));
          settle(time);
          expect(chatOf().reply.draft, kept);
        });
      });
    }

    test('asks for a text or a file, and takes at most 4000 characters', () {
      fakeAsync((time) {
        openLive(time);
        for (final (text, field, code) in [('   ', 'body', 'required'), ('a' * 4001, 'body', 'too_long')]) {
          expect(send(time, text), [false]);
          final failure = chatOf().sendFailure! as ValidationFailure;
          expect((failure.fields.single.field, failure.fields.single.code), (field, code));
        }
        expect(bodies(), isEmpty);
      });
    });

    /// From now on the ticket has "Hi".
    void arrive() => server.ticket = ticketJson(
      messages: [messageJson(3, from: 'you', body: 'Hi')],
    );

    /// The next message gets no answer.
    void lose([FakeReply? answer]) =>
        app.api.on('POST', '/store/v1/tickets/{token}/messages', (_) => answer ?? FakeReply.unreachable());

    for (final (lost, answer) in [('connection', FakeReply.unreachable()), ('answer', problemReply(502, 'HTTP_502'))]) {
      test('has arrived when the ticket shows it after a lost $lost', () {
        fakeAsync((time) {
          openLive(time);
          lose(answer);
          arrive();
          final reads = server.reads;
          expect(send(time, ' Hi '), [true]);
          expect(server.reads, reads + 1);
          expect(messagesOf(), [1, 2, 3]);
          expect((chatOf().reply.draft, chatOf().sending, chatOf().sendFailure), ('', false, null));
          time.elapse(const Duration(minutes: 1));
          expect(bodies(), hasLength(1));
        });
      });

      test('keeps its text after a lost $lost, and is not repeated by itself', () {
        fakeAsync((time) {
          openLive(time);
          lose(answer);
          expect(send(time, 'Hi'), [false]);
          expect(chatOf().sendFailure?.isOutcomeUnknown, isTrue);
          expect((chatOf().reply.draft, chatOf().sending), ('Hi', false));
          time.elapse(const Duration(minutes: 1));
          expect(bodies(), hasLength(1));
        });
      });
    }

    test('looks into the ticket before a lost message is sent again', () {
      fakeAsync((time) {
        openLive(time);
        lose();
        send(time, 'Hi');
        arrive();
        expect(send(time, 'Hi'), [true]);
        expect((messagesOf().last, chatOf().reply.draft, chatOf().sending), (3, '', false));
        expect(bodies(), hasLength(1));
      });
    });

    test('goes out again when the ticket does not have it', () {
      fakeAsync((time) {
        openLive(time);
        lose();
        send(time, 'Hi');
        accept();
        expect(send(time, 'Hi'), [true]);
        expect(bodies(), hasLength(2));
        expect(chatOf().reply.draft, '');
      });
    });

    test('does not go out again while nobody can say whether it arrived', () {
      fakeAsync((time) {
        openLive(time);
        lose();
        send(time, 'Hi');
        server.onRead = (_) => FakeReply.unreachable();
        expect(send(time, 'Hi'), [false]);
        expect(chatOf().sendFailure, isA<NetworkFailure>());
        expect((chatOf().reply.draft, chatOf().sending), ('Hi', false));
        expect(bodies(), hasLength(1));
      });
    });

    test('leaves the box by itself when the stream brings a lost message', () {
      fakeAsync((time) {
        openLive(time);
        lose();
        send(time, 'Hi');
        sendOnStream(time, messageFrame(messageJson(3, from: 'you', body: 'Hi')));
        expect((chatOf().reply.draft, chatOf().sendFailure), ('', null));
      });
    });

    test('keeps what was added to a lost message, which is sent with the next tap', () {
      fakeAsync((time) {
        openLive(time);
        lose();
        send(time, 'Hi');
        arrive();
        expect(send(time, 'Hi, is anybody there?'), [true]);
        expect(chatOf().reply.draft, ', is anybody there?');
        expect(bodies(), hasLength(1));
        accept(4);
        expect(send(time, 'Is anybody there?'), [true]);
        expect(bodies().last, {'body': 'Is anybody there?'});
      });
    });

    test('sends the same words twice when they are written twice', () {
      fakeAsync((time) {
        openLive(time);
        app.api
          ..on(
            'POST',
            '/store/v1/tickets/{token}/messages',
            (_) => FakeReply(201, messageJson(3, from: 'you', body: 'Hi')),
          )
          ..on(
            'POST',
            '/store/v1/tickets/{token}/messages',
            (_) => FakeReply(201, messageJson(4, from: 'you', body: 'Hi')),
          );
        send(time, 'Hi');
        expect(send(time, 'Hi'), [true]);
        expect(messagesOf(), [1, 2, 3, 4]);
        expect(bodies(), hasLength(2));
      });
    });

    test('refused as closed keeps the text in the notice, reads the ticket and gives the text back on reopening', () {
      fakeAsync((time) {
        openLive(time);
        app.api.problem('POST', '/store/v1/tickets/{token}/messages', 409, 'TICKET_RESOLVED');
        server.ticket = ticketJson(status: 'resolved', updated: 5);
        final reads = server.reads;
        expect(send(time, 'One more thing'), [false]);
        time.elapse(const Duration(seconds: 3));
        final reply = chatOf().reply;
        expect((reply.closed, reply.discarded, reply.unsentText), (true, false, 'One more thing'));
        expect((chatOf().sending, chatOf().sendFailure), (false, null));
        expect(server.reads, reads + 1);

        sendOnStream(time, updatedFrame('open', 9));
        expect(chatOf().reply.closed, isFalse);
        expect(chatOf().reply.draft, 'One more thing');
      });
    });

    test('that fails for another reason says why and keeps the text', () {
      fakeAsync((time) {
        openLive(time);
        app.api.problem('POST', '/store/v1/tickets/{token}/messages', 429, 'RATE_LIMITED');
        send(time, 'Hi');
        expect((chatOf().sendFailure! as ApiFailure).isRateLimited, isTrue);
        expect((chatOf().reply.draft, chatOf().sending), ('Hi', false));
      });
    });

    test('to a link that has ended ends the conversation', () {
      fakeAsync((time) {
        openLive(time);
        app.api.problem('POST', '/store/v1/tickets/{token}/messages', 404, 'NOT_FOUND');
        send(time, 'Hi');
        expect(stateOf(_link), isA<ConversationEnded>());
      });
    });

    test('that is answered after a sign-out shows nothing', () {
      fakeAsync((time) {
        signIn(time, AccountFamily.client);
        open(time, _portal);
        final answer = Completer<FakeReply>();
        app.api.on('POST', '/client/tickets/{id}/messages', (_) => answer.future);
        send(time, 'Hi', _portal);
        signOut(time, AccountFamily.client);
        answer.complete(FakeReply(201, messageJson(3, from: 'you')));
        settle(time);
        expectSignInAsked(_portal);
      });
    });
  });

  group('a ticket that is closed while the person writes', () {
    test('throws the draft away, and opens again empty', () {
      fakeAsync((time) {
        openLive(time);
        controllerOf().write('half a sentence');
        sendOnStream(time, updatedFrame('resolved', 5));
        final reply = chatOf().reply;
        expect((reply.closed, reply.discarded, reply.draft), (true, true, ''));
        controllerOf()
          ..write('ignored')
          ..pick([pdf()]);
        controllerOf().send().ignore();
        settle(time);
        expect(chatOf().reply.draft, '');
        expect(chatOf().attachments.chips, isEmpty);
        expect(app.api.requests.where((request) => request.method == 'POST'), isEmpty);

        sendOnStream(time, updatedFrame('open', 9));
        expect((chatOf().reply.closed, chatOf().reply.draft), (false, ''));
      });
    });
  });

  group('the read mark', () {
    List<Object?> marks() => [
      for (final request in app.api.sent('POST', '/store/v1/tickets/{token}/read')) request.body,
    ];

    void accept() => app.api.on('POST', '/store/v1/tickets/{token}/read', (_) => FakeReply(204, null));

    test('is sent once the end is on screen, and once for each newer message of support', () {
      fakeAsync((time) {
        accept();
        openLive(time);
        expect(marks(), isEmpty);
        seeEnd(time);
        seeEnd(time);
        expect(marks(), [
          {'upToMessageId': 2},
        ]);
        expect(chatOf().conversation.seenByYou, 2);

        sendOnStream(time, messageFrame(messageJson(3, from: 'you')));
        seeEnd(time);
        expect(marks(), hasLength(1));
        sendOnStream(time, messageFrame(messageJson(4)));
        seeEnd(time);
        expect(marks().last, {'upToMessageId': 4});
      });
    });

    test('of a merchant goes to the ticket of the account', () {
      fakeAsync((time) {
        app.api.on('POST', '/client/tickets/{id}/read', (_) => FakeReply(204, null));
        signIn(time, AccountFamily.client);
        open(time, _portal);
        seeEnd(time, access: _portal);
        final sent = app.api.sent('POST', '/client/tickets/{id}/read').single;
        expect(sent.path, '/client/tickets/7/read');
        expect(sent.body, {'upToMessageId': 2});
      });
    });

    test('waits until the screen has drawn a new message and says that its end is still on screen', () {
      fakeAsync((time) {
        accept();
        openLive(time);
        seeEnd(time);
        sendOnStream(time, messageFrame(messageJson(3)));
        expect(marks(), hasLength(1));
        // A report about the page before the message says nothing about the message.
        controllerOf().seeEnd(onScreen: true, lastMessageId: 2);
        app.container.read(appActiveProvider.notifier).report(active: false);
        app.container.read(appActiveProvider.notifier).report(active: true);
        settle(time);
        expect(marks(), hasLength(1));
        seeEnd(time, onScreen: false);
        expect(marks(), hasLength(1));
        seeEnd(time);
        expect(marks().last, {'upToMessageId': 3});
      });
    });

    test('waits for the app to be active', () {
      fakeAsync((time) {
        accept();
        openLive(time);
        app.container.read(appActiveProvider.notifier).report(active: false);
        seeEnd(time);
        expect(marks(), isEmpty);
        app.container.read(appActiveProvider.notifier).report(active: true);
        settle(time);
        expect(marks(), hasLength(1));
      });
    });

    test('that failed is forgotten, so the next change tries again', () {
      fakeAsync((time) {
        app.api.problem('POST', '/store/v1/tickets/{token}/read', 500, 'INTERNAL_ERROR');
        accept();
        openLive(time);
        seeEnd(time);
        expect(marks(), hasLength(1));
        expect(chatOf().conversation.seenByYou, 0);
        sendOnStream(time, readFrame('support', 1));
        expect(marks(), hasLength(2));
        expect(chatOf().conversation.seenByYou, 2);
      });
    });

    test('is not sent for what the server has as seen', () {
      fakeAsync((time) {
        server.ticket = ticketJson(seenByYou: 2);
        openLive(time);
        seeEnd(time);
        expect(marks(), isEmpty);
      });
    });
  });
}
