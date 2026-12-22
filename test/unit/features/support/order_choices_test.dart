import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/support/domain/order_choices.dart';

final _recent = <RecentOrder>[
  (id: 12, service: 'iPhone unlock', createdAt: DateTime.utc(2026, 11, 9, 12)),
  (id: 9, service: 'Carrier check', createdAt: DateTime.utc(2026, 11, 5, 12)),
];

void main() {
  List<(int, String)> named(AccountFamily family, List<RecentOrder> recent, int? order) => [
    for (final choice in orderChoices(family, recent, order)) (choice.id, choice.number),
  ];

  test('lists each recent order with the name of its family, its service and its date', () {
    expect(
      orderChoices(AccountFamily.store, _recent, null).first,
      OrderChoice(id: 12, number: 'SF-12', service: 'iPhone unlock', date: DateTime.utc(2026, 11, 9, 12)),
    );
    expect(named(AccountFamily.store, _recent, null), [(12, 'SF-12'), (9, 'SF-9')]);
    expect(named(AccountFamily.client, _recent, null), [(12, '#12'), (9, '#9')]);
  });

  test('puts a named order that is older than the recent ones first, by its number alone', () {
    expect(named(AccountFamily.store, _recent, 3), [(3, 'SF-3'), (12, 'SF-12'), (9, 'SF-9')]);
    expect(named(AccountFamily.client, _recent, 3).first, (3, '#3'));
    expect(
      orderChoices(AccountFamily.client, _recent, 3).first,
      const OrderChoice(id: 3, number: '#3', service: null, date: null),
    );
  });

  test('adds nothing for a named order that is listed', () {
    expect(named(AccountFamily.store, _recent, 9), [(12, 'SF-12'), (9, 'SF-9')]);
  });

  test('offers the named order when no order could be read', () {
    expect(named(AccountFamily.client, [], 5), [(5, '#5')]);
    expect(named(AccountFamily.store, [], null), isEmpty);
  });
}
