import 'dart:math';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/notifications/domain/price_change.dart';

part 'notification_item.freezed.dart';

/// What a notification is about: its icon.
enum NotificationCategory implements WireEnum {
  announcement('announcement'),
  marketing('marketing'),
  order('order'),
  payment('payment'),
  wallet('wallet'),
  billing('billing'),
  support('support'),
  account('account'),
  alert('alert'),
  price('price'),
  unknown('');

  const NotificationCategory(this.wire);

  @override
  final String wire;
}

/// One item of the account's inbox.
@freezed
abstract class NotificationItem with _$NotificationItem {
  const factory NotificationItem({
    required int id,
    required NotificationCategory category,

    /// Plain text, like [body]: never markup.
    required String title,
    required String body,

    /// A site path for `AppLinks.fromPath`, or null.
    required String? link,

    /// Null while the item is unread.
    required DateTime? readAt,
    required DateTime createdAt,

    /// The API's name of what happened (`order.completed`), or null.
    required String? event,

    /// The services of a price notice; empty for every other item.
    required List<PriceLine> prices,

    /// How many services a price notice is about in all, or null for every other item.
    required int? pricesTotal,
  }) = _NotificationItem;

  const NotificationItem._();

  bool get isUnread => readAt == null;

  /// Whether [body] names the balance of the account, which a person may have chosen to hide.
  bool get namesBalance => event == 'wallet.low_balance';

  /// The services of a price notice that have no line of their own.
  int get moreServices => max(0, (pricesTotal ?? 0) - prices.length);
}
