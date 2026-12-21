import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/validation/quantity_rule.dart';

/// What one quantity costs, about: the checkout works out tax and may differ by a cent.
typedef Estimate = ({int quantity, Money amount});

/// What stands under a price for one unit: the only quantity there is, or the smallest purchase and each pack.
typedef PriceNotes = ({Estimate? exact, Money? from, List<Estimate> packs});

/// The notes under the price [unit] of a service. Null for one sold one per order: the price is the whole price.
PriceNotes? priceNotes(Money unit, QuantityRule rule) {
  final from = rule.defaultQuantity > 1 ? rule.fromPrice(unit) : null;
  return switch (rule.mode) {
    SingleQuantity() => null,
    ExactQuantity(:final value) => (exact: (quantity: value, amount: unit * value), from: null, packs: const []),
    RangeQuantity() => (exact: null, from: from, packs: const []),
    PackQuantity(:final options) => (
      exact: null,
      from: from,
      packs: [for (final pack in options) (quantity: pack, amount: unit * pack)],
    ),
  };
}
