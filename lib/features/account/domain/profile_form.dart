import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/format/phone/phone_number.dart';
import 'package:imei_hub/core/validation/field_issue.dart';
import 'package:imei_hub/features/account/domain/field_codes.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';
import 'package:imei_hub/features/session/domain/profile_changes.dart';

part 'profile_form.freezed.dart';

/// The boxes of a profile as they were typed. The two families edit different ones.
@freezed
sealed class ProfileForm with _$ProfileForm {
  /// A retail account's own details. Its currency and marketing choice are saved apart, as preferences.
  const factory ProfileForm.retail({required String name, required String phone, required String country}) =
      RetailProfileForm;

  const factory ProfileForm.merchant({
    required String name,
    required String company,
    required String phone,
    required String country,
    required String address,
    required String taxId,
  }) = MerchantProfileForm;

  /// The boxes as they start: what the account holds now.
  factory ProfileForm.of(AccountProfile account) => account.family.isMerchant
      ? ProfileForm.merchant(
          name: account.name,
          company: account.company,
          phone: account.phone,
          country: account.country,
          address: account.address,
          taxId: account.taxId,
        )
      : ProfileForm.retail(name: account.name, phone: account.phone, country: account.country);

  const ProfileForm._();

  /// What a save sends: only what differs from what the boxes [started] with, so a box nobody touched never overwrites a
  /// newer value of the account. Texts are trimmed, a phone box without a number clears the phone, and a country is
  /// changed, never removed.
  ProfileChanges changesFrom(ProfileForm started) {
    String? changed(String typed, String before) => typed.trim() == before.trim() ? null : typed.trim();
    final common = ProfileChanges(
      name: changed(name, started.name),
      phone: changed(isOnlyDialCode(phone) ? '' : phone, started.phone),
      country: country.isEmpty || country == started.country ? null : country,
    );
    return switch ((this, started)) {
      (final MerchantProfileForm now, final MerchantProfileForm before) => common.copyWith(
        company: changed(now.company, before.company),
        address: changed(now.address, before.address),
        taxId: changed(now.taxId, before.taxId),
      ),
      _ => common,
    };
  }

  /// What stands in the way of sending [changes], by field; empty when nothing does.
  Map<String, FieldIssue> problems(ProfileChanges changes) => {
    'name': ?switch (this) {
      RetailProfileForm() => switch (changes.name?.length) {
        final length? when length < 2 || length > 120 => const FieldIssue('full_name_length'),
        _ => null,
      },
      MerchantProfileForm() => name.trim().isEmpty ? const FieldIssue('required') : _longer(changes.name, 120),
    },
    'phone': ?_longer(changes.phone, 40),
    'company': ?_longer(changes.company, 160),
    'address': ?_longer(changes.address, 300),
    'taxId': ?_longer(changes.taxId, 40),
  };

  /// The API's refusal of a save, with the codes that have the profile's own sentences.
  ApiFailure refusal(ApiFailure failure) => recoded(
    failure,
    (field) => switch ((field.field, field.code)) {
      ('country', 'unsupported') => 'country_unsupported',
      ('name', 'too_small' || 'too_big') when this is RetailProfileForm => 'full_name_length',
      _ => field.code,
    },
  );

  static FieldIssue? _longer(String? text, int most) =>
      text != null && text.length > most ? const FieldIssue('too_long') : null;
}

/// How a save of the profile or of the preferences ended.
@freezed
sealed class SaveResult with _$SaveResult {
  /// Nothing differed, so nothing was sent.
  const factory SaveResult.unchanged() = NothingChanged;

  /// [pricesNowIn] is the currency a new country gave the account, when it is another one than before.
  const factory SaveResult.saved({String? pricesNowIn}) = ChangesSaved;
}
