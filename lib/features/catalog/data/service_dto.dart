import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/links/media_path.dart';
import 'package:imei_hub/core/money/decimal_value.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/validation/quantity_rule.dart';
import 'package:imei_hub/features/catalog/data/order_field_dto.dart';
import 'package:imei_hub/features/catalog/domain/delivery.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:json_annotation/json_annotation.dart';

part 'service_dto.g.dart';

/// A row of `GET /store/v1/services` and of every other list of public services.
@JsonSerializable(createToJson: false)
final class ServiceDto {
  const ServiceDto({
    required this.id,
    required this.slug,
    required this.title,
    required this.summary,
    required this.brand,
    required this.network,
    required this.country,
    required this.isFeatured,
    required this.type,
    required this.category,
    required this.availability,
    required this.deliveryMinutes,
    required this.etaText,
    required this.listedAt,
    required this.imageUrl,
    required this.price,
  });

  factory ServiceDto.fromJson(Json json) => _$ServiceDtoFromJson(json);

  final int id;
  final String slug;
  final String title;
  final String summary;
  final String brand;
  final String network;
  final String country;
  final bool isFeatured;
  final String type;
  final ServiceCategoryDto category;
  final String availability;
  final int deliveryMinutes;
  final String etaText;
  final String? listedAt;
  final String? imageUrl;
  final ServicePriceDto price;

  Service toDomain() => Service(
    id: id,
    slug: slug,
    title: title,
    summary: summary,
    brand: brand,
    network: network,
    country: country,
    isFeatured: isFeatured,
    type: wireValue(ServiceType.values, type, ServiceType.unknown),
    category: category.toDomain(),
    availability: wireValue(ServiceAvailability.values, availability, ServiceAvailability.unknown),
    delivery: Delivery(minutes: deliveryMinutes, note: etaText.trim()),
    listedAt: parseTimeOrNull(listedAt),
    picturePath: mediaPath(imageUrl),
    price: price.toDomain(),
  );
}

@JsonSerializable(createToJson: false)
final class ServiceCategoryDto {
  const ServiceCategoryDto({required this.id, required this.name});

  factory ServiceCategoryDto.fromJson(Json json) => _$ServiceCategoryDtoFromJson(json);

  final int id;
  final String name;

  ServiceCategory toDomain() => ServiceCategory(id: id, name: name);
}

@JsonSerializable(createToJson: false)
final class ServicePriceDto {
  const ServicePriceDto({
    required this.currency,
    required this.net,
    required this.tax,
    required this.gross,
    required this.taxRate,
  });

  factory ServicePriceDto.fromJson(Json json) => _$ServicePriceDtoFromJson(json);

  final String currency;
  final String net;
  final String tax;
  final String gross;
  final String taxRate;

  ServicePrice toDomain() => ServicePrice(
    net: Money.parse(net, currency),
    tax: Money.parse(tax, currency),
    gross: Money.parse(gross, currency),
    taxRate: DecimalValue.parse(taxRate),
  );
}

/// `GET /store/v1/services/{slug}`: a list row with the texts and the order form.
@JsonSerializable(createToJson: false)
final class ServiceDetailDto {
  const ServiceDetailDto({
    required this.service,
    required this.descriptionMd,
    required this.requirementsMd,
    required this.quantity,
    required this.fields,
    required this.faqs,
  });

  factory ServiceDetailDto.fromJson(Json json) => _$ServiceDetailDtoFromJson(json);

  @JsonKey(readValue: sameObject)
  final ServiceDto service;
  final String descriptionMd;
  final String requirementsMd;
  final QuantityDto quantity;
  final List<OrderFieldDto> fields;
  final List<ServiceFaqDto> faqs;

  ServiceDetail toDomain() => ServiceDetail(
    service: service.toDomain(),
    description: descriptionMd.trim(),
    requirements: requirementsMd.trim(),
    quantity: quantity.toDomain(),
    fields: [for (final field in fields) field.toDomain()],
    faqs: [for (final faq in faqs) faq.toDomain()],
  );
}

@JsonSerializable(createToJson: false)
final class QuantityDto {
  const QuantityDto({required this.min, required this.max, required this.options});

  factory QuantityDto.fromJson(Json json) => _$QuantityDtoFromJson(json);

  final int min;
  final int max;
  final List<int> options;

  QuantityRule toDomain() => QuantityRule(min: min, max: max, options: options);
}

@JsonSerializable(createToJson: false)
final class ServiceFaqDto {
  const ServiceFaqDto({required this.question, required this.answerMd});

  factory ServiceFaqDto.fromJson(Json json) => _$ServiceFaqDtoFromJson(json);

  final String question;
  final String answerMd;

  ServiceFaq toDomain() => ServiceFaq(question: question, answer: answerMd);
}
