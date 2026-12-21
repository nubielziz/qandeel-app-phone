import 'package:flutter_test/flutter_test.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/notifications/domain/notification_event.dart';
import 'package:imei_hub/features/notifications/domain/notification_item.dart';
import 'package:imei_hub/features/notifications/domain/notification_list.dart';
import 'package:imei_hub/features/notifications/domain/notification_toast.dart';
import 'package:imei_hub/features/notifications/domain/price_change.dart';
import 'package:imei_hub/features/notifications/domain/unread_count.dart';

NotificationItem _item(int id, {int hour = 10, DateTime? readAt, int? pricesTotal}) => NotificationItem(
  id: id,
  category: NotificationCategory.order,
  title: 'Item $id',
  body: '',
  link: null,
  readAt: readAt,
  createdAt: DateTime.utc(2026, 12, 7, hour),
  event: 'order.completed',
  prices: const [],
  pricesTotal: pricesTotal,
);

PriceLine _line(String previous, String price, {String? slug}) => PriceLine(
  serviceId: 1,
  name: 'Unlock',
  slug: slug,
  previousPrice: Money.parse(previous, 'USD'),
  price: Money.parse(price, 'USD'),
);

final _readAt = DateTime.utc(2026, 12, 7, 12);
final _before = DateTime.utc(2026, 12, 6);

List<int> _ids(List<NotificationItem> items) => [for (final item in items) item.id];

void main() {
  group('an item that arrives', () {
    final list = [_item(2), _item(1, hour: 9)];

    test('goes to its place, newest first, and never twice', () {
      final arrived = withArrived(list, _item(3, hour: 11), NotificationView.all);
      expect(_ids(arrived), [3, 2, 1]);
      expect(_ids(withArrived(arrived, _item(3, hour: 11), NotificationView.all)), [3, 2, 1]);
      expect(_ids(list), [2, 1]);
    });

    test('goes by its time, then by its id', () {
      expect(_ids(withArrived(list, _item(5, hour: 8), NotificationView.all)), [2, 1, 5]);
      expect(_ids(withArrived(list, _item(4), NotificationView.all)), [4, 2, 1]);
    });

    test('is not taken by the unread view once it is read', () {
      expect(withArrived(const [], _item(3, readAt: _before), NotificationView.unread), isEmpty);
      expect(withArrived(const [], _item(3), NotificationView.unread), hasLength(1));
    });
  });

  group('a read', () {
    final list = [_item(3, hour: 11), _item(2), _item(1, hour: 9, readAt: _before)];
    List<DateTime?> readAt(NotificationsRead read) => [
      for (final item in withRead(list, read, NotificationView.all, _readAt)) item.readAt,
    ];

    test('marks the named items and keeps the time of one that was read', () {
      expect(readAt(const NotificationsRead(ids: {3, 1})), [_readAt, null, _before]);
    });

    test('marks everything up to an id, or everything', () {
      expect(readAt(const NotificationsRead(all: true, upToId: 2)), [null, _readAt, _before]);
      expect(readAt(const NotificationsRead(all: true)), [_readAt, _readAt, _before]);
    });

    test('takes the read items out of the unread view', () {
      final unread = [list[0], list[1]];
      expect(_ids(withRead(unread, const NotificationsRead(ids: {3}), NotificationView.unread, _readAt)), [2]);
    });
  });

  test('the newest id on screen is the greatest one, 0 for none', () {
    expect(newestIdOf(const []), 0);
    expect(newestIdOf([_item(4), _item(9), _item(2)]), 9);
  });

  group('a price notice', () {
    test('says which way a price moved', () {
      expect(_line('10', '8.5').direction, PriceDirection.down);
      expect(_line('10', '12').direction, PriceDirection.up);
      expect(_line('10', '10').direction, PriceDirection.same);
    });

    test('gives the change as a whole percent of the old price, without a sign', () {
      expect(_line('10', '8.5').changePercent, '15');
      expect(_line('10', '12').changePercent, '20');
      expect(_line('3', '2').changePercent, '33');
      expect(_line('3', '4').changePercent, '33');
    });

    test('rounds half away from zero and says <1 below half a percent', () {
      expect(_line('200', '199').changePercent, '1');
      expect(_line('200', '201').changePercent, '1');
      expect(_line('1000', '999').changePercent, '<1');
      expect(_line('5', '5').changePercent, '0');
    });

    test('has no percent when the old price is zero', () {
      expect(_line('0', '5').changePercent, isNull);
    });

    test('leads to the service only by a plain slug', () {
      expect(_line('1', '2', slug: 'iphone-15-unlock').link, '/services/iphone-15-unlock');
      for (final slug in [null, '', '../account', 'a/b', 'Upper']) {
        expect(_line('1', '2', slug: slug).link, isNull, reason: '$slug');
      }
    });

    test('counts the services it has no line for, never below none', () {
      expect(_item(1, pricesTotal: 25).moreServices, 25);
      expect(_item(1).moreServices, 0);
      expect(_item(1, pricesTotal: 1).copyWith(prices: [_line('1', '2'), _line('2', '3')]).moreServices, 0);
    });
  });

  group('the text of a toast', () {
    test('is one line', () {
      expect(toastText('Line one\n\nLine   two '), 'Line one Line two');
    });

    test('is cut after 120 characters', () {
      expect(toastText('x' * 500), '${'x' * 120}…');
      expect(toastText('y' * 120), 'y' * 120);
    });

    test('never cuts an emoji in two, and markup stays text', () {
      expect(toastText('😀' * 121), '${'😀' * 120}…');
      expect(toastText('<b>bold</b> &amp; <script>'), '<b>bold</b> &amp; <script>');
    });
  });

  test('the badge says 99+ at the cap of the API', () {
    expect([clampUnread(-3), clampUnread(7), clampUnread(250)], [0, 7, 100]);
    expect(unreadBadge(99), '99');
    expect(unreadBadge(100), '99+');
  });
}
