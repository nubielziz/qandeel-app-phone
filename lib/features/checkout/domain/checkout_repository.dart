import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/features/checkout/domain/checkout.dart';

/// The retail checkout of the shop. A refusal of these calls never ends the session.
abstract interface class CheckoutRepository {
  /// Opens a checkout. [humanToken] is a new anti-bot token.
  Future<Checkout> create({
    required int serviceId,
    required String email,
    required String country,
    required String? region,
    required String currency,
    required int quantity,
    required Map<String, String> inputs,
    required String humanToken,
  });

  Future<Checkout> read(String token, {RequestCancellation? cancellation});

  /// Records that the buyer agrees to [purposes].
  Future<CheckoutConsent> grantConsents(String token, List<ConsentPurpose> purposes);

  /// Starts a payment at a gateway and returns the address of its payment page.
  Future<String> pay(String token, {required String gateway, required Uri returnUrl, required String idempotencyKey});

  /// Pays from the store balance and returns the tracking token of the order.
  Future<String> payFromBalance(String token, {required String idempotencyKey});
}
