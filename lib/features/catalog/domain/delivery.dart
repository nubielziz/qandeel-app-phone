import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/validation/quantity_rule.dart';

part 'delivery.freezed.dart';

/// Whether a service is delivered at once. Both kinds can be ordered; the stock itself is never told.
enum ServiceAvailability implements WireEnum {
  inStock('in_stock'),
  onRequest('on_request'),
  unknown('');

  const ServiceAvailability(this.wire);

  @override
  final String wire;
}

/// How long the delivery of a service usually takes.
@freezed
abstract class Delivery with _$Delivery {
  const factory Delivery({
    required int minutes,

    /// The staff's own words: they replace the minutes. Often empty.
    required String note,
  }) = _Delivery;

  const Delivery._();

  /// "90 min" as "1 hr 30 min", or the staff's words. Empty when nothing is known.
  String get time => note.isNotEmpty || minutes <= 0 ? note : formatMinutes(minutes);

  /// [time] as a sentence of its own.
  String get line => note.isNotEmpty || minutes <= 0 ? note : 'Delivered within ${formatMinutes(minutes)}';

  /// The line below the quantity box of a service with units in stock; null when it does not apply. Only a quantity that can be
  /// chosen may be larger than the stock.
  String? stockHint(ServiceAvailability availability, QuantityRule quantity) {
    final choice = quantity.mode is RangeQuantity || quantity.mode is PackQuantity;
    if (availability != ServiceAvailability.inStock || !choice || time.isEmpty) return null;
    return note.isEmpty
        ? 'Instant delivery while stock lasts, otherwise within $time'
        : 'Instant delivery while stock lasts. Otherwise: $note';
  }
}
