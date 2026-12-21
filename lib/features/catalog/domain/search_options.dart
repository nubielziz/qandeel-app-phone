import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/features/catalog/domain/catalog_query.dart';
import 'package:imei_hub/features/catalog/domain/search_text.dart';
import 'package:imei_hub/features/catalog/domain/suggestions.dart';

part 'search_options.freezed.dart';

/// What the search box offers: for a typed text its completions, services and filters, for an empty box the recent and the
/// popular searches.
@freezed
abstract class SearchOptions with _$SearchOptions {
  const factory SearchOptions({
    @Default('') String ghost,
    @Default(<String>[]) List<String> completions,

    /// The corrected text, only when it says something the completions do not.
    String? didYouMean,
    @Default(<SuggestedService>[]) List<SuggestedService> services,
    @Default(<SuggestFilter>[]) List<SuggestFilter> filters,
    @Default(<String>[]) List<String> recent,
    @Default(<String>[]) List<String> popular,
  }) = _SearchOptions;
}

/// The rows a phone has room for.
const _phrases = 3;
const _services = 4;
const _filters = 2;
const _popular = 8;

/// The options under [value]. [answer] may still be the one for an earlier text, [answerFor].
SearchOptions searchOptions({
  required String value,
  SuggestAnswer? answer,
  String answerFor = '',
  List<String> recent = const [],
}) {
  final typed = normaliseQuery(value);
  if (typed.isEmpty) {
    final shown = {for (final text in recent) normaliseQuery(text)};
    return SearchOptions(
      recent: recent,
      popular: [
        if (answer != null && normaliseQuery(answerFor).isEmpty)
          ...answer.popular.where((text) => !shown.contains(normaliseQuery(text))).take(_popular),
      ],
    );
  }
  // The API runs no search for an IMEI.
  if (imeiFromQuery(value) != null) return const SearchOptions();

  final ghost = ghostFor(answerFor: answerFor, ghost: answer?.ghost, value: value);
  final phrases = <String>[];
  final taken = {typed};
  void offer(String text) {
    final phrase = normaliseQuery(text);
    if (phrase.isNotEmpty && taken.add(phrase)) phrases.add(phrase);
  }

  if (ghost.isNotEmpty) offer(value + ghost);
  answer?.completions.forEach(offer);
  final completions = phrases.length;
  final correction = normaliseQuery(answer?.didYouMean ?? '');
  // Neither the text itself nor the start of a phrase that is offered already.
  if (correction.isNotEmpty && !taken.any((phrase) => phrase.startsWith(correction))) offer(correction);
  final shown = phrases.take(_phrases).toList();

  return SearchOptions(
    ghost: ghost,
    completions: shown.take(completions).toList(),
    didYouMean: shown.length > completions ? shown.last : null,
    services: [...?answer?.services.take(_services)],
    filters: [...?answer?.filters.take(_filters)],
  );
}

/// The list a filter chip leads to: its filter, with the typed words the chip does not stand for.
CatalogQuery queryForFilter(String value, SuggestFilter filter) {
  final name = filter.label.replaceFirst(RegExp(r'^[^:]{1,20}:\s*'), '').trim();
  final covered = normaliseQuery(name).split(' ');
  final rest = value
      .trim()
      .split(RegExp(r'\s+'))
      .where((word) => !covered.any((label) => label.startsWith(word.toLowerCase())))
      .join(' ');
  // The label carries the capitals of a name when it spells the value.
  final label = filter.label.trim();
  final term = label.toLowerCase() == filter.value.trim().toLowerCase() ? label : filter.value;
  return switch (filter.kind) {
    SuggestFilterKind.brand => CatalogQuery(search: rest, brands: [term]),
    SuggestFilterKind.network => CatalogQuery(search: rest, networks: [term]),
    SuggestFilterKind.country => CatalogQuery(search: rest, countries: [filter.value]),
    SuggestFilterKind.category => CatalogQuery(
      search: rest,
      categories: [(id: int.tryParse(filter.value), name: name)],
    ),
    SuggestFilterKind.unknown => CatalogQuery(search: value),
  };
}

/// A completion as it is drawn: the part that was typed and the rest, which is the whole phrase for a typo match.
({String typed, String rest}) completionParts(String phrase, String value) {
  final typed = normaliseQuery(value);
  return typed.isNotEmpty && phrase.startsWith(typed)
      ? (typed: typed, rest: phrase.substring(typed.length))
      : (typed: '', rest: phrase);
}
