import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/account/domain/api_key.dart';
import 'package:json_annotation/json_annotation.dart';

part 'api_key_dto.g.dart';

/// A row of `GET /client/api-keys`.
@JsonSerializable(createToJson: false)
final class ApiKeyDto {
  const ApiKeyDto({
    required this.id,
    required this.name,
    required this.prefix,
    required this.allowedIps,
    required this.rateLimitPerMin,
    required this.lastUsedAt,
    required this.lastUsedIp,
    required this.expiresAt,
    required this.revokedAt,
    required this.createdAt,
  });

  factory ApiKeyDto.fromJson(Json json) => _$ApiKeyDtoFromJson(json);

  final int id;
  final String name;
  final String prefix;
  final List<String> allowedIps;
  final int rateLimitPerMin;
  final String? lastUsedAt;
  final String lastUsedIp;
  final String? expiresAt;
  final String? revokedAt;
  final String createdAt;

  ApiKey toDomain() => ApiKey(
    id: id,
    name: name,
    prefix: prefix,
    allowedIps: List.unmodifiable(allowedIps),
    rateLimitPerMin: rateLimitPerMin,
    lastUsedAt: parseTimeOrNull(lastUsedAt),
    lastUsedIp: lastUsedIp,
    expiresAt: parseTimeOrNull(expiresAt),
    revokedAt: parseTimeOrNull(revokedAt),
    createdAt: parseTime(createdAt),
  );
}
