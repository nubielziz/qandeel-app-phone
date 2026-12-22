import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/support/domain/order_choices.dart';

final _newest = [
  OrderChoice.of(AccountFamily.store, 12, service: 'iPhone unlock', date: DateTime.utc(2026, 11, 9, 12)),
  OrderChoice.of(AccountFamily.store, 9, service: 'Carrier check', date: DateTime.utc(2026, 11, 5, 12)),
];

void main() {
  List<int> ids(TicketOrders orders) => [for (final order in orders.offered) order.id];

  test('an order has the name its family uses', () {
    expect(OrderChoice.of(AccountFamily.store, 12).number, 'SF-12');
    expect(OrderChoice.of(AccountFamily.client, 12).number, '#12');
  });

  test('the order the form was opened for stands first when it is older than the newest ones', () {
    final orders = ticketOrders(_newest, asked: OrderChoice.of(AccountFamily.store, 3));
    expect(ids(orders), [3, 12, 9]);
    expect(orders.asked, 3);
  });

  test('it stays in its place when it is one of them, with what is known about it', () {
    final orders = ticketOrders(_newest, asked: OrderChoice.of(AccountFamily.store, 9));
    expect(ids(orders), [12, 9]);
    expect(orders.offered.last.service, 'Carrier check');
    expect(orders.asked, 9);
  });

  test('a form that was opened for none has only the newest ones', () {
    final orders = ticketOrders(_newest, asked: null);
    expect(ids(orders), [12, 9]);
    expect(orders.asked, isNull);
    expect(ticketOrders(const [], asked: null).offered, isEmpty);
  });
}
