import 'package:imei_hub/core/cache/cached_resource.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/links/app_link.dart';
import 'package:imei_hub/core/network/api_client.dart';
import 'package:imei_hub/core/storage/json_store.dart';
import 'package:imei_hub/features/shop/data/shop_config_dto.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';
import 'package:imei_hub/features/shop/domain/shop_repository.dart';

final class ApiShopRepository implements ShopRepository {
  const ApiShopRepository(this._api, this._store, this._links, this._now);

  static const _currencyKey = 'preference.currency';

  final ApiClient _api;
  final JsonStore _store;
  final AppLinks _links;
  final DateTime Function() _now;

  @override
  CachedResource<ShopConfig> config() => CachedResource(
    store: _store,
    key: 'shop.config',
    load: () => _api.get('/store/v1/config', decode: (json) => json),
    decode: (json) => object(ShopConfigDto.fromJson)(json).toDomain(_links),
    now: _now,
  );

  @override
  Future<String?> chosenCurrency() async {
    final code = await _store.read(_currencyKey);
    return code is String ? code : null;
  }

  @override
  Future<void> saveChosenCurrency(String code) => _store.write(_currencyKey, code);

  @override
  Future<void> forgetChosenCurrency() => _store.delete(_currencyKey);
}
