import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/validation/order_field.dart';
import 'package:imei_hub/core/validation/quantity_rule.dart';
import 'package:imei_hub/features/catalog/domain/delivery.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

part 'merchant_service.freezed.dart';

/// A service of the signed-in merchant's own catalog, at the price this account pays.
@freezed
abstract class MerchantService with _$MerchantService {
  const factory MerchantService({
    required int id,
    required String name,
    required String code,
    required ServiceType type,
    required ServiceCategory category,

    /// For one unit, without tax.
    required Money price,
    required Delivery delivery,

    /// The staff's note about the service, or empty.
    required String info,
    required QuantityRule quantity,
  }) = _MerchantService;
}

/// A service with everything the order form of a merchant needs.
@freezed
abstract class MerchantServiceDetail with _$MerchantServiceDetail {
  const factory MerchantServiceDetail({
    required MerchantService service,

    /// The boxes of the order form, in their order.
    required List<OrderField> fields,

    /// Values the supplier knows, to look up while typing. They are not a choice of the form.
    required List<ServiceReference> references,
  }) = _MerchantServiceDetail;
}

/// The lists a supplier can publish for a service.
enum ServiceReferenceList implements WireEnum {
  model('model'),
  network('network'),
  mep('mep'),
  unknown('');

  const ServiceReferenceList(this.wire);

  @override
  final String wire;
}

@freezed
abstract class ServiceReference with _$ServiceReference {
  const factory ServiceReference({required ServiceReferenceList list, required String value, required String label}) =
      _ServiceReference;
}
