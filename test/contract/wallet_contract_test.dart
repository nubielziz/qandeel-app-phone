import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/wallet/data/payment_method_dto.dart';
import 'package:imei_hub/features/wallet/data/statement_dto.dart';
import 'package:imei_hub/features/wallet/data/top_up_dto.dart';
import 'package:imei_hub/features/wallet/data/wallet_dto.dart';

import '../support/contract.dart';

/// Every amount of a method and of a top-up is in the currency of the accounts, so the key that says so is not read.
const _currency = {'currency'};

Object? _topUp(Object? json) => object(TopUpDto.fromJson)(json).toDomain();

void main() {
  checkContract('GET', '/store/v1/me/wallet', (json) => object(RetailWalletDto.fromJson)(json).toDomain());
  checkContract('GET', '/client/wallet', (json) => object(MerchantWalletDto.fromJson)(json).toDomain());

  checkContract(
    'GET',
    '/store/v1/me/wallet/statement',
    (json) => [for (final line in listOf(RetailStatementLineDto.fromJson)(json)) line.toDomain()],
    // `memo` may carry a note of staff and is never shown; nothing needs the ledger's transaction.
    ignored: {'memo', 'transactionId'},
  );
  checkContract(
    'GET',
    '/client/wallet/statement',
    (json) => [for (final line in listOf(MerchantStatementLineDto.fromJson)(json)) line.toDomain()],
    // The portal does not send `orderId`, and nothing needs the ledger's transaction.
    ignored: {'orderId', 'transactionId'},
  );

  for (final route in ['/store/v1/me/wallet/top-up-methods', '/client/payment-methods']) {
    checkContract(
      'GET',
      route,
      (json) => [for (final method in listOf(PaymentMethodDto.fromJson)(json)) method.toDomain()],
      ignored: _currency,
    );
  }

  checkContract(
    'GET',
    '/store/v1/me/wallet/top-ups',
    (json) => [for (final topUp in listOf(TopUpDto.fromJson)(json)) topUp.toDomain()],
    ignored: _currency,
  );
  checkContract('GET', '/store/v1/me/wallet/top-ups/{id}', _topUp, ignored: _currency);
  checkContract('POST', '/store/v1/me/wallet/top-ups', _topUp, ignored: _currency);
  checkContract('POST', '/store/v1/me/wallet/top-ups/{id}/receipt', _topUp, ignored: _currency);
  checkContract('POST', '/store/v1/me/wallet/top-ups/{id}/cancel', _topUp, ignored: _currency);
}
