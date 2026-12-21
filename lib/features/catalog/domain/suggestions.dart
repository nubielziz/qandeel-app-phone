import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/catalog/domain/delivery.dart';
import 'package:imei_hub/features/catalog/domain/search_result.dart';
import 'package:imei_hub/features/catalog/domain/search_text.dart';
import 'package:imei_hub/features/catalog/domain/service.dart';
import 'package:imei_hub/features/shop/domain/service_type.dart';

part 'suggestions.freezed.dart';

/// A run of a title, matched by the typed words or not.
typedef TitlePart = ({String text, bool marked});

/// [title] cut by the API's [highlight]. Only `<mark>` is read as a mark, everything else stays text; a highlight that
/// does not spell the title gives the plain title.
List<TitlePart> titleParts(String title, String highlight) {
  final parts = <TitlePart>[];
  var marked = false;
  highlight.splitMapJoin(
    RegExp('</?mark>', caseSensitive: false),
    onMatch: (tag) {
      marked = !tag[0]!.startsWith('</');
      return '';
    },
    onNonMatch: (piece) {
      if (piece.isEmpty) return '';
      final text = decodeEntities(piece);
      if (parts.lastOrNull case final last? when last.marked == marked) {
        parts.last = (text: last.text + text, marked: marked);
      } else {
        parts.add((text: text, marked: marked));
      }
      return '';
    },
  );
  if (parts.map((part) => part.text).join() == title) return parts;
  return [if (title.isNotEmpty) (text: title, marked: false)];
}

/// A text as the API reads it, to know an answer again: case and runs of spaces do not count, a trailing space does,
/// because `samsung ` asks for the next word.
String suggestKey(String text) {
  final key = text.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trimLeft();
  return key.length > 100 ? key.substring(0, 100) : key;
}

/// The grey text to draw after [value]: what is left of the [ghost] that was answered for [answerFor]. It shortens while
/// the person types along with it, and is empty as soon as they type something else.
String ghostFor({required String answerFor, required String? ghost, required String value}) {
  if (ghost == null || value.trim().isEmpty || !value.startsWith(answerFor)) return '';
  final typed = value.substring(answerFor.length);
  return ghost.toLowerCase().startsWith(typed.toLowerCase()) ? ghost.substring(typed.length) : '';
}

/// A service offered while typing.
@freezed
abstract class SuggestedService with _$SuggestedService {
  const factory SuggestedService({
    required int id,
    required String slug,
    required String title,
    required List<TitlePart> titleParts,
    required String brand,
    required String network,
    required ServiceType type,
    required ServiceCategory category,
    required String? picturePath,
    required ServiceAvailability availability,
    required Money net,

    /// The public price, as the cards show it.
    required Money gross,
  }) = _SuggestedService;
}

enum SuggestFilterKind implements WireEnum {
  brand('brand'),
  network('network'),
  country('country'),
  category('category'),
  unknown('');

  const SuggestFilterKind(this.wire);

  @override
  final String wire;
}

/// A ready filter the typed words stand for.
@freezed
abstract class SuggestFilter with _$SuggestFilter {
  const factory SuggestFilter({
    required SuggestFilterKind kind,

    /// What the list is filtered by: a name, a country code or a category id.
    required String value,

    /// What to show, like `Brand: Samsung`.
    required String label,
    required int count,
  }) = _SuggestFilter;
}

/// The API's answer for one typed text.
@freezed
abstract class SuggestAnswer with _$SuggestAnswer {
  const factory SuggestAnswer({
    required SearchEngine engine,

    /// What completes the text, or null.
    required String? ghost,
    required List<String> completions,
    required List<SuggestedService> services,
    required List<SuggestFilter> filters,
    required String? didYouMean,

    /// Sent for the empty text only.
    required List<String> popular,
  }) = _SuggestAnswer;
}
