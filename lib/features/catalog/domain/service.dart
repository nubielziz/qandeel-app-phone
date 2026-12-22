import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/money/decimal_value.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/validation/order_field.dart';
import 'package:imei_hub/core/validation/quantity_rule.dart';
import 'package:imei_hub/features/catalog/domain/delivery.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

part 'service.freezed.dart';

/// The group of the catalog a service is in.
@freezed
abstract class ServiceCategory with _$ServiceCategory {
  const factory ServiceCategory({required int id, required String name}) = _ServiceCategory;
}

/// The price of one unit, in the currency the answer was asked for.
@freezed
abstract class ServicePrice with _$ServicePrice {
  const factory ServicePrice({
    required Money net,
    required Money tax,
    required Money gross,

    /// In percent. Zero when the buyer's country has no tax, or none was named.
    required DecimalValue taxRate,
  }) = _ServicePrice;
}

/// A service of the shop at its public price: a card of a list.
@freezed
abstract class Service with _$Service {
  const factory Service({
    required int id,

    /// The name of its page in the shop's addresses.
    required String slug,
    required String title,
    required String summary,
    required String brand,

    /// The carrier it is for, or empty.
    required String network,

    /// The country it is for, or empty.
    required String country,
    required bool isFeatured,
    required ServiceType type,
    required ServiceCategory category,
    required ServiceAvailability availability,

    required Delivery delivery,

    /// When it first went on sale, or null when that was not recorded.
    required DateTime? listedAt,

    /// The path of its own picture (`mediaPath`), or null.
    required String? picturePath,
    required ServicePrice price,
  }) = _Service;
}

/// The page of a service: what it does and what an order of it asks for.
@freezed
abstract class ServiceDetail with _$ServiceDetail {
  const factory ServiceDetail({
    required Service service,

    /// Markdown.
    required String description,

    /// Markdown: what the buyer has to prepare.
    required String requirements,
    required QuantityRule quantity,

    /// The boxes of the order form, in their order.
    required List<OrderField> fields,
    required List<ServiceFaq> faqs,
  }) = _ServiceDetail;
}

/// Whether [failure] says that the API takes no question about the service at [slug]: it refuses an address of more than 100
/// characters, and a listing can have a longer one. Another try does not help there.
bool isRefusedAddress(String slug, Object? failure) =>
    slug.length > 100 && failure is ApiFailure && failure.status == 400;

@freezed
abstract class ServiceFaq with _$ServiceFaq {
  const factory ServiceFaq({
    required String question,

    /// Markdown.
    required String answer,
  }) = _ServiceFaq;
}
