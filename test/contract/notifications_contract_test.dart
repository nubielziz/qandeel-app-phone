import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/notifications/data/notification_dto.dart';
import 'package:imei_hub/features/notifications/data/preferences_dto.dart';

import '../support/contract.dart';

void main() {
  // Which broadcast an item came from: the app neither shows it nor decides anything by it.
  const unused = {'campaignId'};

  for (final inbox in ['/store/v1/me/notifications', '/client/notifications']) {
    checkContract(
      'GET',
      inbox,
      (json) => [for (final item in listOf(NotificationDto.fromJson)(json)) item.toDomain()],
      ignored: unused,
    );
    checkContract('GET', '$inbox/unread-count', (json) => object(UnreadCountDto.fromJson)(json).toDomain());
    checkContract('POST', '$inbox/read-all', (json) => object(MarkedReadDto.fromJson)(json).toDomain());
  }

  for (final method in ['GET', 'PUT']) {
    checkContract(
      method,
      '/client/notification-preferences',
      (json) => object(NotificationPreferencesDto.fromJson)(json).toDomain(),
    );
  }

  test('a price notice carries its old and new prices and how many services it is about', () {
    final example = (contractRoute('GET', '/client/notifications').example! as List<dynamic>).first as Json;
    final item = NotificationDto.fromJson({
      ...example,
      'category': 'price',
      'event': 'rank.prices_changed',
      'prices': [
        {
          'serviceId': 7,
          'name': 'Network unlock',
          'slug': 'network-unlock',
          'previousPrice': '10.0000',
          'price': '8.5000',
          'currency': 'USD',
        },
        {
          'serviceId': 8,
          'name': 'Carrier check',
          'slug': null,
          'previousPrice': '1.0000',
          'price': '1.2000',
          'currency': 'USD',
        },
      ],
      'pricesTotal': 23,
    }).toDomain();

    expect(item.prices.map((line) => line.price), [Money.parse('8.5', 'USD'), Money.parse('1.2', 'USD')]);
    expect(item.prices.first.previousPrice, Money.parse('10', 'USD'));
    expect(item.prices.first.link, '/services/network-unlock');
    expect(item.prices.last.link, isNull);
    expect(item.moreServices, 21);
  });
}
