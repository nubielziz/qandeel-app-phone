import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/session/account_scope.dart';

part 'account_profile.freezed.dart';

/// Whether an account may act.
enum AccountStatus implements WireEnum {
  active('active'),
  suspended('suspended'),
  blocked('blocked'),
  anonymized('anonymized'),
  unknown('');

  const AccountStatus(this.wire);

  @override
  final String wire;
}

/// The rank of an account: its prices and which routes it uses.
@freezed
abstract class AccountRank with _$AccountRank {
  const factory AccountRank({
    required int id,
    required String name,
    required AccountFamily family,

    /// The rank's discount in percent, as the API writes it (`15.0000`).
    required String discountPercent,
  }) = _AccountRank;
}

/// The signed-in account. The API gives the same shape for every rank.
@freezed
abstract class AccountProfile with _$AccountProfile {
  const factory AccountProfile({
    required int id,
    required String name,
    required String email,
    required AccountStatus status,
    required AccountRank rank,
    required bool hasPassword,
    required bool mustChangePassword,
    required bool twoFactorEnabled,

    /// The account's shop currency, or null when it has none.
    required String? currency,
    required bool marketingOptIn,
    required String company,
    required String username,
    required String phone,

    /// ISO 3166-1 alpha-2, or empty.
    required String country,
    required String address,
    required String taxId,

    /// Null while the address is not verified.
    required DateTime? emailVerifiedAt,
    required DateTime createdAt,
  }) = _AccountProfile;

  const AccountProfile._();

  AccountFamily get family => rank.family;
  AccountScope get scope => AccountScope(accountId: id, family: family);
  bool get isEmailVerified => emailVerifiedAt != null;

  /// What the app offers this account. The API refuses each of these again by itself.
  bool get canUseInvoices => family.isMerchant;
  bool get canSeeApiKeys => family.isMerchant;
  bool get canSetNotificationPreferences => family.isMerchant;
  bool get canUseTwoFactor => hasPassword;
  bool get canRequestErasure => !family.isMerchant;
}
