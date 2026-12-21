import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/cache/cached_resource.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/data/api_shop_repository.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';
import 'package:imei_hub/features/shop/domain/shop_repository.dart';

final shopRepositoryProvider = Provider<ShopRepository>(
  (ref) => ApiShopRepository(ref.watch(apiClientProvider), ref.watch(jsonStoreProvider), ref.watch(clockProvider)),
);

/// The shop's settings.
final class ShopConfigController extends CachedNotifier<ShopConfig> {
  @override
  CachedResource<ShopConfig> resource() => ref.watch(shopRepositoryProvider).config();
}

final shopConfigProvider = AsyncNotifierProvider<ShopConfigController, ShopConfig>(ShopConfigController.new);

/// The currency public prices are shown in: the person's choice on this device, else the base currency.
final class CurrencyController extends AsyncNotifier<ShopCurrency> {
  @override
  Future<ShopCurrency> build() async {
    final config = await ref.watch(shopConfigProvider.future);
    return config.currency(await ref.watch(shopRepositoryProvider).chosenCurrency());
  }

  /// Shows prices in another currency, at once. A retail account also gets it as its profile's currency; when that fails the
  /// choice on this device still holds, as on the website.
  Future<void> choose(String code) async {
    // The first read must be over: it would replace the choice when it ends.
    await future;
    final config = await ref.read(shopConfigProvider.future);
    final chosen = config.currency(code);
    if (!ref.mounted) return;
    state = AsyncData(chosen);
    final repository = ref.read(shopRepositoryProvider);
    await repository.saveChosenCurrency(chosen.code);
    if (ref.read(accountScopeOrNullProvider) case final scope? when !scope.isMerchant) {
      try {
        await repository.saveAccountCurrency(chosen.code);
      } on Failure {
        // The device's choice is what the app reads.
      }
    }
  }
}

final currencyProvider = AsyncNotifierProvider<CurrencyController, ShopCurrency>(CurrencyController.new);
