/// A decoded JSON object.
typedef Json = Map<String, dynamic>;

/// Reads an object answer: `decode: (json) => object(OrderDto.fromJson)(json).toDomain()`. The conversion belongs inside the
/// decoder: a wrong time or amount in the answer becomes a failure only there.
T Function(Object? json) object<T>(T Function(Json json) fromJson) =>
    (json) => fromJson(json! as Json);

/// Reads an array answer that is not a paged list.
List<T> Function(Object? json) listOf<T>(T Function(Json json) fromJson) =>
    (json) => [for (final item in json! as List<dynamic>) fromJson(item as Json)];

/// For a DTO that is a part of a bigger object without an object of its own, like the list row inside a detail answer:
/// `@JsonKey(readValue: sameObject)` decodes the field from the whole object.
Object? sameObject(Map<dynamic, dynamic> json, String key) => json;

/// An enum whose values have the API's own word. Declare an `unknown` value as the fallback: the API may add words, and an
/// old app must not break on them.
abstract interface class WireEnum implements Enum {
  /// The word the API sends.
  String get wire;
}

/// The value whose word is [raw], else [fallback].
T wireValue<T extends WireEnum>(List<T> values, String? raw, T fallback) {
  for (final value in values) {
    if (value.wire == raw) return value;
  }
  return fallback;
}

/// Like [wireValue] for a key that may be `null`: `null` stays `null`.
T? wireValueOrNull<T extends WireEnum>(List<T> values, String? raw, T fallback) =>
    raw == null ? null : wireValue(values, raw, fallback);

/// An ISO-8601 time of the API, in UTC.
DateTime parseTime(String text) => DateTime.parse(text).toUtc();

DateTime? parseTimeOrNull(String? text) => text == null || text.isEmpty ? null : parseTime(text);
