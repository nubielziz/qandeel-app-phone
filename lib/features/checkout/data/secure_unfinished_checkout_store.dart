import 'dart:convert';

import 'package:imei_hub/core/storage/secure_store.dart';
import 'package:imei_hub/features/checkout/domain/unfinished_checkout.dart';

/// The one record of an unfinished checkout, in the secure store.
final class SecureUnfinishedCheckoutStore implements UnfinishedCheckoutStore {
  SecureUnfinishedCheckoutStore(this._store);

  static const _key = 'checkout.unfinished';

  final SecureStore _store;

  /// The last read or change: they run one after the other, so an older one never ends after a newer one.
  Future<void> _changes = Future.value();

  @override
  Future<UnfinishedCheckout?> read() => _change(_read);

  @override
  Future<void> keep(UnfinishedCheckout checkout) => _change(() => _write(checkout));

  @override
  Future<void> markPaymentStarted(String token) => _change(() async {
    final kept = await _read();
    if (kept == null || kept.token != token) return;
    await _write(kept.withPaymentStarted());
  });

  @override
  Future<UnfinishedCheckout?> forget(String token) => _change(() async {
    final kept = await _read();
    if (kept == null || kept.token != token) return null;
    await _store.delete(_key);
    return kept;
  });

  Future<T> _change<T>(Future<T> Function() change) {
    final done = _changes.then((_) => change());
    _changes = done.then((_) {}, onError: (_) {});
    return done;
  }

  Future<void> _write(UnfinishedCheckout checkout) => _store.write(
    _key,
    jsonEncode({
      'token': checkout.token,
      'slug': checkout.slug,
      'quantity': checkout.quantity,
      'ownerId': checkout.ownerId,
      'paymentStarted': checkout.paymentStarted,
    }),
  );

  Future<UnfinishedCheckout?> _read() async {
    final text = await _store.read(_key);
    if (text == null) return null;
    try {
      return switch (jsonDecode(text)) {
        {
          'token': final String token,
          'slug': final String slug,
          'quantity': final int quantity,
          'ownerId': final int? owner,
          'paymentStarted': final bool started,
        } =>
          UnfinishedCheckout(token: token, slug: slug, quantity: quantity, ownerId: owner, paymentStarted: started),
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }
}
