import 'package:meta/meta.dart';

/// A checkout this device opened and has not seen end. [token] is a credential: it lives in the secure store only.
@immutable
final class UnfinishedCheckout {
  const UnfinishedCheckout({
    required this.token,
    required this.slug,
    required this.quantity,
    required this.ownerId,
    this.paymentStarted = false,
  });

  final String token;

  /// The service, so that the person can start again.
  final String slug;
  final int quantity;

  /// The account that opened it, or null for a guest.
  final int? ownerId;

  /// A payment page was handed out: the money can still arrive after the price lock ends.
  final bool paymentStarted;

  UnfinishedCheckout withPaymentStarted() =>
      UnfinishedCheckout(token: token, slug: slug, quantity: quantity, ownerId: ownerId, paymentStarted: true);

  @override
  bool operator ==(Object other) =>
      other is UnfinishedCheckout &&
      other.token == token &&
      other.slug == slug &&
      other.quantity == quantity &&
      other.ownerId == ownerId &&
      other.paymentStarted == paymentStarted;

  @override
  int get hashCode => Object.hash(token, slug, quantity, ownerId, paymentStarted);
}

/// Keeps the one unfinished checkout of this device. Reads and changes happen in the order they were asked for.
abstract interface class UnfinishedCheckoutStore {
  Future<UnfinishedCheckout?> read();

  /// Replaces whatever is kept.
  Future<void> keep(UnfinishedCheckout checkout);

  /// Sets [UnfinishedCheckout.paymentStarted] if the record is still the one of [token].
  Future<void> markPaymentStarted(String token);

  /// Forgets the record if it is still the one of [token], and returns what was forgotten.
  Future<UnfinishedCheckout?> forget(String token);
}
