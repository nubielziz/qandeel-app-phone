import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/links/ticket_links.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/support/presentation/ticket_bar.dart';
import 'package:imei_hub/features/support/presentation/ticket_bubble.dart';
import 'package:imei_hub/features/support/presentation/ticket_page.dart';
import 'package:imei_hub/features/support/presentation/ticket_reply.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_api.dart';
import '../../unit/features/support/support_server.dart';
import '../support/live.dart';
import '../support/pump.dart';
import '../support/spoken.dart';
import 'ticket_server.dart';

void main() {
  setUpAll(loadAppFont);

  group('pictures', () {
    late SupportServer server;

    Future<void> connect(LiveScreen screen) async {
      server.send(ready);
      await screen.pass();
    }

    screenPictures(
      'ticket_open',
      prepare: (screen) async {
        server = serveTicket(screen, ticket(orderId: 2478, seenBySupport: 4));
        await screen.signIn(AccountFamily.client);
      },
      page: () => const TicketPage.account(ticketId),
      after: connect,
    );

    screenPictures(
      'ticket_files',
      prepare: (screen) async {
        server = serveTicket(
          screen,
          ticket(
            status: 'pending',
            orderId: 12,
            messages: [
              message(
                1,
                '16:02',
                'My payment is not in the wallet yet. This is the receipt.',
                mine: true,
                day: 7,
                files: [attachment(5, 'receipt-november-2026.pdf', 'application/pdf', 248000)],
              ),
              message(2, '09:15', 'Thank you. Can you send a photo of the phone too?', day: 8),
              message(3, '09:40', '', mine: true, files: [attachment(6, 'phone.jpg', 'image/jpeg', 67001)]),
              message(4, '10:05', 'The photo arrived. Can you send the IMEI?'),
            ],
          ),
        );
      },
      page: () => const TicketPage.guest(token),
      after: connect,
    );

    screenPictures(
      'ticket_writing',
      prepare: (screen) async {
        server = serveTicket(screen);
        screen.api
          ..reply('POST', '/store/v1/tickets/{token}/files', storedFile(31))
          ..on('POST', '/store/v1/tickets/{token}/messages', (_) => FakeReply.unreachable());
        screen.files.files = [pdf('invoice.pdf', 182000), pdf('scan-of-the-box.pdf', 6 * 1024 * 1024)];
      },
      page: () => const TicketPage.guest(token),
      after: (screen) async {
        await connect(screen);
        await screen.type(
          find.byType(TextField),
          'Here is the invoice.\nThe phone was bought in Amman.\nIs this enough?',
        );
        await screen.tap(find.bySemanticsLabel('Attach a file'));
        await screen.tap(find.text('Choose a file'));
        await screen.settle();
        await screen.tap(find.bySemanticsLabel('Send reply'));
      },
    );

    screenPictures(
      'ticket_closed',
      prepare: (screen) async {
        server = serveTicket(screen);
        screen.api.problem('POST', '/store/v1/tickets/{token}/messages', 409, 'TICKET_RESOLVED');
      },
      page: () => const TicketPage.guest(token),
      after: (screen) async {
        await connect(screen);
        await screen.type(find.byType(TextField), 'One more question about the wallet.');
        server.ticket = ticket(status: 'resolved');
        await screen.tap(find.bySemanticsLabel('Send reply'));
      },
    );

    screenPictures(
      'ticket_not_found',
      prepare: (screen) async => serveTicket(screen).onRead = (_) => problemReply(404, 'TICKET_NOT_FOUND'),
      page: () => const TicketPage.guest(token),
    );

    screenPictures(
      'ticket_news',
      prepare: (screen) async => server = serveTicket(screen, ticket(messages: manyMessages)),
      page: () => const TicketPage.guest(token),
      after: (screen) async {
        await connect(screen);
        await screen.tester.drag(_list, const Offset(0, 900));
        await screen.pass();
        server.send(messageFrame(message(41, '08:41', 'The supplier answered.'), number: 'T-318'));
        await screen.pass();
        await screen.tester.runAsync(server.streams.last.close);
      },
    );

    screenPictures(
      'ticket_info',
      prepare: (screen) async => server = serveTicket(screen, ticket(orderId: 12)),
      page: () => const TicketPage.guest(token),
      after: (screen) async {
        await connect(screen);
        await screen.tap(find.text('Ticket T-318'));
      },
    );
  });

  group('reading', () {
    testScreen('a visitor reads the ticket by its token, and the token is nowhere on screen', (screen) async {
      await openGuest(screen);
      expect(find.text('Ticket T-318'), findsOneWidget);
      expect(find.text('Great, I will wait for your reply.'), findsOneWidget);
      expect(find.textContaining(token, findRichText: true), findsNothing);
      expect(find.bySemanticsLabel(RegExp(token)), findsNothing);
    });

    testScreen('a merchant asks for the ticket by its id and goes to the order it is about', (screen) async {
      await openMerchant(screen, ticket(orderId: 2478));
      expect(screen.api.sent('GET', '/client/tickets/{id}').first.path, '/client/tickets/$ticketId');
      await screen.tap(find.text('Related order #2478'));
      expect(screen.routes.visited, [const AppDestination.order('2478')]);
    });

    testScreen('the order can be opened although its name could not be read', (screen) async {
      serveTicket(screen, ticket(orderId: 2478), (_) => FakeReply.unreachable());
      await screen.signIn(AccountFamily.client);
      await screen.show(const TicketPage.account(ticketId));
      await screen.tap(find.text('Open the order'));
      expect(screen.routes.visited, [const AppDestination.order('2478')]);
    });

    testScreen('the last own message changes from sent to seen when support reads it', (screen) async {
      final server = await openGuest(screen);
      expect(find.text('Sent, 08:10'), findsOneWidget);
      server.send(readFrame('support', 4, number: 'T-318'));
      await screen.pass();
      expect(find.text('Seen, 08:10'), findsOneWidget);
      expect(find.textContaining('Sent'), findsNothing);
    });

    testScreen('the badge follows the status, and a lost link is named until it is back', (screen) async {
      final server = await openGuest(screen);
      server.send(updatedFrame('pending', 9, number: 'T-318'));
      await screen.pass();
      expect(find.text('Awaiting reply'), findsOneWidget);
      expect(find.text('We are waiting for your reply.'), findsOneWidget);
      await screen.tester.runAsync(server.streams.last.close);
      await screen.pass();
      expect(find.text('Reconnecting…'), findsOneWidget);
      expect(find.text('Great, I will wait for your reply.'), findsOneWidget);
      // The next try comes after a moment that is chosen by chance.
      for (var second = 0; second < 60 && server.streams.length == 1; second++) {
        await screen.pass(1000);
      }
      server.send(ready);
      await screen.pass();
      expect(find.text('Reconnecting…'), findsNothing);
      expect(find.text('IMEI-HUB Support'), findsOneWidget);
    });

    testScreen(
      'in the largest text a lost link hides neither the status nor the reply box over the keyboard',
      (screen) async {
        final server = await openGuest(screen, ticket(status: 'pending'));
        await screen.tester.runAsync(server.streams.last.close);
        screen.tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await screen.pass();
        expect(find.text('Reconnecting…').hitTestable(), findsOneWidget);
        expect(find.text('Awaiting reply').hitTestable(), findsOneWidget);
        await screen.type(find.byType(TextField), 'Any news?');
        expect(screen.tester.getRect(find.byType(TextField)).bottom, lessThan(smallPhone.height - 260));
        expect(find.byType(TextField).hitTestable(), findsOneWidget);
      },
      size: smallPhone,
      text: 2,
    );

    testScreen('a message in Arabic stands from the right', (screen) async {
      const words = 'مرحبا، الطلب مرفوض';
      await openGuest(screen, ticket(messages: [message(1, '07:31', words)]));
      expect(screen.tester.widget<Text>(find.text(words)).textDirection, TextDirection.rtl);
    });
  });

  group('the list', () {
    double offset(LiveScreen screen) => screen.tester.state<ScrollableState>(_list).position.pixels;

    testScreen('opens at the newest message and says that it was read', (screen) async {
      await openGuest(screen, ticket(messages: manyMessages));
      expect(find.text('Message number 40').hitTestable(), findsOneWidget);
      expect(find.text('Message number 1').hitTestable(), findsNothing);
      expect(screen.api.sent('POST', '/store/v1/tickets/{token}/read').single.body, {'upToMessageId': 40});
    });

    testScreen('at its end a new message comes into view and is marked read', (screen) async {
      final server = await openGuest(screen, ticket(messages: manyMessages));
      server.send(messageFrame(message(41, '08:41', 'The supplier answered.'), number: 'T-318'));
      await screen.pass();
      expect(find.text('The supplier answered.').hitTestable(), findsOneWidget);
      expect(find.text('New message'), findsNothing);
      expect(screen.api.sent('POST', '/store/v1/tickets/{token}/read').last.body, {'upToMessageId': 41});
    });

    testScreen('further up nothing moves for a new message, and a pill leads down to it', (screen) async {
      final server = await openGuest(screen, ticket(messages: manyMessages));
      await screen.tester.drag(_list, const Offset(0, 900));
      await screen.pass();
      final reads = screen.api.sent('POST', '/store/v1/tickets/{token}/read').length;
      final held = find.text('Message number 24');
      final before = screen.tester.getTopLeft(held);
      server.send(messageFrame(message(41, '08:41', 'The supplier answered.'), number: 'T-318'));
      await screen.tester.runAsync(pumpEventQueue);
      for (var frame = 0; frame < 30; frame++) {
        await screen.tester.pump(const Duration(milliseconds: 16));
        expect(screen.tester.getTopLeft(held).dy, moreOrLessEquals(before.dy, epsilon: 0.5));
      }
      expect(find.text('New message'), findsOneWidget);
      expect(spoken('New message'), findsOne);
      expect(screen.api.sent('POST', '/store/v1/tickets/{token}/read'), hasLength(reads));

      server.send(messageFrame(message(42, '08:42', 'Your order is open again.'), number: 'T-318'));
      await screen.pass();
      expect(screen.tester.getTopLeft(held).dy, moreOrLessEquals(before.dy, epsilon: 0.5));
      await screen.tap(find.text('2 new messages'));
      await screen.pass();
      expect(offset(screen), 0);
      expect(find.text('Your order is open again.').hitTestable(), findsOneWidget);
      expect(find.text('2 new messages'), findsNothing);
      expect(screen.api.sent('POST', '/store/v1/tickets/{token}/read').last.body, {'upToMessageId': 42});
    });

    testScreen('the keyboard keeps the newest message in view', (screen) async {
      await openGuest(screen, ticket(messages: manyMessages));
      screen.tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await screen.pass();
      expect(find.text('Message number 40').hitTestable(), findsOneWidget);
      expect(screen.tester.getBottomLeft(find.byType(TextField)).dy, lessThan(designPhone.height - 300));
    });

    testScreen('a notice stands over the reply box, also while the keyboard is open', (screen) async {
      await openGuest(screen);
      NoticeHost.of(screen.tester.element(find.byType(TicketReplyBar))).problem('The file could not be saved.');
      for (final keyboard in [0.0, 300.0]) {
        screen.tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
        await screen.pass(1000);
        final reply = screen.tester.getTopLeft(find.byType(TicketReplyBar)).dy;
        expect(screen.tester.getBottomLeft(find.byType(Notice)).dy, reply - 16, reason: '$keyboard');
      }
    });

    testScreen('the keyboard moves the messages without building them again', (screen) async {
      await openGuest(screen, ticket(messages: manyMessages));
      List<Widget> bubbles() => screen.tester.widgetList(find.byType(TicketBubble, skipOffstage: false)).toList();
      final before = bubbles();
      expect(before, hasLength(40));
      for (var height = 30.0; height <= 300; height += 30) {
        screen.tester.view.viewInsets = FakeViewPadding(bottom: height);
        await screen.tester.pump(const Duration(milliseconds: 16));
      }
      expect(bubbles(), [for (final bubble in before) same(bubble)]);
    });
  });

  testScreen(
    'the smallest phone with the largest text and the keyboard still shows what is written',
    (screen) async {
      await openGuest(screen, ticket(status: 'pending'));
      screen.api.on('POST', '/store/v1/tickets/{token}/messages', (_) => FakeReply.unreachable());
      screen.files.files = [pdf('first.pdf'), pdf('second.pdf', 6 * 1024 * 1024)];
      screen.api.reply('POST', '/store/v1/tickets/{token}/files', storedFile(31));
      await screen.tap(find.bySemanticsLabel('Attach a file'));
      await screen.tap(find.text('Choose a file'));
      screen.tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await screen.type(find.byType(TextField), 'One\nTwo\nThree\nFour\nFive\nSix');
      await screen.tap(find.bySemanticsLabel('Send reply'));
      final field = screen.tester.getRect(find.byType(TextField));
      expect(field.bottom, lessThanOrEqualTo(smallPhone.height - 260));
      expect(field.top, greaterThan(44));
      expect(_written(screen), 'One\nTwo\nThree\nFour\nFive\nSix');
    },
    size: smallPhone,
    text: 2,
  );

  for (final (name, size, text, keyboard) in [
    ('the smallest phone with the largest text', smallPhone, 2.0, 290.0),
    ('a phone on its side', smallPhone.flipped, 1.0, 181.0),
  ]) {
    testScreen(
      'on $name a refused reply with a file scrolls under the bar of the ticket',
      (screen) async {
        screen.tester.view
          ..padding = const FakeViewPadding(top: 24, bottom: 24)
          ..viewPadding = const FakeViewPadding(top: 24, bottom: 24);
        await openGuest(screen);
        screen.api
          ..on('POST', '/store/v1/tickets/{token}/messages', (_) => FakeReply.unreachable())
          ..reply('POST', '/store/v1/tickets/{token}/files', storedFile(31));
        screen.files.files = [pdf('invoice.pdf')];
        await screen.tap(find.bySemanticsLabel('Attach a file'));
        await screen.tap(find.text('Choose a file'));
        await screen.type(find.byType(TextField), 'The invoice.');
        screen.tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
        await screen.tap(find.bySemanticsLabel('Send reply'));
        expect(find.bySemanticsLabel('Back').hitTestable(), findsOneWidget);
        expect(find.byType(TextField).hitTestable(), findsOneWidget);

        final reply = find.byType(TicketReplyBar);
        final room = screen.tester.getRect(reply);
        expect(room.top, greaterThanOrEqualTo(screen.tester.getRect(find.byType(TicketBar)).bottom));
        expect(room.bottom, size.height - keyboard);
        await screen.tester.drag(reply, const Offset(0, 600));
        await screen.pass();
        expect(find.text('invoice.pdf').hitTestable(), findsOneWidget);
        final refusal = find.textContaining('Could not reach the server');
        await screen.tester.ensureVisible(refusal);
        await screen.pass();
        expect(screen.tester.getRect(refusal).top, greaterThanOrEqualTo(room.top));
        expect(screen.tester.getRect(refusal).bottom, lessThanOrEqualTo(room.bottom));
      },
      size: size,
      text: text,
    );
  }

  group('a reply', () {
    const route = '/store/v1/tickets/{token}/messages';
    Finder send() => find.bySemanticsLabel('Send reply');

    testScreen('is sent once for two taps, shows at the end and empties the box', (screen) async {
      await openGuest(screen, ticket(messages: manyMessages));
      final answer = Completer<FakeReply>();
      screen.api.on('POST', route, (_) => answer.future);
      await screen.tester.drag(_list, const Offset(0, 900));
      await screen.pass();
      await screen.type(find.byType(TextField), '  Thank you.  ');
      await screen.tap(send());
      expect(find.bySemanticsLabel('Sending your reply'), findsOneWidget);
      await screen.tester.tap(find.bySemanticsLabel('Sending your reply'));
      answer.complete(FakeReply(201, message(41, '08:41', 'Thank you.', mine: true)));
      await screen.pass();
      expect(screen.api.sent('POST', route).single.body, {'body': 'Thank you.'});
      expect(find.text('Thank you.').hitTestable(), findsOneWidget);
      expect(find.text('Sent, 08:41'), findsOneWidget);
      expect(_written(screen), isEmpty);
    });

    testScreen('cannot be sent while it is empty', (screen) async {
      await openGuest(screen);
      await screen.type(find.byType(TextField), '   ');
      await screen.tester.tap(send(), warnIfMissed: false);
      await screen.pass();
      expect(screen.api.sent('POST', route), isEmpty);
    });

    testScreen('that did not arrive stays in the box, and the next tap sends it', (screen) async {
      await openGuest(screen);
      screen.api
        ..on('POST', route, (_) => FakeReply.unreachable())
        ..reply('POST', route, message(5, '08:41', 'Thank you.', mine: true));
      await screen.type(find.byType(TextField), 'Thank you.');
      await screen.tap(send());
      expect(find.textContaining('Could not reach the server'), findsOneWidget);
      expect(_written(screen), 'Thank you.');
      await screen.tap(send());
      expect(find.textContaining('Could not reach the server'), findsNothing);
      expect(screen.api.sent('POST', route), hasLength(2));
      expect(find.text('Sent, 08:41'), findsOneWidget);
    });

    testScreen('that is too long says how much fits and sends nothing', (screen) async {
      await openGuest(screen);
      await screen.type(find.byType(TextField), 'a' * 4001);
      await screen.tap(send());
      expect(find.text('A message can have up to 4,000 characters.'), findsOneWidget);
      expect(screen.api.sent('POST', route), isEmpty);
    });

    testScreen('waits for its files, and says so only until they are there', (screen) async {
      const waits = 'Wait for the files to finish uploading.';
      await openGuest(screen);
      final stored = Completer<FakeReply>();
      screen.api
        ..on('POST', '/store/v1/tickets/{token}/files', (_) => stored.future)
        ..reply('POST', route, message(5, '08:41', 'The invoice.', mine: true));
      screen.files.files = [pdf('invoice.pdf')];
      await screen.tap(find.bySemanticsLabel('Attach a file'));
      await screen.tap(find.text('Choose a file'));
      await screen.type(find.byType(TextField), 'The invoice.');
      await screen.tap(send());
      expect(find.text(waits), findsOneWidget);
      expect(screen.api.sent('POST', route), isEmpty);
      stored.complete(FakeReply(201, storedFile(31)));
      await screen.pass();
      expect(find.text(waits), findsNothing);
      await screen.tap(send());
      expect(screen.api.sent('POST', route).single.body, {
        'body': 'The invoice.',
        'fileIds': [31],
      });
    });

    testScreen('carries its files, without the one that was removed', (screen) async {
      await openGuest(screen);
      screen.api
        ..reply('POST', '/store/v1/tickets/{token}/files', storedFile(31))
        ..reply('POST', '/store/v1/tickets/{token}/files', storedFile(32))
        ..reply(
          'POST',
          route,
          message(5, '08:41', '', mine: true, files: [attachment(32, 'second.pdf', 'application/pdf', 100)]),
        );
      screen.files.files = [pdf('first.pdf'), pdf('second.pdf')];
      await screen.tap(find.bySemanticsLabel('Attach a file'));
      await screen.tap(find.text('Choose a file'));
      await screen.settle();
      await screen.tap(find.bySemanticsLabel('Remove first.pdf'));
      expect(find.text('first.pdf'), findsNothing);
      await screen.tap(send());
      expect(screen.api.sent('POST', route).single.body, {
        'body': '',
        'fileIds': [32],
      });
      expect(find.bySemanticsLabel('Remove second.pdf'), findsNothing);
      expect(find.text('second.pdf'), findsOneWidget);
    });
  });

  group('a file of a message', () {
    const route = '/store/v1/tickets/{token}/files/{fileId}';
    final receipt = attachment(5, 'receipt.pdf', 'application/pdf', 2048);

    Future<void> open(LiveScreen screen, Map<String, Object?> file) => openGuest(
      screen,
      ticket(
        messages: [
          message(1, '07:31', 'Look at this.', files: [file]),
        ],
      ),
    );

    testScreen('is fetched once and saved on the phone', (screen) async {
      screen.api.on('GET', route, (_) => fileReply(Uint8List(2048), 'receipt.pdf', 'application/pdf'));
      await open(screen, receipt);
      expect(screen.api.sent('GET', route), isEmpty);
      await screen.tap(find.text('receipt.pdf'));
      await screen.tap(find.text('receipt.pdf'));
      expect(screen.api.sent('GET', route).single.path, endsWith('/files/5'));
      expect([for (final file in screen.phone.saved) file.name], ['receipt.pdf', 'receipt.pdf']);
      expect(find.text('File saved'), findsOneWidget);
    });

    testScreen('that cannot be had says why, and is asked for again', (screen) async {
      screen.api.on('GET', route, (_) => FakeReply.unreachable());
      await open(screen, receipt);
      await screen.tap(find.text('receipt.pdf'));
      expect(find.textContaining('Could not reach the server'), findsOneWidget);
      expect(screen.phone.saved, isEmpty);
      screen.api.on('GET', route, (_) => fileReply(Uint8List(2048), 'receipt.pdf', 'application/pdf'));
      await screen.tap(find.text('receipt.pdf'));
      expect(screen.phone.saved, hasLength(1));
    });

    testScreen('that is a picture is not shown in the app, only saved like the others', (screen) async {
      final bytes = Uint8List(67001);
      screen.api.on('GET', route, (_) => fileReply(bytes, 'phone.jpg', 'image/jpeg'));
      await open(screen, attachment(6, 'phone.jpg', 'image/jpeg', bytes.length));
      expect(screen.api.sent('GET', route), isEmpty);
      await screen.tap(find.bySemanticsLabel(RegExp('^Save phone.jpg, ')));
      expect(screen.phone.saved.single.name, 'phone.jpg');
    });

    testScreen('that the shop no longer has says so', (screen) async {
      screen.api.problem('GET', route, 404, 'NOT_FOUND');
      await open(screen, receipt);
      await screen.tap(find.text('receipt.pdf'));
      expect(find.text('This file is no longer available.'), findsOneWidget);
    });
  });

  group('a closed ticket', () {
    testScreen('takes no reply and leads to a new ticket about the same order', (screen) async {
      await openGuest(screen, ticket(status: 'resolved', orderId: 12));
      expect(find.text('This ticket is closed'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await screen.tap(find.text('Open a new ticket'));
      expect(screen.routes.visited, [newTicketDestination(signedIn: false, orderId: 12)]);
    });

    testScreen('that closes while a reply is written says that it was cleared', (screen) async {
      final server = await openGuest(screen);
      await screen.type(find.byType(TextField), 'One more thing');
      server.send(updatedFrame('resolved', 9, number: 'T-318'));
      await screen.pass();
      expect(find.text('The reply you were writing was not sent and has been cleared.'), findsOneWidget);
      server.send(updatedFrame('open', 10, number: 'T-318'));
      await screen.pass();
      expect(_written(screen), isEmpty);
    });

    testScreen('that refused a message lets it be copied, and gives it back when support opens it again', (
      screen,
    ) async {
      final copied = <String>[];
      screen.tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
        return null;
      });
      final server = await openGuest(screen);
      screen.api.problem('POST', '/store/v1/tickets/{token}/messages', 409, 'TICKET_RESOLVED');
      await screen.type(find.byType(TextField), 'One more thing');
      server.ticket = ticket(status: 'resolved');
      await screen.tap(find.bySemanticsLabel('Send reply'));
      expect(find.text('Your message (not sent)'), findsOneWidget);
      await screen.tap(find.text('Copy'));
      expect(copied, ['One more thing']);
      server.send(updatedFrame('open', 20, number: 'T-318'));
      await screen.pass();
      expect(_written(screen), 'One more thing');
    });
  });

  group('without a conversation', () {
    testScreen('the skeleton is named, and a failed read can be tried again', (screen) async {
      final server = serveTicket(screen)..onRead = (_) => FakeReply.unreachable();
      await screen.show(const TicketPage.guest(token));
      expect(find.text('Ticket'), findsOneWidget);
      expect(find.byType(FailureMessage), findsOneWidget);
      final answer = Completer<FakeReply>();
      server.onRead = (_) => answer.future;
      await screen.tap(find.text('Try again'));
      expect(find.bySemanticsLabel('Loading the ticket'), findsOneWidget);
      answer.complete(FakeReply(200, server.ticket));
      await screen.settle();
      expect(find.text('Great, I will wait for your reply.'), findsOneWidget);
    });

    testScreen('a link that has ended leads to a new ticket', (screen) async {
      serveTicket(screen).onRead = (_) => problemReply(404, 'TICKET_NOT_FOUND');
      await screen.show(const TicketPage.guest(token));
      await screen.tap(find.text('Send a new ticket'));
      expect(screen.routes.visited, [newTicketDestination(signedIn: false, orderId: null)]);
    });

    testScreen("a merchant's ticket asks a visitor to sign in", (screen) async {
      serveTicket(screen);
      await screen.show(const TicketPage.account(ticketId));
      await screen.tap(find.text('Sign in'));
      expect(screen.routes.visited, [const AppDestination.signIn()]);
      expect(screen.api.sent('GET', '/client/tickets/{id}'), isEmpty);
    });

    testScreen('nothing of it stays on screen when the merchant signs out', (screen) async {
      await openMerchant(screen, ticket(orderId: 2478));
      await screen.type(find.byType(TextField), 'One more thing');
      screen.api.reply('POST', '/client/auth/logout', null);
      await screen.tester.runAsync(screen.container.read(sessionControllerProvider.notifier).signOut);
      await screen.pass();
      expect(find.text('Sign in to read this ticket'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Great, I will wait for your reply.'), findsNothing);
      expect(find.textContaining('2478'), findsNothing);
      expect(find.textContaining('T-318'), findsNothing);
    });

    testScreen('what the ticket is about closes with it when the session ends', (screen) async {
      await openMerchant(screen, ticket(orderId: 2478));
      await screen.tap(find.text('Ticket T-318'));
      expect(find.text('Order rejected, the phone is supported'), findsOneWidget);
      screen.api.reply('POST', '/client/auth/logout', null);
      await screen.tester.runAsync(screen.container.read(sessionControllerProvider.notifier).signOut);
      await screen.pass(1500);
      expect(find.text('Order rejected, the phone is supported'), findsNothing);
      // Nothing lies over the page any more.
      await screen.tap(find.text('Sign in'));
      expect(screen.routes.visited, [const AppDestination.signIn()]);
    });

    testScreen("a merchant's ticket is not open to a customer", (screen) async {
      serveTicket(screen);
      await screen.signIn(AccountFamily.store);
      await screen.show(const TicketPage.account(ticketId));
      expect(find.text('You cannot open this ticket'), findsOneWidget);
      await screen.tap(find.text('Back to support'));
      // Back from there does not lead to the ticket again.
      expect(screen.routes.replaced, [const AppDestination.tickets()]);
    });

    testScreen('a sign-in puts the ticket away, and it opens again on request', (screen) async {
      final server = await openGuest(screen);
      await screen.signIn(AccountFamily.store);
      await screen.pass();
      expect(find.text('The account changed'), findsOneWidget);
      expect(find.text('Great, I will wait for your reply.'), findsNothing);
      await screen.tap(find.text('Open it again'));
      await screen.settle();
      expect(find.text('Great, I will wait for your reply.'), findsOneWidget);
      expect(server.streams.length, greaterThan(1));
    });
  });
}

/// The text in the reply box.
String _written(LiveScreen screen) => screen.tester.widget<TextField>(find.byType(TextField)).controller!.text;

/// The conversation itself: the reply box scrolls too.
final _list = find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable)).first;
