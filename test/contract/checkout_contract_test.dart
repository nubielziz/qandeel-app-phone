import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/checkout/data/checkout_dto.dart';

import '../support/contract.dart';

void main() {
  // Nothing shows when a checkout was opened.
  const unshown = {'createdAt'};
  Object decode(Object? json) => object(CheckoutDto.fromJson)(json).toDomain();
  checkContract('POST', '/store/v1/checkout-sessions', decode, ignored: unshown);
  checkContract('GET', '/store/v1/checkout-sessions/{token}', decode, ignored: unshown);

  checkContract(
    'POST',
    '/store/v1/checkout-sessions/{token}/consents',
    (json) => object(ConsentAnswerDto.fromJson)(json).toDomain(),
    // The records are the proof the shop keeps; the app shows only the state.
    ignored: {
      'records',
      'records.purpose',
      'records.granted',
      'records.document',
      'records.document.type',
      'records.document.version',
      'records.recordedAt',
    },
  );

  checkContract(
    'POST',
    '/store/v1/checkout-sessions/{token}/pay',
    (json) => object(GatewayPaymentDto.fromJson)(json).toDomain(),
    // Only the payment page is opened; the checkout itself is read for where the payment stands.
    ignored: {
      'payment',
      'payment.id',
      'payment.reference',
      'payment.status',
      'payment.method',
      'payment.currency',
      'payment.amount',
      'gateway',
      'gateway.code',
      'gateway.name',
      'gateway.supports3ds',
    },
  );

  checkContract(
    'POST',
    '/store/v1/checkout-sessions/{token}/balance-payment',
    (json) => object(BalancePaymentDto.fromJson)(json).toDomain(),
    // The order's token opens the order, and the wallet is read again from its own route.
    ignored: {
      'payment',
      'payment.id',
      'payment.reference',
      'payment.status',
      'payment.method',
      'payment.currency',
      'payment.amount',
      'payment.amountUsd',
      'order.id',
      'wallet',
      'wallet.balance',
      'wallet.available',
    },
  );
}
