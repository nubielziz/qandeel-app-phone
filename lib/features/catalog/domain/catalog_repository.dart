import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/features/catalog/domain/merchant_service.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';

/// The services the shop sells: the public catalog, and a merchant's own one with its prices.
abstract interface class CatalogRepository {
  /// The page of a public service, priced in [currency]. The tax is added once the buyer's country is known, and the region for
  /// the countries that tax by region.
  Future<ServiceDetail> service(
    String slug, {
    required String currency,
    String? buyerCountry,
    String? region,
    RequestCancellation? cancellation,
  });

  /// A service the signed-in merchant may order. `NOT_FOUND` means that it is not offered to this account.
  Future<MerchantServiceDetail> merchantService(int id, {RequestCancellation? cancellation});
}
