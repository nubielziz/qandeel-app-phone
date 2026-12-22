import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/cache/cached_resource.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/format/phone/country.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/profile_changes.dart';
import 'package:imei_hub/features/shop/data/api_shop_repository.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';
import 'package:imei_hub/features/shop/domain/shop_menu.dart';
import 'package:imei_hub/features/shop/domain/shop_repository.dart';

final shopRepositoryProvider = Provider<ShopRepository>(
  (ref) => ApiShopRepository(
    ref.watch(apiClientProvider),
    ref.watch(jsonStoreProvider),
    ref.watch(appLinksProvider),
    ref.watch(clockProvider),
  ),
);

/// The shop's settings.
final class ShopConfigController extends CachedNotifier<ShopConfig> {
  @override
  CachedResource<ShopConfig> resource() => ref.watch(shopRepositoryProvider).config();
}

final shopConfigProvider = AsyncNotifierProvider<ShopConfigController, ShopConfig>(ShopConfigController.new);

/// The items of the shop's menu; the shop's own row while its settings cannot be read.
final shopMenuProvider = FutureProvider<List<ShopMenuItem>>((ref) async {
  try {
    return (await ref.watch(shopConfigProvider.future)).menu;
  } on Failure {
    return ownShopMenu(serviceTypes: defaultServiceTypes, helpCenter: true);
  }
});

/// The currency public prices are shown in: that of the retail account which is signed in, else the person's choice on this
/// device, else the base currency.
final class CurrencyController extends AsyncNotifier<ShopCurrency> {
  /// What the account has chosen, on whichever device, or was given with its country.
  static final _own = accountProvider.select(
    (account) => account == null || account.family.isMerchant ? null : account.currency,
  );

  @override
  Future<ShopCurrency> build() async {
    // Another account, or a change of this one: only a currency that differs is a reason to read the prices again.
    ref.listen(_own, (_, own) {
      if (own != null) unawaited(_takeOver(own));
    });
    final config = await ref.watch(shopConfigProvider.future);
    final repository = ref.watch(shopRepositoryProvider);
    final shown = config.currency(await repository.chosenCurrency());
    final own = ref.read(_own);
    if (own == null || own == shown.code || !_offers(config, own)) return shown;
    // The next start shows it before the account is read.
    await repository.saveChosenCurrency(own);
    return config.currency(own);
  }

  static bool _offers(ShopConfig config, String code) => config.currencies.any((currency) => currency.code == code);

  Future<void> _takeOver(String own) async {
    try {
      final shown = await future;
      final config = await ref.read(shopConfigProvider.future);
      if (ref.mounted && ref.read(_own) == own && own != shown.code && _offers(config, own)) await follow(own);
    } on Failure {
      // Without the shop's settings there are no prices to show. `build` starts again once they are there.
    }
  }

  /// Shows prices in another currency, at once. A retail account also gets it as its profile's currency; when that fails the
  /// choice holds on this device for now, as on the website.
  Future<void> choose(String code) async {
    final chosen = await follow(code);
    if (!ref.mounted) return;
    if (ref.read(accountScopeOrNullProvider) case final scope? when !scope.isMerchant) {
      try {
        await ref.read(sessionControllerProvider.notifier).updateProfile(ProfileChanges(currency: chosen.code));
      } on Failure {
        // The device's choice is what the app reads.
      }
    }
  }

  /// Takes over the currency the API now keeps for the account (a new country gives it another one). Null forgets the choice, so
  /// the base currency shows. Nothing is sent. Returns the currency that shows.
  Future<ShopCurrency> follow(String? code) async {
    // The first read must be over: it would replace the choice when it ends.
    await future;
    final config = await ref.read(shopConfigProvider.future);
    final currency = config.currency(code);
    final repository = ref.read(shopRepositoryProvider);
    // Saved before it shows: a rebuild in between then reads the new choice.
    await (code == null ? repository.forgetChosenCurrency() : repository.saveChosenCurrency(currency.code));
    if (ref.mounted) state = AsyncData(currency);
    return currency;
  }
}

final currencyProvider = AsyncNotifierProvider<CurrencyController, ShopCurrency>(CurrencyController.new);

/// The countries a person can choose: those the shop sells to, or every country while its settings cannot be read. The API has
/// the last word.
final offeredCountriesProvider = FutureProvider<List<Country>>((ref) async {
  try {
    final config = await ref.watch(shopConfigProvider.future);
    return shopCountries(config.taxRates.map((rate) => rate.country));
  } on Failure {
    return countries;
  }
});
