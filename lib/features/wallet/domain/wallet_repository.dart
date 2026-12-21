import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/paging/page.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/wallet/domain/payment_method.dart';
import 'package:imei_hub/features/wallet/domain/statement.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';

abstract interface class WalletRepository {
  /// The balance of the signed-in account of this [family].
  Future<Wallet> wallet(AccountFamily family, {RequestCancellation? cancellation});

  /// Statement lines, newest first. Only a retail statement takes a [range].
  Future<Page<StatementLine>> statement(
    AccountFamily family, {
    required int start,
    required int limit,
    required StatementRange range,
    RequestCancellation? cancellation,
  });

  /// The whole merchant statement as a CSV file.
  Future<DownloadedFile> statementCsv();

  /// The ways an account of this [family] can pay money in.
  Future<List<PaymentMethod>> paymentMethods(AccountFamily family, {RequestCancellation? cancellation});
}
