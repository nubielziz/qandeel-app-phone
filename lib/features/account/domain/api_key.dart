import 'package:freezed_annotation/freezed_annotation.dart';

part 'api_key.freezed.dart';

/// Whether an API key works.
enum ApiKeyState { active, expired, revoked }

/// A key of a merchant account. The team makes, changes and revokes keys; the app only shows them.
@freezed
abstract class ApiKey with _$ApiKey {
  const factory ApiKey({
    required int id,
    required String name,

    /// The start of the key; the whole key was shown once, when it was made.
    required String prefix,

    /// Empty for any address.
    required List<String> allowedIps,
    required int rateLimitPerMin,
    required DateTime? lastUsedAt,

    /// Empty for a key that was never used.
    required String lastUsedIp,
    required DateTime? expiresAt,
    required DateTime? revokedAt,
    required DateTime createdAt,
  }) = _ApiKey;

  const ApiKey._();

  ApiKeyState stateAt(DateTime now) {
    if (revokedAt != null) return ApiKeyState.revoked;
    return expiresAt?.isBefore(now) ?? false ? ApiKeyState.expired : ApiKeyState.active;
  }
}
