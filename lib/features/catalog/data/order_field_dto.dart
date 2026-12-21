import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/validation/order_field.dart';
import 'package:json_annotation/json_annotation.dart';

part 'order_field_dto.g.dart';

/// A box of an order form, as both catalogs send it.
@JsonSerializable(createToJson: false)
final class OrderFieldDto {
  const OrderFieldDto({
    required this.key,
    required this.label,
    required this.fieldType,
    required this.required,
    required this.options,
    required this.isMainInput,
    this.regex,
  });

  factory OrderFieldDto.fromJson(Json json) => _$OrderFieldDtoFromJson(json);

  final String key;
  final String label;
  final String fieldType;
  final bool required;
  final List<String> options;
  final bool isMainInput;

  /// Only the merchant's catalog sends it.
  final String? regex;

  OrderField toDomain() => OrderField(
    key: key,
    label: label,
    type: wireValue(OrderFieldType.values, fieldType, OrderFieldType.unknown),
    required: required,
    options: options,
    isMainInput: isMainInput,
    pattern: regex,
  );
}
