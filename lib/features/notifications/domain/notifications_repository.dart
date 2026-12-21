import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/notifications/domain/notification_item.dart';
import 'package:imei_hub/features/notifications/domain/notification_preferences.dart';

/// The inbox of the signed-in account and, for a merchant, what it is told by email.
abstract interface class NotificationsRepository {
  /// Items from [start], at most [limit], newest first.
  Future<Page<NotificationItem>> items(
    AccountFamily family, {
    required bool unreadOnly,
    required int start,
    required int limit,
    RequestCancellation? cancellation,
  });

  /// 0 to 100.
  Future<int> unreadCount(AccountFamily family, {RequestCancellation? cancellation});

  Future<void> markRead(AccountFamily family, int id);

  /// Marks everything up to [upToId] and returns how many items that were.
  Future<int> markAllRead(AccountFamily family, {required int upToId});

  Future<NotificationPreferences> preferences({RequestCancellation? cancellation});

  Future<NotificationPreferences> savePreferences(PreferencesChange change);
}
