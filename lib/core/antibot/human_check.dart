/// Proves that a person is asking, for the six routes that need an `X-Turnstile-Token`.
abstract interface class HumanCheck {
  /// A fresh token. A token works once, even when the request then fails: ask again for every attempt.
  ///
  /// Throws a `HumanCheckFailure` when no token can be had.
  Future<String> token();
}
