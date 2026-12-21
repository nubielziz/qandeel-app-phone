import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/network/api_client.dart';
import 'package:imei_hub/core/network/query.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/notifications/data/notification_dto.dart';
import 'package:imei_hub/features/notifications/data/preferences_dto.dart';
import 'package:imei_hub/features/notifications/domain/notification_item.dart';
import 'package:imei_hub/features/notifications/domain/notification_preferences.dart';
import 'package:imei_hub/features/notifications/domain/notifications_repository.dart';

final class ApiNotificationsRepository implements NotificationsRepository {
  const ApiNotificationsRepository(this._api);

  final ApiClient _api;

  @override
  Future<Page<NotificationItem>> items(
    AccountFamily family, {
    required bool unreadOnly,
    required int start,
    required int limit,
    RequestCancellation? cancellation,
  }) => _api.list(
    switch (family) {
      AccountFamily.store => '/store/v1/me/notifications',
      AccountFamily.client => '/client/notifications',
    },
    decodeItem: (json) => object(NotificationDto.fromJson)(json).toDomain(),
    query: listQuery(start: start, limit: limit, filters: {'unread': unreadOnly ? true : null}),
    cancellation: cancellation,
  );

  @override
  Future<int> unreadCount(AccountFamily family, {RequestCancellation? cancellation}) => _api.get(
    switch (family) {
      AccountFamily.store => '/store/v1/me/notifications/unread-count',
      AccountFamily.client => '/client/notifications/unread-count',
    },
    decode: (json) => object(UnreadCountDto.fromJson)(json).toDomain(),
    cancellation: cancellation,
  );

  @override
  Future<void> markRead(AccountFamily family, int id) => _api.run(WriteMethod.post, switch (family) {
    AccountFamily.store => '/store/v1/me/notifications/${segment(id)}/read',
    AccountFamily.client => '/client/notifications/${segment(id)}/read',
  });

  @override
  Future<int> markAllRead(AccountFamily family, {required int upToId}) => _api.write(
    WriteMethod.post,
    switch (family) {
      AccountFamily.store => '/store/v1/me/notifications/read-all',
      AccountFamily.client => '/client/notifications/read-all',
    },
    body: {'upToId': upToId},
    decode: (json) => object(MarkedReadDto.fromJson)(json).toDomain(),
  );

  @override
  Future<NotificationPreferences> preferences({RequestCancellation? cancellation}) =>
      _api.get('/client/notification-preferences', decode: _decodePreferences, cancellation: cancellation);

  @override
  Future<NotificationPreferences> savePreferences(PreferencesChange change) => _api.write(
    WriteMethod.put,
    '/client/notification-preferences',
    body: {
      if (change.changesThreshold) 'lowBalanceThreshold': change.lowBalanceThreshold?.amount,
      if (change.events.isNotEmpty)
        'events': [
          for (final (:event, :email) in change.events) {'event': event, 'email': email},
        ],
    },
    decode: _decodePreferences,
  );

  static NotificationPreferences _decodePreferences(Object? json) =>
      object(NotificationPreferencesDto.fromJson)(json).toDomain();
}
