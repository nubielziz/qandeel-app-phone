import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/links/ticket_links.dart';
import 'package:imei_hub/core/session/account_family.dart';

void main() {
  group('a new ticket from a closed one', () {
    test('a visitor gets the public form, without the order number', () {
      expect(newTicketDestination(signedIn: false, orderId: 12), const AppDestination.support());
      expect(newTicketDestination(signedIn: false, orderId: null), const AppDestination.support());
    });

    test('a signed-in account gets its form with the order', () {
      expect(newTicketDestination(signedIn: true, orderId: 7), const AppDestination.newTicket(order: 7));
      expect(newTicketDestination(signedIn: true, orderId: null), const AppDestination.newTicket());
      expect(newTicketDestination(signedIn: true, orderId: 0), const AppDestination.newTicket());
      expect(newTicketDestination(signedIn: true, orderId: -4), const AppDestination.newTicket());
    });
  });

  group('a ticket just opened', () {
    test('a retail account reads it by its token', () {
      expect(
        createdTicketDestination(AccountFamily.store, token: 'abc_DEF-1', id: 9),
        const AppDestination.guestTicket('abc_DEF-1'),
      );
    });

    test('a merchant reads it by its number', () {
      expect(createdTicketDestination(AccountFamily.client, token: 'ignored', id: 42), const AppDestination.ticket(42));
    });

    test('an answer that holds nothing to open leads nowhere', () {
      expect(createdTicketDestination(AccountFamily.store, token: null, id: 9), isNull);
      expect(createdTicketDestination(AccountFamily.store, token: '', id: null), isNull);
      expect(createdTicketDestination(AccountFamily.client, token: 'abc', id: null), isNull);
      expect(createdTicketDestination(AccountFamily.client, token: null, id: 0), isNull);
    });
  });
}
