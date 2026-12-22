import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/support/presentation/guest_ticket_form_page.dart';
import 'package:imei_hub/features/support/presentation/new_ticket_page.dart';
import 'package:imei_hub/features/support/presentation/support_page.dart';

import '../../support/fake_api.dart';
import '../support/live.dart';
import '../support/pump.dart';
import 'support_answers.dart';

void main() {
  setUpAll(loadAppFont);

  Future<void> merchant(LiveScreen screen, {List<Map<String, Object?>>? tickets, int? total}) async {
    screen
      ..answerShop()
      ..answerOrders()
      ..answerTickets(tickets ?? boardTickets, total: total);
    await screen.signIn(AccountFamily.client);
  }

  screenPictures('support_tickets', prepare: merchant, page: () => const SupportPage());

  screenPictures(
    'support_empty',
    prepare: (screen) => merchant(screen, tickets: []),
    page: () => const SupportPage(),
  );

  screenPictures(
    'support_failed',
    prepare: (screen) async {
      screen
        ..answerShop()
        ..api.on('GET', '/client/tickets', (_) => FakeReply.unreachable());
      await screen.signIn(AccountFamily.client);
    },
    page: () => const SupportPage(),
  );

  screenPictures(
    'support_loading',
    prepare: (screen) async {
      screen
        ..answerShop()
        ..api.on('GET', '/client/tickets', (_) => Completer<FakeReply>().future);
      await screen.signIn(AccountFamily.client);
    },
    page: () => const SupportPage(),
  );

  screenPictures(
    'support_visitor',
    prepare: (screen) => screen.visit(tickets: {secretToken: 'T-1042', '${secretToken}2': 'T-1017'}),
    page: () => const SupportPage(),
  );

  group('the tickets of an account', () {
    testScreen('say who wrote last and when, and open their conversation', (screen) async {
      await merchant(screen);
      await screen.show(const SupportPage());
      for (final (last, numberAndDay) in [
        ('New reply', 'T-1318 · Today'),
        ('You wrote', 'T-1305 · Yesterday'),
        ('Support replied', 'T-1291 · Oct 20, 2026'),
        ('No messages yet', 'T-1290 · Feb 3, 2025'),
      ]) {
        expect(find.text(last), findsOneWidget);
        expect(find.text(numberAndDay), findsOneWidget);
      }
      await screen.tap(find.text('Payment not in wallet'));
      expect(screen.routes.visited, [const AppDestination.ticket(1318)]);
    });

    testScreen('of a customer open by their token, which is not shown', (screen) async {
      screen
        ..answerShop()
        ..answerOrders()
        ..api.example('GET', '/store/v1/me/tickets');
      await screen.signIn(AccountFamily.store);
      await screen.show(const SupportPage());
      await screen.tap(find.text('Where is my unlock? (SF-20431)'));
      expect(screen.routes.visited, [const AppDestination.guestTicket(secretToken)]);
      expect(find.textContaining(secretToken), findsNothing);
    });

    testScreen('show one state at a time, and all of them again', (screen) async {
      await merchant(screen);
      await screen.show(const SupportPage());
      screen.answerTickets([]);
      await screen.tap(find.text('All tickets'));
      await screen.tap(find.text('Resolved').last);
      expect(screen.api.sent('GET', '/client/tickets').last.query['status'], ['resolved']);
      expect(find.text('No tickets here'), findsOneWidget);
      screen.answerTickets(boardTickets);
      await screen.tap(find.text('Show all tickets'));
      expect(screen.api.sent('GET', '/client/tickets').last.query, isNot(contains('status')));
      expect(find.text('Payment not in wallet'), findsOneWidget);
    });

    testScreen('load the next page at the end', (screen) async {
      await merchant(screen, tickets: [for (var id = 25; id > 0; id--) ticketRow(id, 'Question $id')], total: 26);
      await screen.show(const SupportPage());
      screen.answerTickets([ticketRow(99, 'The oldest question')], total: 26);
      await screen.tester.drag(find.text('What happened?'), const Offset(0, -1500));
      await screen.pass();
      expect(screen.api.sent('GET', '/client/tickets').last.query['_start'], ['25']);
      expect(find.text('The oldest question'), findsOneWidget);
    });

    testScreen('can be read again after a failure, while the topics still work', (screen) async {
      screen
        ..answerShop()
        ..answerOrders()
        ..api.on('GET', '/client/tickets', (_) => FakeReply.unreachable());
      await screen.signIn(AccountFamily.client);
      await screen.show(const SupportPage());
      expect(find.text('We could not load your tickets'), findsOneWidget);
      expect(find.text('Order delay'), findsOneWidget);
      final told = find.textContaining('connection').evaluate().length;
      await screen.tap(find.text('Try again'));
      expect(find.textContaining('connection'), findsNWidgets(told + 1));
      screen.answerTickets(boardTickets);
      await screen.tap(find.text('Try again'));
      expect(find.text('Payment not in wallet'), findsOneWidget);
    });

    testScreen('stay when a pull finds no connection, and the page says so', (screen) async {
      await merchant(screen);
      await screen.show(const SupportPage());
      screen.api.on('GET', '/client/tickets', (_) => FakeReply.unreachable());
      await screen.tester.drag(find.text('What happened?'), const Offset(0, 320));
      await screen.pass(1500);
      expect(screen.api.sent('GET', '/client/tickets').length, greaterThan(1));
      expect(find.text('Payment not in wallet'), findsOneWidget);
      expect(find.textContaining('connection'), findsOneWidget);
    });

    testScreen('leave the screen with the account', (screen) async {
      await merchant(screen);
      await screen.show(const SupportPage());
      expect(find.text('Payment not in wallet'), findsOneWidget);
      await screen.signOut();
      expect(find.text('Payment not in wallet'), findsNothing);
      expect(find.text('Coming back later?'), findsOneWidget);
    });
  });

  testScreen('a topic starts a ticket about it', (screen) async {
    await merchant(screen);
    await screen.show(const SupportPage());
    await screen.tap(find.text('Refund'));
    await screen.pass();
    expect(find.byType(NewTicketPage), findsOneWidget);
    expect(find.text('Refund'), findsOneWidget);
  });

  testScreen('a customer who comes from an order writes about it', (screen) async {
    screen
      ..answerShop()
      ..answerOrders()
      ..answerTickets([], family: AccountFamily.store);
    await screen.signIn(AccountFamily.store);
    final token = exampleOf('GET', '/store/v1/me/orders')['trackingToken']! as String;
    await screen.show(SupportPage(order: token));
    await screen.tap(find.widgetWithText(AppButton, 'New ticket'));
    await screen.pass();
    expect(find.textContaining('SF-4021 · Vodafone UK iPhone Unlock'), findsOneWidget);
    expect(find.textContaining(token), findsNothing);
  });

  group('a visitor', () {
    testScreen('finds the tickets of this phone without their tokens', (screen) async {
      await screen.visit(tickets: {secretToken: 'T-1042'});
      await screen.show(const SupportPage());
      expect(find.text('Opened on Nov 9, 2026'), findsOneWidget);
      expect(find.textContaining(secretToken), findsNothing);
      await screen.tap(find.text('Ticket T-1042'));
      expect(screen.routes.visited, [const AppDestination.guestTicket(secretToken)]);
    });

    testScreen('writes in a form without an account, or signs in', (screen) async {
      await screen.visit();
      await screen.show(const SupportPage());
      expect(find.text('Your tickets'), findsNothing);
      await screen.tap(find.text('Sign in'));
      expect(screen.routes.visited, [const AppDestination.signIn()]);
      await screen.tap(find.text('Wrong IMEI entered'));
      await screen.pass();
      expect(find.byType(GuestTicketFormPage), findsOneWidget);
      expect(find.text('Wrong IMEI entered'), findsOneWidget);
    });
  });

  testScreen('the shop is reached by what its staff gave, and a phone that cannot says so', (screen) async {
    await screen.visit();
    await screen.show(const SupportPage());
    await screen.tap(find.text('Telegram'));
    await screen.tap(find.text('support@example.com'));
    expect(screen.app.launcher.outside, [
      Uri.parse('https://t.me/example_shop'),
      Uri.parse('mailto:support@example.com'),
    ]);
    screen.app.launcher.succeeds = false;
    await screen.tap(find.text('Telegram'));
    expect(find.text('No app on this phone opens this.'), findsOneWidget);
  });

  testScreen('without contacts there is no heading for them', (screen) async {
    await screen.visit(contacts: false);
    await screen.show(const SupportPage());
    expect(find.text('What happened?'), findsOneWidget);
    expect(find.text('Contact us'), findsNothing);
  });
}
