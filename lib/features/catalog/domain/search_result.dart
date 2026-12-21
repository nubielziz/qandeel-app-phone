import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';

part 'search_result.freezed.dart';

/// What answered a search. The fallback is the database, which counts nothing and corrects nothing.
enum SearchEngine implements WireEnum {
  typesense('typesense'),
  fallback('fallback'),
  unknown('');

  const SearchEngine(this.wire);

  @override
  final String wire;
}

/// What only a text search has.
@freezed
abstract class SearchInfo with _$SearchInfo {
  const factory SearchInfo({
    required SearchEngine engine,
    required String? didYouMean,

    /// A price sort or a price bound ran over the best thousand matches only.
    required bool truncated,

    /// The IMEI typed as the search text, or null.
    required String? imei,

    /// The matches of each category id, or null when the engine gave no numbers.
    required Map<int, int>? categoryMatches,
  }) = _SearchInfo;
}

/// One page of a text search.
typedef SearchPage = ({Page<Service> page, SearchInfo info});
