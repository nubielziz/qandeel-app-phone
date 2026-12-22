import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/network/api_client.dart';
import 'package:imei_hub/core/network/query.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/features/checkout/data/checkout_dto.dart';
import 'package:imei_hub/features/checkout/domain/checkout.dart';
import 'package:imei_hub/features/checkout/domain/checkout_repository.dart';

/// `/store/v1/checkout-sessions`. Every call keeps the session: a refusal here refuses only the purchase.
final class ApiCheckoutRepository implements CheckoutRepository {
  const ApiCheckoutRepository(this._api);

  final ApiClient _api;

  @override
  Future<Checkout> create({
    required int serviceId,
    required String email,
    required String country,
    required String? region,
    required String currency,
    required int quantity,
    required Map<String, String> inputs,
    required String humanToken,
  }) async {
    final checkout = await _api.write(
      WriteMethod.post,
      '/store/v1/checkout-sessions',
      decode: object(CheckoutDto.fromJson),
      body: {
        'serviceId': serviceId,
        'email': email,
        'country': country,
        'region': ?region,
        'currency': currency,
        'quantity': quantity,
        if (inputs.isNotEmpty) 'inputs': inputs,
      },
      options: WriteOptions(humanToken: humanToken, endsSession: false),
    );
    return checkout.toDomain();
  }

  @override
  Future<Checkout> read(String token, {RequestCancellation? cancellation}) async {
    final checkout = await _api.get(
      '/store/v1/checkout-sessions/${segment(token)}',
      decode: object(CheckoutDto.fromJson),
      cancellation: cancellation,
      endsSession: false,
    );
    return checkout.toDomain();
  }

  @override
  Future<CheckoutConsent> grantConsents(String token, List<ConsentPurpose> purposes) async {
    final answer = await _api.write(
      WriteMethod.post,
      '/store/v1/checkout-sessions/${segment(token)}/consents',
      decode: object(ConsentAnswerDto.fromJson),
      body: {
        'consents': [
          for (final purpose in purposes) {'purpose': purpose.wire, 'granted': true},
        ],
      },
      options: const WriteOptions(endsSession: false),
    );
    return answer.toDomain();
  }

  @override
  Future<String> pay(
    String token, {
    required String gateway,
    required Uri returnUrl,
    required String idempotencyKey,
  }) async {
    final payment = await _api.write(
      WriteMethod.post,
      '/store/v1/checkout-sessions/${segment(token)}/pay',
      decode: object(GatewayPaymentDto.fromJson),
      body: {'gateway': gateway, 'returnUrl': returnUrl.toString()},
      options: WriteOptions(idempotencyKey: idempotencyKey, endsSession: false),
    );
    return payment.toDomain();
  }

  @override
  Future<String> payFromBalance(String token, {required String idempotencyKey}) async {
    final payment = await _api.write(
      WriteMethod.post,
      '/store/v1/checkout-sessions/${segment(token)}/balance-payment',
      decode: object(BalancePaymentDto.fromJson),
      options: WriteOptions(idempotencyKey: idempotencyKey, endsSession: false),
    );
    return payment.toDomain();
  }
}
