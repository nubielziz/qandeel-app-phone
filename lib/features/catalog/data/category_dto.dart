import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/catalog/domain/catalog_category.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';
import 'package:json_annotation/json_annotation.dart';

part 'category_dto.g.dart';

/// `GET /store/v1/categories`.
@JsonSerializable(createToJson: false)
final class CategoriesDto {
  const CategoriesDto({required this.categories});

  factory CategoriesDto.fromJson(Json json) => _$CategoriesDtoFromJson(json);

  final List<CategoryDto> categories;

  List<CatalogCategory> toDomain() => [for (final category in categories) category.toDomain()];
}

@JsonSerializable(createToJson: false)
final class CategoryDto {
  const CategoryDto({
    required this.id,
    required this.slug,
    required this.name,
    required this.type,
    required this.serviceCount,
  });

  factory CategoryDto.fromJson(Json json) => _$CategoryDtoFromJson(json);

  final int id;
  final String slug;
  final String name;
  final String type;
  final int serviceCount;

  CatalogCategory toDomain() => CatalogCategory(
    id: id,
    slug: slug,
    name: name,
    type: wireValue(ServiceType.values, type, ServiceType.unknown),
    serviceCount: serviceCount,
  );
}
