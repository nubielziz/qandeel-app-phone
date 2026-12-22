import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/links/media_path.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/catalog/data/service_dto.dart';
import 'package:imei_hub/features/catalog/domain/delivery.dart';
import 'package:imei_hub/features/catalog/domain/search_result.dart';
import 'package:imei_hub/features/catalog/domain/suggestions.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:json_annotation/json_annotation.dart';

part 'suggest_dto.g.dart';

/// `GET /store/v1/search/suggest`.
@JsonSerializable(createToJson: false)
final class SuggestDto {
  const SuggestDto({
    required this.engine,
    required this.ghost,
    required this.completions,
    required this.services,
    required this.filters,
    required this.didYouMean,
    required this.popular,
  });

  factory SuggestDto.fromJson(Json json) => _$SuggestDtoFromJson(json);

  final String engine;
  final String? ghost;
  final List<CompletionDto> completions;
  final List<SuggestServiceDto> services;
  final List<SuggestFilterDto> filters;
  final String? didYouMean;
  final List<String> popular;

  SuggestAnswer toDomain() => SuggestAnswer(
    engine: wireValue(SearchEngine.values, engine, SearchEngine.unknown),
    ghost: ghost,
    completions: [for (final completion in completions) completion.text],
    services: [for (final service in services) service.toDomain()],
    // A chip of a kind this app does not know leads nowhere.
    filters: [
      for (final filter in filters.map((dto) => dto.toDomain()))
        if (filter.kind != SuggestFilterKind.unknown) filter,
    ],
    didYouMean: didYouMean,
    popular: popular.where((phrase) => phrase.trim().isNotEmpty).toList(),
  );
}

@JsonSerializable(createToJson: false)
final class CompletionDto {
  const CompletionDto({required this.text});

  factory CompletionDto.fromJson(Json json) => _$CompletionDtoFromJson(json);

  final String text;
}

@JsonSerializable(createToJson: false)
final class SuggestServiceDto {
  const SuggestServiceDto({
    required this.id,
    required this.slug,
    required this.title,
    required this.titleHighlight,
    required this.brand,
    required this.network,
    required this.type,
    required this.category,
    required this.imageUrl,
    required this.availability,
    required this.price,
  });

  factory SuggestServiceDto.fromJson(Json json) => _$SuggestServiceDtoFromJson(json);

  final int id;
  final String slug;
  final String title;
  final String titleHighlight;
  final String brand;
  final String network;
  final String type;
  final ServiceCategoryDto category;
  final String? imageUrl;
  final String availability;
  final SuggestPriceDto price;

  SuggestedService toDomain() => SuggestedService(
    id: id,
    slug: slug,
    title: title,
    titleParts: titleParts(title, titleHighlight),
    brand: brand,
    network: network,
    type: wireValue(ServiceType.values, type, ServiceType.unknown),
    category: category.toDomain(),
    picturePath: mediaPath(imageUrl),
    availability: wireValue(ServiceAvailability.values, availability, ServiceAvailability.unknown),
    net: Money.parse(price.net, price.currency),
    gross: Money.parse(price.gross, price.currency),
  );
}

@JsonSerializable(createToJson: false)
final class SuggestPriceDto {
  const SuggestPriceDto({required this.currency, required this.net, required this.gross});

  factory SuggestPriceDto.fromJson(Json json) => _$SuggestPriceDtoFromJson(json);

  final String currency;
  final String net;
  final String gross;
}

@JsonSerializable(createToJson: false)
final class SuggestFilterDto {
  const SuggestFilterDto({required this.kind, required this.value, required this.label, required this.count});

  factory SuggestFilterDto.fromJson(Json json) => _$SuggestFilterDtoFromJson(json);

  final String kind;
  final String value;
  final String label;
  final int count;

  SuggestFilter toDomain() => SuggestFilter(
    kind: wireValue(SuggestFilterKind.values, kind, SuggestFilterKind.unknown),
    value: value,
    label: label,
    count: count,
  );
}
