import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/content/domain/site_page.dart';
import 'package:json_annotation/json_annotation.dart';

part 'site_page_dto.g.dart';

/// One row of `GET /store/v1/pages`.
@JsonSerializable(createToJson: false)
final class SitePageLinkDto {
  const SitePageLinkDto({required this.kind, required this.slug, required this.title, required this.updatedAt});

  factory SitePageLinkDto.fromJson(Json json) => _$SitePageLinkDtoFromJson(json);

  final String kind;
  final String slug;
  final String title;
  final String updatedAt;

  SitePageLink toDomain() => SitePageLink(
    kind: wireValue(SitePageKind.values, kind, SitePageKind.unknown),
    slug: slug,
    title: title,
    updatedAt: parseTime(updatedAt),
  );
}

/// `GET /store/v1/pages/{slug}`.
@JsonSerializable(createToJson: false)
final class SitePageDto {
  const SitePageDto({
    required this.slug,
    required this.title,
    required this.bodyMd,
    required this.updatedAt,
    required this.legal,
  });

  factory SitePageDto.fromJson(Json json) => _$SitePageDtoFromJson(json);

  final String slug;
  final String title;
  final String bodyMd;
  final String updatedAt;
  final LegalVersionDto? legal;

  SitePage toDomain() =>
      SitePage(slug: slug, title: title, body: bodyMd, updatedAt: parseTime(updatedAt), legal: legal?.toDomain());
}

@JsonSerializable(createToJson: false)
final class LegalVersionDto {
  const LegalVersionDto({required this.version, required this.effectiveFrom});

  factory LegalVersionDto.fromJson(Json json) => _$LegalVersionDtoFromJson(json);

  final String version;
  final String effectiveFrom;

  LegalVersion toDomain() => LegalVersion(version: version, effectiveFrom: parseTime(effectiveFrom));
}
