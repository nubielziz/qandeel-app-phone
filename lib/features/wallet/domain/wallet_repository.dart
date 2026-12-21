import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';

/// The money of the signed-in account.
abstract interface class WalletRepository {
  Future<Wallet> wallet(AccountFamily family, {RequestCancellation? cancellation});
}
