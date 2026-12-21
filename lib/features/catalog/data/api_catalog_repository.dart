import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/network/api_client.dart';
import 'package:imei_hub/core/network/query.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/features/catalog/data/merchant_service_dto.dart';
import 'package:imei_hub/features/catalog/data/service_dto.dart';
import 'package:imei_hub/features/catalog/domain/catalog_repository.dart';
import 'package:imei_hub/features/catalog/domain/merchant_service.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';

final class ApiCatalogRepository implements CatalogRepository {
  const ApiCatalogRepository(this._api);

  final ApiClient _api;

  @override
  Future<ServiceDetail> service(
    String slug, {
    required String currency,
    String? buyerCountry,
    String? region,
    RequestCancellation? cancellation,
  }) => _api.get(
    '/store/v1/services/${segment(slug)}',
    decode: (json) => object(ServiceDetailDto.fromJson)(json).toDomain(),
    query: {'currency': currency, 'buyerCountry': buyerCountry, 'region': region},
    cancellation: cancellation,
  );

  @override
  Future<MerchantServiceDetail> merchantService(int id, {RequestCancellation? cancellation}) => _api.get(
    '/client/services/${segment(id)}',
    decode: (json) => object(MerchantServiceDetailDto.fromJson)(json).toDomain(),
    cancellation: cancellation,
  );
}
