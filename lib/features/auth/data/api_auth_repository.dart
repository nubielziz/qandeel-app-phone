import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/network/api_client.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/features/auth/data/auth_dto.dart';
import 'package:imei_hub/features/auth/domain/auth_repository.dart';
import 'package:imei_hub/features/auth/domain/link_exchange.dart';
import 'package:imei_hub/features/auth/domain/person_details.dart';
import 'package:imei_hub/features/auth/domain/sign_in.dart';

final class ApiAuthRepository implements AuthRepository {
  const ApiAuthRepository(this._api);

  final ApiClient _api;

  /// A call of a visitor: a refusal is about that call only and ends no session.
  static WriteOptions _visitor({String? humanToken, RequestCancellation? cancellation}) =>
      WriteOptions(humanToken: humanToken, cancellation: cancellation, endsSession: false);

  @override
  Future<SignInNext> signIn({required String email, required String password, required String humanToken}) async {
    try {
      final dto = await _api.write(
        WriteMethod.post,
        '/client/auth/sign-in',
        decode: object(SignInStepDto.fromJson),
        body: {'email': email, 'password': password},
        options: _visitor(humanToken: humanToken),
      );
      return dto.toDomain();
    } on ApiFailure catch (failure) {
      if (!failure.isUnauthorized) rethrow;
      throw ApiFailure(status: failure.status, code: wrongCredentialsCode, requestId: failure.requestId);
    }
  }

  @override
  Future<void> submitCode(String code, {required RequestCancellation cancellation}) async {
    try {
      await _api.run(
        WriteMethod.post,
        '/client/auth/2fa',
        body: {'code': code},
        options: WriteOptions(cancellation: cancellation),
      );
    } on ApiFailure catch (failure) {
      if (failure.status != 422 || failure.field('code') == null) rethrow;
      throw ApiFailure(
        status: failure.status,
        code: failure.code,
        requestId: failure.requestId,
        fields: const [FieldFailure(field: 'code', code: 'wrong_code')],
      );
    }
  }

  @override
  Future<SignInNext> changeTemporaryPassword(String password, {required RequestCancellation cancellation}) async {
    final dto = await _api.write(
      WriteMethod.post,
      '/client/auth/password/change',
      decode: object(SignInStepDto.fromJson),
      body: {'password': password},
      options: WriteOptions(cancellation: cancellation),
    );
    final next = dto.toDomain();
    // The password was just changed: asking for it again is no step of this answer.
    return next == SignInNext.password ? SignInNext.unknown : next;
  }

  @override
  Future<void> requestSignInLink(String email, {required String humanToken}) => _api.run(
    WriteMethod.post,
    '/store/v1/auth/magic-link',
    body: {'email': email},
    options: _visitor(humanToken: humanToken),
  );

  @override
  Future<void> requestPasswordLink(String email, {required String humanToken}) => _api.run(
    WriteMethod.post,
    '/client/auth/password/forgot',
    body: {'email': email},
    options: _visitor(humanToken: humanToken),
  );

  @override
  Future<void> signUp(
    PersonDetails details, {
    required String email,
    required String password,
    required String humanToken,
  }) async {
    try {
      await _api.run(
        WriteMethod.post,
        '/store/v1/auth/sign-up',
        body: {'email': email, 'password': password, ..._details(details)},
        options: _visitor(humanToken: humanToken),
      );
    } on ApiFailure catch (failure) {
      throw inFormWords(failure);
    }
  }

  @override
  Future<LinkExchange> exchangeSignInLink(
    String token, {
    required bool claimGuestOrders,
    required RequestCancellation cancellation,
  }) async {
    final dto = await _api.write(
      WriteMethod.post,
      '/store/v1/auth/verify',
      decode: object(LinkExchangeDto.fromJson),
      body: {'token': token, 'claimGuestOrders': claimGuestOrders},
      options: _visitor(cancellation: cancellation),
    );
    return dto.toDomain();
  }

  @override
  Future<void> finishSignUp(
    PersonDetails details, {
    required String password,
    required RequestCancellation cancellation,
  }) async {
    try {
      await _api.run(
        WriteMethod.post,
        '/store/v1/auth/sign-up/finish',
        body: {..._details(details), 'password': password},
        options: WriteOptions(cancellation: cancellation),
      );
    } on ApiFailure catch (failure) {
      throw inFormWords(failure);
    }
  }

  @override
  Future<void> setPassword(String token, String password) => _api.run(
    WriteMethod.post,
    '/client/auth/password/reset',
    body: {'token': token, 'password': password},
    options: _visitor(),
  );

  @override
  Future<void> verifyEmail(String token) =>
      _api.run(WriteMethod.post, '/client/auth/verify-email', body: {'token': token}, options: _visitor());

  @override
  Future<void> resendVerification({required RequestCancellation cancellation}) =>
      _api.run(WriteMethod.post, '/client/auth/verify-email/resend', options: WriteOptions(cancellation: cancellation));

  static Json _details(PersonDetails details) => {
    'firstName': details.firstName,
    'lastName': details.lastName,
    'country': details.country,
    'phone': details.phone,
  };
}
