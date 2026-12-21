import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/notifications/domain/notification_preferences.dart';
import 'package:json_annotation/json_annotation.dart';

part 'preferences_dto.g.dart';

/// `GET` and `PUT /client/notification-preferences`.
@JsonSerializable(createToJson: false)
final class NotificationPreferencesDto {
  const NotificationPreferencesDto({required this.email, required this.lowBalanceThreshold, required this.events});

  factory NotificationPreferencesDto.fromJson(Json json) => _$NotificationPreferencesDtoFromJson(json);

  final PreferenceEmailDto email;
  final String? lowBalanceThreshold;
  final List<PreferenceEventDto> events;

  NotificationPreferences toDomain() => NotificationPreferences(
    emailAddress: email.address,
    lowBalanceThreshold: switch (lowBalanceThreshold) {
      final amount? => Money.parse(amount, accountCurrency),
      null => null,
    },
    events: [for (final event in events) event.toDomain()],
  );
}

@JsonSerializable(createToJson: false)
final class PreferenceEmailDto {
  const PreferenceEmailDto({required this.address});

  factory PreferenceEmailDto.fromJson(Json json) => _$PreferenceEmailDtoFromJson(json);

  final String address;
}

@JsonSerializable(createToJson: false)
final class PreferenceEventDto {
  const PreferenceEventDto({required this.event, required this.label, required this.email});

  factory PreferenceEventDto.fromJson(Json json) => _$PreferenceEventDtoFromJson(json);

  final String event;
  final String label;
  final bool email;

  PreferenceEvent toDomain() => PreferenceEvent(event: event, label: label, email: email);
}
