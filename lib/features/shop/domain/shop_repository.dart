import 'package:imei_hub/core/cache/cached_resource.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';

/// The shop's settings and the visitor's choice of currency.
abstract interface class ShopRepository {
  CachedResource<ShopConfig> config();

  /// The code the person chose on this device, or null.
  Future<String?> chosenCurrency();
  Future<void> saveChosenCurrency(String code);
  Future<void> forgetChosenCurrency();
}
