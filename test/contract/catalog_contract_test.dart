import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/catalog/data/merchant_service_dto.dart';
import 'package:imei_hub/features/catalog/data/service_dto.dart';

import '../support/contract.dart';

/// Keys of a public service the app has no use for.
const _unusedOfService = {
  // The API keeps it for old clients; `deliveryMinutes` and `etaText` say it better.
  'deliveryTime',
  // The number before its first hyphen is the id.
  'category.slug',
  // The amounts are already in the currency, for the country the request named.
  'price.fxRate',
  'price.taxCountry',
};

void main() {
  checkContract(
    'GET',
    '/store/v1/services/{slug}',
    (json) => object(ServiceDetailDto.fromJson)(json).toDomain(),
    // Search engines read these two, not people.
    ignored: {..._unusedOfService, 'seoTitle', 'seoDescription'},
  );
  checkContract('GET', '/client/services/{id}', (json) => object(MerchantServiceDetailDto.fromJson)(json).toDomain());
}
