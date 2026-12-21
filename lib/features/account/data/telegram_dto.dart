import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/account/domain/telegram.dart';
import 'package:json_annotation/json_annotation.dart';

part 'telegram_dto.g.dart';

/// `GET /client/telegram/link`.
@JsonSerializable(createToJson: false)
final class TelegramStatusDto {
  const TelegramStatusDto({
    required this.available,
    required this.linked,
    required this.username,
    required this.linkedAt,
  });

  factory TelegramStatusDto.fromJson(Json json) => _$TelegramStatusDtoFromJson(json);

  final bool available;
  final bool linked;
  final String? username;
  final String? linkedAt;

  TelegramStatus toDomain() => TelegramStatus(
    available: available,
    linked: linked,
    username: (username?.trim().isEmpty ?? true) ? null : username,
    linkedAt: parseTimeOrNull(linkedAt),
  );
}

/// `POST /client/telegram/link`.
@JsonSerializable(createToJson: false)
final class TelegramLinkDto {
  const TelegramLinkDto({required this.url, required this.expiresAt});

  factory TelegramLinkDto.fromJson(Json json) => _$TelegramLinkDtoFromJson(json);

  final String url;
  final String expiresAt;

  /// Null when [url] is not an address of Telegram: it must never be opened.
  TelegramLink? toDomain() {
    final end = parseTime(expiresAt);
    final address = telegramAddress(url);
    return address == null ? null : TelegramLink(url: address, expiresAt: end);
  }
}
