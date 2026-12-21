import 'package:freezed_annotation/freezed_annotation.dart';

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
}
