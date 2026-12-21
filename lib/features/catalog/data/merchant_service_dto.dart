import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/validation/quantity_rule.dart';
import 'package:imei_hub/features/catalog/data/order_field_dto.dart';
import 'package:imei_hub/features/catalog/data/service_dto.dart';
import 'package:imei_hub/features/catalog/domain/delivery.dart';
import 'package:imei_hub/features/catalog/domain/merchant_service.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:json_annotation/json_annotation.dart';

part 'merchant_service_dto.g.dart';

/// A row of `GET /client/services`.
@JsonSerializable(createToJson: false)
final class MerchantServiceDto {
  const MerchantServiceDto({
    required this.id,
    required this.name,
    required this.code,
    required this.type,
    required this.category,
    required this.price,
    required this.currency,
    required this.slaMinutes,
    required this.deliveryTime,
    required this.info,
    required this.minQty,
    required this.maxQty,
    required this.qtyOptions,
  });

  factory MerchantServiceDto.fromJson(Json json) => _$MerchantServiceDtoFromJson(json);

  final int id;
  final String name;
  final String code;
  final String type;
  final ServiceCategoryDto category;
  final String price;
  final String currency;
  final int slaMinutes;
  final String deliveryTime;
  final String info;
  final int minQty;
  final int maxQty;
  final List<int> qtyOptions;

  MerchantService toDomain() => MerchantService(
    id: id,
    name: name,
    code: code,
    type: wireValue(ServiceType.values, type, ServiceType.unknown),
    category: category.toDomain(),
    price: Money.parse(price, currency),
    // The API's text only repeats the minutes when there are any.
    delivery: Delivery(minutes: slaMinutes, note: slaMinutes > 0 ? '' : deliveryTime.trim()),
    info: info.trim(),
    quantity: QuantityRule(min: minQty, max: maxQty, options: qtyOptions),
  );
}

/// `GET /client/services/{id}`: a list row with the order form.
@JsonSerializable(createToJson: false)
final class MerchantServiceDetailDto {
  const MerchantServiceDetailDto({required this.service, required this.fields, required this.options});

  factory MerchantServiceDetailDto.fromJson(Json json) => _$MerchantServiceDetailDtoFromJson(json);

  @JsonKey(readValue: sameObject)
  final MerchantServiceDto service;
  final List<OrderFieldDto> fields;
  final List<ServiceReferenceDto> options;

  MerchantServiceDetail toDomain() => MerchantServiceDetail(
    service: service.toDomain(),
    fields: [for (final field in fields) field.toDomain()],
    references: [for (final option in options) option.toDomain()],
  );
}

@JsonSerializable(createToJson: false)
final class ServiceReferenceDto {
  const ServiceReferenceDto({required this.list, required this.value, required this.label});

  factory ServiceReferenceDto.fromJson(Json json) => _$ServiceReferenceDtoFromJson(json);

  final String list;
  final String value;
  final String label;

  ServiceReference toDomain() => ServiceReference(
    list: wireValue(ServiceReferenceList.values, list, ServiceReferenceList.unknown),
    value: value,
    label: label,
  );
}
