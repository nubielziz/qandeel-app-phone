import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/features/account/domain/api_key.dart';
import 'package:imei_hub/features/account/domain/data_request.dart';
import 'package:imei_hub/features/account/domain/security.dart';
import 'package:imei_hub/features/account/domain/telegram.dart';

/// The settings of the signed-in account that are not part of its profile.
abstract interface class AccountRepository {
  /// Ends the account's other sessions; this one stays.
  Future<void> changePassword({required String current, required String next});

  /// A new secret. Two-step sign-in stays off until [enableTwoFactor] confirms it.
  Future<TwoFactorSetup> setupTwoFactor();
  Future<void> enableTwoFactor(String code);
  Future<void> disableTwoFactor(String code);

  Future<TelegramStatus> telegramStatus({RequestCancellation? cancellation});

  /// A new one-time link; the earlier ones stop working.
  Future<TelegramLink> createTelegramLink();
  Future<void> removeTelegramLink();

  /// Merchant accounts only.
  Future<Page<ApiKey>> apiKeys({required int start, required int limit, RequestCancellation? cancellation});

  Future<DataRequest> requestDataExport();

  /// Retail accounts only.
  Future<DataRequest> requestErasure();
}
