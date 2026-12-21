import 'package:imei_hub/core/format/numbers.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:meta/meta.dart';

/// How a quantity is chosen.
sealed class QuantityMode {
  const QuantityMode();
}

/// One per order: nothing to choose.
final class SingleQuantity extends QuantityMode {
  const SingleQuantity();
}

/// Exactly [value] per order, above one: nothing to choose.
final class ExactQuantity extends QuantityMode {
  const ExactQuantity(this.value);

  final int value;
}

/// Any whole number from [min] to [max].
final class RangeQuantity extends QuantityMode {
  const RangeQuantity(this.min, this.max);

  final int min;
  final int max;
}

/// Only these quantities, ascending.
final class PackQuantity extends QuantityMode {
  const PackQuantity(this.options);

  final List<int> options;
}

/// How many units one order of a service holds: the API's `min`, `max` and `options` (no packs: any number of the range).
@immutable
final class QuantityRule {
  const QuantityRule({required this.min, required this.max, this.options = const []});

  /// The largest quantity the API accepts.
  static const _highest = 100000;

  final int min;
  final int max;
  final List<int> options;

  QuantityMode get mode {
    final packs = options.where((pack) => pack >= 1).toSet().toList()..sort();
    if (packs.length >= 2) return PackQuantity(List.unmodifiable(packs));
    final exact = packs.isNotEmpty ? packs.single : (min >= max ? min : null);
    if (exact == null) return RangeQuantity(min, max);
    return exact > 1 ? ExactQuantity(exact) : const SingleQuantity();
  }

  /// What a request without a quantity orders, and what the control starts with.
  int get defaultQuantity => switch (mode) {
    SingleQuantity() => 1,
    ExactQuantity(:final value) => value,
    RangeQuantity(:final min) => min,
    PackQuantity(:final options) => options.first,
  };

  bool allows(int quantity) =>
      quantity >= 1 &&
      quantity <= _highest &&
      switch (mode) {
        SingleQuantity() => quantity == 1,
        ExactQuantity(:final value) => quantity == value,
        RangeQuantity(:final min, :final max) => quantity >= min && quantity <= max,
        PackQuantity(:final options) => options.contains(quantity),
      };

  /// The quantity a person typed, when the rule accepts it. A rule with one quantity is always that one.
  int? parse(String typed) {
    if (mode is SingleQuantity || mode is ExactQuantity) return defaultQuantity;
    final latin = latinDigits(typed.trim());
    if (!RegExp(r'^\d+$').hasMatch(latin)) return null;
    final quantity = int.tryParse(latin);
    return quantity != null && allows(quantity) ? quantity : null;
  }

  /// Keeps the wanted quantity while the rule allows it, else the default; [changed] asks for a notice.
  ({int quantity, bool changed}) coerce(int? wanted) {
    if (wanted != null && allows(wanted)) return (quantity: wanted, changed: false);
    return (quantity: defaultQuantity, changed: wanted != null);
  }

  /// The rule as a short line.
  String get ruleText => switch (mode) {
    SingleQuantity() => '1 per order',
    ExactQuantity(:final value) => '${formatNumber(value)} per order',
    RangeQuantity(:final min, :final max) => '${formatNumber(min)} to ${formatNumber(max)} per order',
    PackQuantity(:final options) => 'Packs of ${options.map(formatNumber).join(', ')}',
  };

  /// What to say when a quantity is refused, by this check or by the API.
  String get invalidText => switch (mode) {
    SingleQuantity() => 'This service sells 1 per order.',
    ExactQuantity(:final value) => 'This service sells ${formatNumber(value)} per order.',
    RangeQuantity(:final min, :final max) => 'Enter a quantity from ${formatNumber(min)} to ${formatNumber(max)}.',
    PackQuantity(:final options) => 'Choose one of these quantities: ${options.map(formatNumber).join(', ')}.',
  };

  /// The price of the smallest purchase (the "From" price). The checkout works out tax and may differ by a cent.
  Money fromPrice(Money unitPrice) => unitPrice * defaultQuantity;

  @override
  bool operator ==(Object other) =>
      other is QuantityRule &&
      other.min == min &&
      other.max == max &&
      other.options.length == options.length &&
      other.options.indexed.every((pack) => options[pack.$1] == pack.$2);

  @override
  int get hashCode => Object.hash(min, max, Object.hashAll(options));
}
