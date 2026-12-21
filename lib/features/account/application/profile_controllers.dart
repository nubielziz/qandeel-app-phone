import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/format/phone/country.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/account/application/account_providers.dart';
import 'package:imei_hub/features/account/domain/field_codes.dart';
import 'package:imei_hub/features/account/domain/preferences_form.dart';
import 'package:imei_hub/features/account/domain/profile_form.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';

/// The countries the profile offers. A merchant may have any country; a retail account is offered those the shop sells to,
/// and the one it already has.
final profileCountriesProvider = Provider.autoDispose<AsyncValue<List<Country>>>((ref) {
  if (ref.watch(accountProvider.select((account) => account?.family.isMerchant ?? false))) {
    return const AsyncData(countries);
  }
  final saved = ref.watch(accountProvider.select((account) => account?.country ?? ''));
  return ref
      .watch(offeredCountriesProvider)
      .whenData(
        (offered) => saved.isEmpty ? offered : shopCountries([for (final country in offered) country.code, saved]),
      );
});

/// Saving the profile, for both families. The rank decides which form the screen gives.
final class ProfileSaveController extends AccountActionNotifier<SaveResult> {
  /// Sends what was edited in [form] since its boxes were filled with [from]. A screen keeps [from] with its boxes, and fills
  /// both again from the account after a save.
  Future<void> save(ProfileForm form, {required ProfileForm from}) => performToEnd(() async {
    final ref = this.ref;
    final account = ref.read(accountProvider);
    if (account == null) throw const CancelledFailure();
    final changes = form.changesFrom(from);
    if (changes.isEmpty) return const SaveResult.unchanged();
    final problems = form.problems(changes);
    if (problems.isNotEmpty) throw refusedForm(problems);

    final AccountProfile updated;
    try {
      updated = await ref.read(sessionControllerProvider.notifier).updateProfile(changes);
    } on ApiFailure catch (failure) {
      throw form.refusal(failure);
    }
    // Only the shop's route gives a new country another currency.
    if (changes.country == null || account.family.isMerchant) return const SaveResult.saved();
    await _followCurrency(ref, account, updated.currency);
    return SaveResult.saved(pricesNowIn: updated.currency == account.currency ? null : updated.currency);
  });
}

final profileSaveProvider = NotifierProvider.autoDispose<ProfileSaveController, ActionState<SaveResult>>(
  ProfileSaveController.new,
);

/// The preferences of a retail account as the boxes start; null for every other visitor. A screen fills its boxes again
/// when the currency here changes: a new country gives the account another one.
final preferencesFormProvider = Provider.autoDispose<AsyncValue<PreferencesForm?>>((ref) {
  final account = ref.watch(accountProvider);
  final config = ref.watch(shopConfigProvider);
  return ref
      .watch(currencyProvider)
      .whenData(
        (shown) => account == null || account.family.isMerchant
            ? null
            : PreferencesForm.of(account, offered: config.requireValue.currencies, shown: shown.code),
      );
});

/// Saving currency and marketing choice.
final class PreferencesSaveController extends AccountActionNotifier<SaveResult> {
  /// Sends what was edited in [form] since its boxes were filled with [from].
  Future<void> save(PreferencesForm form, {required PreferencesForm from}) => performToEnd(() async {
    final ref = this.ref;
    final account = ref.read(accountProvider);
    if (account == null || account.family.isMerchant) throw const CancelledFailure();
    final changes = form.changesFrom(from);
    if (changes.isEmpty) return const SaveResult.unchanged();
    final updated = await ref.read(sessionControllerProvider.notifier).updateProfile(changes);
    if (changes.currency case final chosen?) await _followCurrency(ref, account, updated.currency ?? chosen);
    return const SaveResult.saved();
  });
}

final preferencesSaveProvider = NotifierProvider.autoDispose<PreferencesSaveController, ActionState<SaveResult>>(
  PreferencesSaveController.new,
);

/// Takes over the currency the API now keeps for [account]. Cancelled when somebody else is signed in by now: the answer
/// must not change what this device shows.
Future<void> _followCurrency(Ref ref, AccountProfile account, String? currency) async {
  if (!ref.mounted || ref.read(accountScopeOrNullProvider) != account.scope) throw const CancelledFailure();
  try {
    await ref.read(currencyProvider.notifier).follow(currency);
  } on Failure {
    // The change is saved; only the shop's settings could not be read to show it.
  }
}
