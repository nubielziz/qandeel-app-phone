import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';
import 'package:json_annotation/json_annotation.dart';

part 'account_profile_dto.g.dart';

/// `AccountMe` of the contract: `GET /client/auth/me`, `GET` and `PATCH /store/v1/me`, `PATCH /client/profile`.
@JsonSerializable(createToJson: false)
final class AccountProfileDto {
  const AccountProfileDto({
    required this.id,
    required this.name,
    required this.email,
    required this.status,
    required this.rank,
    required this.hasPassword,
    required this.mustChangePassword,
    required this.twofaEnabled,
    required this.currency,
    required this.marketingOptIn,
    required this.company,
    required this.username,
    required this.phone,
    required this.country,
    required this.address,
    required this.taxId,
    required this.emailVerifiedAt,
    required this.createdAt,
  });

  factory AccountProfileDto.fromJson(Json json) => _$AccountProfileDtoFromJson(json);

  final int id;
  final String name;
  final String email;
  final String status;
  final AccountRankDto rank;
  final bool hasPassword;
  final bool mustChangePassword;
  final bool twofaEnabled;
  final String? currency;
  final bool marketingOptIn;
  final String company;
  final String username;
  final String phone;
  final String country;
  final String address;
  final String taxId;
  final String? emailVerifiedAt;
  final String createdAt;

  AccountProfile toDomain() => AccountProfile(
    id: id,
    name: name,
    email: email,
    status: wireValue(AccountStatus.values, status, AccountStatus.unknown),
    rank: rank.toDomain(),
    hasPassword: hasPassword,
    mustChangePassword: mustChangePassword,
    twoFactorEnabled: twofaEnabled,
    currency: currency,
    marketingOptIn: marketingOptIn,
    company: company,
    username: username,
    phone: phone,
    country: country,
    address: address,
    taxId: taxId,
    emailVerifiedAt: parseTimeOrNull(emailVerifiedAt),
    createdAt: parseTime(createdAt),
  );
}

@JsonSerializable(createToJson: false)
final class AccountRankDto {
  const AccountRankDto({required this.id, required this.name, required this.kind, required this.discountPercent});

  factory AccountRankDto.fromJson(Json json) => _$AccountRankDtoFromJson(json);

  final int id;
  final String name;
  final String kind;
  final String discountPercent;

  AccountRank toDomain() =>
      AccountRank(id: id, name: name, family: AccountFamily.fromRankKind(kind), discountPercent: discountPercent);
}
