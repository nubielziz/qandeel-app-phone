import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/features/catalog/data/service_dto.dart';
import 'package:imei_hub/features/catalog/domain/search_result.dart';
import 'package:imei_hub/features/catalog/domain/search_text.dart';
import 'package:json_annotation/json_annotation.dart';

part 'search_dto.g.dart';

/// `GET /store/v1/search`.
@JsonSerializable(createToJson: false)
final class SearchDto {
  const SearchDto({
    required this.q,
    required this.engine,
    required this.total,
    required this.truncated,
    required this.page,
    required this.perPage,
    required this.hits,
    required this.facets,
    required this.didYouMean,
    required this.intent,
  });

  /// The route serves no page after this one.
  static const _lastPage = 50;

  factory SearchDto.fromJson(Json json) => _$SearchDtoFromJson(json);

  final String q;
  final String engine;
  final int total;
  final bool truncated;
  final int page;
  final int perPage;
  final List<ServiceDto> hits;
  final SearchFacetsDto? facets;
  final String? didYouMean;
  final String? intent;

  SearchPage toDomain() {
    final answeredBy = wireValue(SearchEngine.values, engine, SearchEngine.unknown);
    final correction = didYouMean?.trim() ?? '';
    final counted = answeredBy == SearchEngine.typesense ? facets : null;
    return (
      page: Page(
        items: [for (final hit in hits) hit.toDomain()],
        total: total,
        // A page can hold fewer hits than were asked for, so the next one is not after the last hit.
        nextStart: page >= _lastPage ? total : page * perPage,
      ),
      info: SearchInfo(
        engine: answeredBy,
        didYouMean: correction.isEmpty ? null : correction,
        truncated: truncated,
        imei: intent == 'imei' ? imeiFromQuery(q) : null,
        categoryMatches: counted == null ? null : {for (final facet in counted.category) facet.id: facet.count},
      ),
    );
  }
}

@JsonSerializable(createToJson: false)
final class SearchFacetsDto {
  const SearchFacetsDto({required this.category});

  factory SearchFacetsDto.fromJson(Json json) => _$SearchFacetsDtoFromJson(json);

  final List<CategoryMatchesDto> category;
}

@JsonSerializable(createToJson: false)
final class CategoryMatchesDto {
  const CategoryMatchesDto({required this.id, required this.count});

  factory CategoryMatchesDto.fromJson(Json json) => _$CategoryMatchesDtoFromJson(json);

  final int id;
  final int count;
}
