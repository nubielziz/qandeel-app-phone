import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';

part 'profile_changes.freezed.dart';

/// What a profile change sends: only what is not null. An empty text clears the value.
///
/// [currency] and [marketingOptIn] belong to retail accounts, [company], [address] and [taxId] to merchants; the API refuses a key
/// of the other family.
@freezed
abstract class ProfileChanges with _$ProfileChanges {
  const factory ProfileChanges({
    String? name,
    String? phone,

    /// ISO 3166-1 alpha-2.
    String? country,
    String? currency,
    bool? marketingOptIn,
    String? company,
    String? address,
    String? taxId,
  }) = _ProfileChanges;

  const ProfileChanges._();

  bool get isEmpty => this == const ProfileChanges();

  /// Whether [account] has every one of these values already.
  bool areIn(AccountProfile account) => [
    (name, account.name),
    (phone, account.phone),
    (country, account.country),
    (currency, account.currency),
    (marketingOptIn, account.marketingOptIn),
    (company, account.company),
    (address, account.address),
    (taxId, account.taxId),
  ].every((value) => value.$1 == null || value.$1 == value.$2);
}
