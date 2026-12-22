import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/network/api_client.dart';
import 'package:imei_hub/core/network/session_cookies.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/session/data/account_profile_dto.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';
import 'package:imei_hub/features/session/domain/profile_changes.dart';
import 'package:imei_hub/features/session/domain/session_repository.dart';

final class ApiSessionRepository implements SessionRepository {
  const ApiSessionRepository(this._api, this._cookies);

  static const _signedOutCodes = {
    ApiCodes.unauthorized,
    ApiCodes.accountSuspended,
    ApiCodes.ipNotAllowed,
    // A cookie of the other family, left over from an older sign-in.
    ApiCodes.rankNotAllowed,
  };

  final ApiClient _api;
  final SessionCookies _cookies;

  @override
  Future<AccountProfile?> currentAccount() async {
    final family = await _cookies.family();
    if (family == null) return null;
    final session = await _cookies.csrfToken();
    try {
      final dto = await _api.get(
        family == AccountFamily.client ? '/client/auth/me' : '/store/v1/me',
        decode: object(AccountProfileDto.fromJson),
        endsSession: false,
      );
      return dto.toDomain();
    } on ApiFailure catch (failure) {
      if (!failure.isUnauthorized && !_signedOutCodes.contains(failure.code)) rethrow;
      // An answer to an old read must not take the cookies of a sign-in that happened meanwhile.
      if (session == await _cookies.csrfToken()) await forget();
      return null;
    }
  }

  @override
  Future<AccountProfile> updateProfile(AccountFamily family, ProfileChanges changes) async {
    final dto = await _api.write(
      WriteMethod.patch,
      family.isMerchant ? '/client/profile' : '/store/v1/me',
      decode: object(AccountProfileDto.fromJson),
      body: {
        'name': ?changes.name,
        'phone': ?changes.phone,
        'country': ?changes.country,
        'currency': ?changes.currency,
        'marketingOptIn': ?changes.marketingOptIn,
        'company': ?changes.company,
        'address': ?changes.address,
        'taxId': ?changes.taxId,
      },
    );
    return dto.toDomain();
  }

  @override
  Future<void> signOut() async {
    try {
      await _api.run(WriteMethod.post, '/client/auth/logout', options: const WriteOptions(endsSession: false));
    } on Failure {
      // The person is signed out on this device whatever the server says; its session ends by itself.
    } finally {
      await forget();
    }
  }

  @override
  Future<void> forget() => _cookies.clearSession();
}
