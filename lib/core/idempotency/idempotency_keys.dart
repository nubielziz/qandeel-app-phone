import 'dart:convert';
import 'dart:math';

import 'package:imei_hub/core/error/failure.dart';

/// A fresh key: a random UUID (version 4).
String newIdempotencyKey([Random? random]) {
  final source = random ?? Random.secure();
  final bytes = List<int>.generate(16, (_) => source.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = [for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0')].join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
      '${hex.substring(16, 20)}-${hex.substring(20)}';
}

/// The `Idempotency-Key` of one form or flow, so a double tap or a retry never pays or orders twice.
///
/// The same body keeps its key; another body takes a new one. The key is forgotten after a success and after
/// `IDEMPOTENCY_KEY_REUSED`, and kept after every other failure: the first request may have arrived, and then the retry must
/// replay it. Paying by gateway and paying by balance need two separate instances.
final class IdempotencyKeys {
  IdempotencyKeys({this._make = newIdempotencyKey});

  final String Function() _make;
  String? _signature;
  String? _key;

  /// The key for a request with this [body] (JSON values only; `null` for a call without a body).
  String keyFor(Object? body) {
    final signature = jsonEncode(body);
    if (_key == null || _signature != signature) {
      _signature = signature;
      _key = _make();
    }
    return _key!;
  }

  void reset() {
    _signature = null;
    _key = null;
  }

  /// Sends [request] with the key of [body] and applies the rules above.
  Future<T> guard<T>(Object? body, Future<T> Function(String key) request) async {
    try {
      final result = await request(keyFor(body));
      reset();
      return result;
    } on ApiFailure catch (failure) {
      if (failure.code == ApiCodes.idempotencyKeyReused) reset();
      rethrow;
    }
  }
}
