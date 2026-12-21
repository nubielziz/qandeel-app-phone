import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/notifications/domain/notification_item.dart';
import 'package:imei_hub/features/notifications/domain/price_change.dart';
import 'package:imei_hub/features/notifications/domain/unread_count.dart';
import 'package:json_annotation/json_annotation.dart';

part 'notification_dto.g.dart';

/// A row of the inbox lists and the item of a `notification.created` frame.
@JsonSerializable(createToJson: false)
final class NotificationDto {
  const NotificationDto({
    required this.id,
    required this.category,
    required this.title,
    required this.body,
    required this.link,
    required this.readAt,
    required this.createdAt,
    required this.event,
    required this.prices,
    required this.pricesTotal,
  });

  factory NotificationDto.fromJson(Json json) => _$NotificationDtoFromJson(json);

  final int id;
  final String category;
  final String title;
  final String body;
  final String? link;
  final String? readAt;
  final String createdAt;
  final String? event;
  final List<PriceLineDto>? prices;
  final int? pricesTotal;

  NotificationItem toDomain() => NotificationItem(
    id: id,
    category: wireValue(NotificationCategory.values, category, NotificationCategory.unknown),
    title: title,
    body: body,
    link: link,
    readAt: parseTimeOrNull(readAt),
    createdAt: parseTime(createdAt),
    event: event,
    prices: [for (final line in prices ?? const <PriceLineDto>[]) line.toDomain()],
    pricesTotal: pricesTotal,
  );
}

@JsonSerializable(createToJson: false)
final class PriceLineDto {
  const PriceLineDto({
    required this.serviceId,
    required this.name,
    required this.slug,
    required this.previousPrice,
    required this.price,
    required this.currency,
  });

  factory PriceLineDto.fromJson(Json json) => _$PriceLineDtoFromJson(json);

  final int serviceId;
  final String name;
  final String? slug;
  final String previousPrice;
  final String price;
  final String currency;

  PriceLine toDomain() => PriceLine(
    serviceId: serviceId,
    name: name,
    slug: slug,
    previousPrice: Money.parse(previousPrice, currency),
    price: Money.parse(price, currency),
  );
}

/// `GET …/notifications/unread-count`.
@JsonSerializable(createToJson: false)
final class UnreadCountDto {
  const UnreadCountDto({required this.unread});

  factory UnreadCountDto.fromJson(Json json) => _$UnreadCountDtoFromJson(json);

  final int unread;

  int toDomain() => clampUnread(unread);
}

/// `POST …/notifications/read-all`.
@JsonSerializable(createToJson: false)
final class MarkedReadDto {
  const MarkedReadDto({required this.updated});

  factory MarkedReadDto.fromJson(Json json) => _$MarkedReadDtoFromJson(json);

  final int updated;

  int toDomain() => updated;
}
