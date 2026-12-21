import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';
import 'package:imei_hub/features/session/domain/profile_changes.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';

part 'preferences_form.freezed.dart';

/// The choices of a retail account: the currency prices are shown in and whether it takes marketing emails.
@freezed
abstract class PreferencesForm with _$PreferencesForm {
  const factory PreferencesForm({required String currency, required bool marketingOptIn}) = _PreferencesForm;

  /// The boxes as they start: the account's currency while the shop offers it, else [shown] (the choice of this device, or
  /// the base currency).
  factory PreferencesForm.of(
    AccountProfile account, {
    required Iterable<ShopCurrency> offered,
    required String shown,
  }) => PreferencesForm(
    currency: switch (account.currency) {
      final own? when offered.any((currency) => currency.code == own) => own,
      _ => shown,
    },
    marketingOptIn: account.marketingOptIn,
  );

  const PreferencesForm._();

  /// What a save sends: only what differs from what the boxes [started] with.
  ProfileChanges changesFrom(PreferencesForm started) => ProfileChanges(
    currency: currency == started.currency ? null : currency,
    marketingOptIn: marketingOptIn == started.marketingOptIn ? null : marketingOptIn,
  );
}
