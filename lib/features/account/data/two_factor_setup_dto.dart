import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/account/domain/security.dart';
import 'package:json_annotation/json_annotation.dart';

part 'two_factor_setup_dto.g.dart';

/// `POST /store/v1/me/2fa/setup` and `POST /client/security/2fa/setup`.
@JsonSerializable(createToJson: false)
final class TwoFactorSetupDto {
  const TwoFactorSetupDto({required this.secret, required this.otpauthUrl, required this.qrSvg});

  factory TwoFactorSetupDto.fromJson(Json json) => _$TwoFactorSetupDtoFromJson(json);

  final String secret;
  final String otpauthUrl;
  final String qrSvg;

  TwoFactorSetup toDomain() => TwoFactorSetup(secret: secret, otpauthUrl: otpauthUrl, qrSvg: qrSvg);
}
