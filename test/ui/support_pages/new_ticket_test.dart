import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/security_check.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/field.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/core/antibot/turnstile_check.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/support/domain/ticket.dart';
import 'package:imei_hub/features/support/presentation/guest_ticket_form_page.dart';
import 'package:imei_hub/features/support/presentation/new_ticket_page.dart';

import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';
import '../support/spoken.dart';
import 'support_answers.dart';

const _orderToken = 'Tq8Zr3LmV1xN7cHk2YwB5dFa9PsJ4uE6';

final Finder _subject = find.widgetWithText(AppField, 'Subject');
final Finder _message = find.widgetWithText(AppField, 'How can we help?');
final Finder _email = find.widgetWithText(AppField, 'Email');
final Finder _open = find.widgetWithText(AppButton, 'Open ticket');
final Finder _send = find.widgetWithText(AppButton, 'Send ticket');

Finder _in(Finder field) => find.descendant(of: field, matching: find.byType(EditableText));

void main() {
  setUpAll(loadAppFont);

  Future<void> account(LiveScreen screen, {AccountFamily family = AccountFamily.client}) async {
    screen
      ..answerShop()
      ..answerOrders()
      ..answerTickets([], family: family);
    await screen.signIn(family);
  }

  Future<void> write(LiveScreen screen) async {
    await screen.type(_in(_subject), 'Invoice question');
    await screen.type(_in(_message), 'Can you re-issue the October invoice in USD?');
  }

  Map<String, Object?> guestTicket({bool withPage = true}) =>
      exampleOf('POST', '/store/v1/tickets')..removeWhere((key, _) => key == 'token' && !withPage);

  bool hasFocus(LiveScreen screen, Finder field) =>
      screen.tester.widget<EditableText>(_in(field)).focusNode.hasPrimaryFocus;

  group('pictures of the form', () {
    screenPictures(
      'support_new_ticket',
      prepare: account,
      page: () => const NewTicketPage(topic: TicketCategory.billing, order: 48101),
      after: (screen) async {
        var uploads = 0;
        screen.api
          ..on('POST', '/client/files', (_) => ++uploads == 1 ? _stored() : Completer<FakeReply>().future)
          ..on('POST', '/client/files', (_) => Completer<FakeReply>().future);
        await write(screen);
        screen.files.files = [picture('payment.png'), picture('wallet.png'), picture('all.png', size: 6 << 20)];
        await _attach(screen);
      },
      height: 1130,
    );

    screenPictures(
      'support_new_ticket_refused',
      prepare: account,
      page: () => const NewTicketPage(),
      after: (screen) => screen.tap(_open),
    );

    screenPictures(
      'support_guest_form',
      prepare: (screen) => screen.visit(orders: {_orderToken: 'Vodafone UK iPhone Unlock'}),
      page: () => const GuestTicketFormPage(order: _orderToken, topic: TicketCategory.delay),
      height: 1100,
    );

    screenPictures(
      'support_guest_sent',
      prepare: (screen) async {
        await screen.visit();
        screen.api.reply('POST', '/store/v1/tickets', guestTicket(withPage: false));
      },
      page: () => const GuestTicketFormPage(),
      after: (screen) async {
        await screen.type(_in(_email), 'lina@example.com');
        await write(screen);
        await screen.tap(_send);
      },
    );
  });

  group('a merchant', () {
    testScreen('opens a ticket about an order, with its files', (screen) async {
      await account(screen);
      screen.api
        ..on('POST', '/client/files', (_) => _stored())
        ..example('POST', '/client/tickets');
      await screen.show(const NewTicketPage(order: 48101, topic: TicketCategory.failedUnlock));
      expect(find.textContaining('#48101 · AT&T USA Premier Unlock'), findsOneWidget);
      await write(screen);
      screen.files.files = [picture('payment.png')];
      await _attach(screen);
      await screen.tap(_open);
      expect(screen.api.sent('POST', '/client/tickets').single.body, {
        'subject': 'Invoice question',
        'message': 'Can you re-issue the October invoice in USD?',
        'category': 'failed_unlock',
        'orderId': 48101,
        'fileIds': [9001],
      });
      expect(screen.routes.replaced, [const AppDestination.ticket(1043)]);
    });

    testScreen('can write about an order that is not among the newest, or about none', (screen) async {
      await account(screen);
      screen.api.example('POST', '/client/tickets');
      await screen.show(const NewTicketPage(order: 12));
      expect(find.text('#12'), findsOneWidget);
      await _choose(screen, open: find.text('#12'), choice: find.text('No related order'));
      expect(find.text('#12'), findsNothing);
      await write(screen);
      await screen.tap(_open);
      expect(screen.api.sent('POST', '/client/tickets').single.body, isNot(contains('orderId')));
    });

    testScreen('sees what is missing, box by box, and nothing is sent', (screen) async {
      await account(screen);
      await screen.show(const NewTicketPage());
      await screen.tap(_open);
      await screen.pass();
      expect(screen.api.sent('POST', '/client/tickets'), isEmpty);
      expect(screen.tester.widget<AppField>(_subject).error, isNotNull);
      expect(screen.tester.widget<AppField>(_message).error, isNotNull);
      expect(hasFocus(screen, _subject), isTrue);
      await screen.type(_in(_subject), 'I');
      expect(screen.tester.widget<AppField>(_subject).error, isNull);
      expect(screen.tester.widget<AppField>(_message).error, isNotNull);
    });

    testScreen('is told how long a message can be, and keeps all of it', (screen) async {
      await account(screen);
      await screen.show(const NewTicketPage());
      await write(screen);
      final pasted = 'a' * 4001;
      await screen.type(_in(_message), pasted);
      await screen.tap(_open);
      expect(screen.api.sent('POST', '/client/tickets'), isEmpty);
      final box = screen.tester.widget<AppField>(_message);
      expect(box.error, 'A message can have up to 4,000 characters.');
      expect(box.controller.text, pasted);
    });

    testScreen('sends once, however often the button is tapped', (screen) async {
      await account(screen);
      final answer = Completer<FakeReply>();
      screen.api.on('POST', '/client/tickets', (_) => answer.future);
      await screen.show(const NewTicketPage());
      await write(screen);
      await screen.tap(_open);
      expect(screen.tester.widget<AppButton>(find.byType(AppButton).last).busy, isTrue);
      await screen.tester.tap(find.byType(AppButton).last, warnIfMissed: false);
      await screen.pass();
      expect(screen.api.sent('POST', '/client/tickets'), hasLength(1));
      answer.complete(FakeReply(201, exampleOf('POST', '/client/tickets')));
      await screen.pass();
      expect(screen.routes.replaced, [const AppDestination.ticket(1043)]);
    });

    testScreen('goes to the ticket once the form is seen again, not from under another page', (screen) async {
      await account(screen);
      final answer = Completer<FakeReply>();
      screen.api.on('POST', '/client/tickets', (_) => answer.future);
      await screen.show(const NewTicketPage());
      await write(screen);
      await screen.tap(_open);
      await screen.cover();
      answer.complete(FakeReply(201, exampleOf('POST', '/client/tickets')));
      await screen.settle();
      expect(screen.coveringPage, findsOneWidget);
      expect(screen.routes.visited, isEmpty);

      await screen.back();
      expect(screen.routes.replaced, [const AppDestination.ticket(1043)]);
    });

    testScreen('keeps the words when the shop refuses, and can send again', (screen) async {
      await account(screen);
      screen.api
        ..problem('POST', '/client/tickets', 429, 'RATE_LIMITED')
        ..example('POST', '/client/tickets');
      await screen.show(const NewTicketPage());
      await write(screen);
      await screen.tap(_open);
      expect(find.textContaining('several tickets'), findsOneWidget);
      expect(find.text('Invoice question'), findsOneWidget);
      await screen.tap(_open);
      expect(find.textContaining('several tickets'), findsNothing);
      expect(screen.routes.replaced, [const AppDestination.ticket(1043)]);
    });

    testScreen('waits for the files, and can take one away', (screen) async {
      await account(screen);
      screen.api
        ..on('POST', '/client/files', (_) => Completer<FakeReply>().future)
        ..example('POST', '/client/tickets');
      await screen.show(const NewTicketPage());
      await write(screen);
      screen.files.files = [picture('payment.png')];
      await _attach(screen);
      expect(find.textContaining('Uploading…'), findsOneWidget);
      await screen.tap(_open);
      expect(screen.api.sent('POST', '/client/tickets'), isEmpty);
      expect(find.text('Wait for the files to finish uploading.'), findsOneWidget);
      await screen.tap(find.bySemanticsLabel('Remove payment.png'));
      expect(find.text('payment.png'), findsNothing);
      expect(find.text('Wait for the files to finish uploading.'), findsNothing);
      await screen.tap(_open);
      expect(screen.api.sent('POST', '/client/tickets').single.body, isNot(contains('fileIds')));
    });

    testScreen('hears the name of a file together with how it stands', (screen) async {
      await account(screen);
      screen.api.on('POST', '/client/files', (_) => _stored());
      await screen.show(const NewTicketPage());
      screen.files.files = [picture('payment.png'), picture('all.png', size: 6 << 20)];
      await _attach(screen);
      expect(
        readInOrder(screen.tester),
        containsAllInOrder(['payment.png\n48 KB', 'Remove payment.png', startsWith('all.png\n'), 'Remove all.png']),
      );
      expect(spoken('all.png'), findsOne);
    });

    testScreen('is not told to wait any longer once the files are there', (screen) async {
      await account(screen);
      final upload = Completer<FakeReply>();
      screen.api
        ..on('POST', '/client/files', (_) => upload.future)
        ..example('POST', '/client/tickets');
      await screen.show(const NewTicketPage());
      await screen.type(_in(_subject), 'Invoice question');
      screen.files.files = [picture('payment.png')];
      await _attach(screen);
      await screen.tap(_open);
      expect(find.text('Wait for the files to finish uploading.'), findsOneWidget);
      upload.complete(_stored());
      await screen.pass();
      expect(find.text('Wait for the files to finish uploading.'), findsNothing);
      await screen.tap(_open);
      expect(screen.api.sent('POST', '/client/tickets').single.body, containsPair('fileIds', [9001]));
    });

    testScreen('takes five files and no more', (screen) async {
      await account(screen);
      screen.api.on('POST', '/client/files', (_) => _stored());
      await screen.show(const NewTicketPage());
      screen.files.files = [for (var i = 1; i <= 6; i++) picture('$i.png')];
      await _attach(screen);
      expect(find.text('5.png'), findsOneWidget);
      expect(find.text('6.png'), findsNothing);
      final add = find.widgetWithText(AppButton, 'Add another file');
      expect(screen.tester.widget<AppButton>(add).onTap, isNull);
    });

    testScreen('can write when the orders do not load', (screen) async {
      screen
        ..answerShop()
        ..answerTickets([])
        ..api.on('GET', '/client/orders', (_) => FakeReply.unreachable())
        ..api.example('POST', '/client/tickets');
      await screen.signIn(AccountFamily.client);
      await screen.show(const NewTicketPage());
      expect(find.text('We could not load your orders.'), findsOneWidget);
      expect(find.textContaining('connection'), findsNothing);
      await screen.tap(find.text('Load your orders again'));
      expect(find.textContaining('connection'), findsOneWidget);
      screen.answerOrders();
      await screen.tap(find.text('Load your orders again'));
      expect(find.text('We could not load your orders.'), findsNothing);
      expect(find.text('No related order'), findsOneWidget);
    });

    testScreen('can write about the order of the page when the others do not load', (screen) async {
      screen
        ..answerShop()
        ..answerTickets([])
        ..api.on('GET', '/client/orders', (_) => FakeReply.unreachable())
        ..api.example('POST', '/client/tickets');
      await screen.signIn(AccountFamily.client);
      await screen.show(const NewTicketPage(orderLink: '12'));
      expect(find.text('#12'), findsOneWidget);
      expect(find.text('We could not load your orders.'), findsOneWidget);
      await write(screen);
      await screen.tap(_open);
      expect(screen.api.sent('POST', '/client/tickets').single.body, containsPair('orderId', 12));
    });
  });

  testScreen("a customer's ticket opens by its token, which is not shown", (screen) async {
    await account(screen, family: AccountFamily.store);
    screen.api.example('POST', '/store/v1/me/tickets');
    await screen.show(const NewTicketPage(orderLink: 'https://shop.example/en/track/$_orderToken'));
    await write(screen);
    await screen.tap(_open);
    expect(screen.api.sent('POST', '/store/v1/me/tickets').single.body, containsPair('orderId', 4021));
    expect(screen.routes.replaced, [const AppDestination.guestTicket(secretToken)]);
    expect(find.textContaining(_orderToken), findsNothing);
    expect(find.textContaining(secretToken), findsNothing);
  });

  group("the order a customer's ticket is opened for", () {
    const orders = '/store/v1/me/orders';

    /// An account with 60 orders. The oldest is the one of the page.
    void serveOrders(LiveScreen screen) => screen.api.on('GET', orders, (request) {
      final start = int.parse(request.query['_start']!.single);
      final end = int.parse(request.query['_end']!.single);
      return FakeReply(
        200,
        [
          for (var id = 60 - start; id > 60 - end && id > 0; id--)
            {
              ...exampleOf('GET', orders),
              'id': id,
              'service': {'id': id, 'name': 'Service $id'},
              'trackingToken': id == 1 ? _orderToken : 'token-of-order-$id',
            },
        ],
        const {'x-total-count': '60'},
      );
    });

    Future<void> open(LiveScreen screen, {String order = _orderToken}) async {
      screen
        ..answerShop()
        ..answerTickets([], family: AccountFamily.store)
        ..api.example('POST', '/store/v1/me/tickets');
      await screen.signIn(AccountFamily.store);
      await screen.show(NewTicketPage(orderLink: order));
      await screen.pass();
    }

    Object? sent(LiveScreen screen) => screen.api.sent('POST', '/store/v1/me/tickets').singleOrNull?.body;

    testScreen('is found when it is older than the newest ones', (screen) async {
      serveOrders(screen);
      await open(screen);
      expect(find.textContaining('SF-1 · Service 1 · '), findsOneWidget);
      await write(screen);
      await screen.tap(_open);
      expect(sent(screen), containsPair('orderId', 1));
    });

    testScreen('goes with the ticket also when the orders are not there yet', (screen) async {
      final late = Completer<FakeReply>();
      screen.api.on('GET', orders, (_) => late.future);
      serveOrders(screen);
      await open(screen);
      expect(find.text('Loading your orders'), findsOneWidget);
      await write(screen);
      await screen.tap(_open);
      expect(sent(screen), containsPair('orderId', 1));
    });

    testScreen('is named in the box when it is not among the orders of the account', (screen) async {
      screen.answerOrders();
      await open(screen, order: 'the-token-of-another-account');
      const reason = 'The order you came from is not among your orders.';
      expect(find.text('No related order'), findsOneWidget);
      expect(find.text(reason), findsOneWidget);
      await _choose(screen, open: find.text('No related order'), choice: find.textContaining('SF-').last);
      expect(find.text(reason), findsNothing);
      await write(screen);
      await screen.tap(_open);
      expect(sent(screen), contains('orderId'));
    });
  });

  group('a visitor', () {
    testScreen('sends the order without seeing its token, and the ticket opens', (screen) async {
      await screen.visit();
      screen.api.reply('POST', '/store/v1/tickets', guestTicket());
      await screen.show(const GuestTicketFormPage(order: _orderToken, topic: TicketCategory.delay));
      expect(find.text('The order you came from'), findsOneWidget);
      expect(find.text('Email (optional)'), findsOneWidget);
      expect(find.textContaining(_orderToken), findsNothing);
      await write(screen);
      await screen.tap(_send);
      final sent = screen.api.sent('POST', '/store/v1/tickets').single;
      expect(sent.body, {
        'subject': 'Invoice question',
        'message': 'Can you re-issue the October invoice in USD?',
        'category': 'delay',
        'orderToken': _orderToken,
      });
      expect(sent.headers, contains('x-turnstile-token'));
      expect(screen.routes.replaced, [const AppDestination.guestTicket(secretToken)]);
      expect(find.textContaining(secretToken), findsNothing);
    });

    testScreen('picks one of the orders of this phone, or gives the link of another', (screen) async {
      await screen.visit(orders: {_orderToken: 'Vodafone UK iPhone Unlock'});
      await screen.show(const GuestTicketFormPage());
      expect(find.text('Email'), findsOneWidget);
      final order = find.textContaining('Vodafone UK iPhone Unlock');
      await _choose(screen, open: find.text('No related order'), choice: order);
      expect(find.text('Email (optional)'), findsOneWidget);
      await _choose(screen, open: order, choice: find.text('Another order'));
      final link = find.widgetWithText(AppField, 'Order link or tracking code (optional)');
      expect(hasFocus(screen, link), isTrue);
      await screen.type(_in(link), 'too short');
      await write(screen);
      await screen.tap(_send);
      expect(screen.api.sent('POST', '/store/v1/tickets'), isEmpty);
      expect(screen.tester.widget<AppField>(link).error, isNotNull);
    });

    testScreen('is led to the email when it is missing', (screen) async {
      await screen.visit();
      await screen.show(const GuestTicketFormPage());
      await write(screen);
      await screen.tap(_send);
      await screen.pass();
      expect(screen.tester.widget<AppField>(_email).error, isNotNull);
      expect(hasFocus(screen, _email), isTrue);
    });

    testScreen('is told how long a message can be', (screen) async {
      await screen.visit();
      await screen.show(const GuestTicketFormPage());
      await screen.type(_in(_email), 'lina@example.com');
      await write(screen);
      await screen.type(_in(_message), 'a' * 4001);
      await screen.tap(_send);
      expect(screen.api.sent('POST', '/store/v1/tickets'), isEmpty);
      expect(screen.tester.widget<AppField>(_message).error, 'A message can have up to 4,000 characters.');
    });

    testScreen('is told how long a subject can be when its box counted fewer', (screen) async {
      await screen.visit();
      await screen.show(const GuestTicketFormPage());
      await screen.type(_in(_email), 'lina@example.com');
      await write(screen);
      // One in the box, two for the shop.
      await screen.type(_in(_subject), '\u{1F4F1}' * 80);
      await screen.tap(_send);
      expect(screen.api.sent('POST', '/store/v1/tickets'), isEmpty);
      expect(screen.tester.widget<AppField>(_subject).error, 'A subject can have up to 150 characters.');
    });

    testScreen('reads where the link went, opens the mail, and can send another ticket', (screen) async {
      await screen.visit();
      screen.api.reply('POST', '/store/v1/tickets', guestTicket(withPage: false));
      await screen.show(const GuestTicketFormPage());
      await screen.type(_in(_email), 'lina@example.com');
      await write(screen);
      await screen.tap(_send);
      await screen.pass();
      expect(screen.routes.visited, isEmpty);
      expect(find.text('Ticket T-1042 received'), findsOneWidget);
      expect(spoken('Ticket T-1042 received'), findsOne);
      expect(find.textContaining('lina@example.com', findRichText: true), findsOneWidget);
      screen.phone.hasMailApp = false;
      await screen.tap(find.text('Open your mail app'));
      expect(find.text('No mail app was found on this phone.'), findsOneWidget);
      await screen.tap(find.text('Send another ticket'));
      expect(find.text('lina@example.com'), findsOneWidget);
      expect(find.text('Invoice question'), findsNothing);
    });

    testScreen('is led to the check when it waits for a tap, and can tap it', (screen) async {
      await screen.visit();
      final token = Completer<void>();
      screen.app.human.gate = token.future;
      screen.api.reply('POST', '/store/v1/tickets', guestTicket());
      await screen.show(const GuestTicketFormPage());
      await screen.type(_in(_email), 'lina@example.com');
      await write(screen);
      await screen.tap(_send);
      screen.tester.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(0);
      screen.security.state.value = TurnstileState.needsPerson;
      await screen.pass(800);
      final check = screen.tester.getRect(find.byType(SecurityCheckCard));
      expect(check.bottom, lessThan(screen.tester.getTopLeft(find.byType(BottomBar)).dy));
      expect(find.textContaining('Tap the box').hitTestable(), findsOneWidget);
      expect(_subject.hitTestable(), findsNothing);
      token.complete();
      await screen.pass();
      expect(screen.routes.replaced, [const AppDestination.guestTicket(secretToken)]);
    });

    testScreen('is told how to see whether a ticket without an answer arrived', (screen) async {
      const hint = 'If you get our email about this ticket, it arrived: there is no need to send it again.';
      await screen.visit();
      screen.api
        ..on('POST', '/store/v1/tickets', (_) => FakeReply.unreachable())
        ..problem('POST', '/store/v1/tickets', 429, 'RATE_LIMITED');
      await screen.show(const GuestTicketFormPage());
      await screen.type(_in(_email), 'lina@example.com');
      await write(screen);
      await screen.tap(_send);
      expect(find.text(hint), findsOneWidget);
      await screen.tap(_send);
      expect(find.textContaining('several tickets'), findsOneWidget);
      expect(find.text(hint), findsNothing);
    });

    testScreen('can try again when the security check fails', (screen) async {
      await screen.visit();
      screen.app.human.failure = const HumanCheckFailure();
      screen.api.reply('POST', '/store/v1/tickets', guestTicket());
      await screen.show(const GuestTicketFormPage());
      await screen.type(_in(_email), 'lina@example.com');
      await write(screen);
      await screen.tap(_send);
      expect(screen.api.sent('POST', '/store/v1/tickets'), isEmpty);
      expect(find.text('Invoice question'), findsOneWidget);
      screen.app.human.failure = null;
      await screen.tap(_send);
      expect(screen.routes.replaced, [const AppDestination.guestTicket(secretToken)]);
    });
  });
}

FakeReply _stored() => FakeReply(201, exampleOf('POST', '/client/files'));

/// Opens a box, picks a choice and waits until its sheet is gone.
Future<void> _choose(LiveScreen screen, {required Finder open, required Finder choice}) async {
  await screen.tap(open);
  await screen.tap(choice);
  await screen.pass();
}

/// Chooses the files of the phone.
Future<void> _attach(LiveScreen screen) async {
  await screen.tap(find.textContaining(RegExp('^Add (a|another) file')));
  await screen.tap(find.text('Choose a file'));
  await screen.pass();
}
