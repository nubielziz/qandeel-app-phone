import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/files/domain/stored_file.dart';

/// The files of the signed-in account.
abstract interface class FilesRepository {
  /// Stores one file for the account.
  Future<StoredFile> upload(
    AccountFamily family,
    UploadFile file, {
    void Function(int sent, int total)? onProgress,
    RequestCancellation? cancellation,
  });

  /// A file of a merchant account: one it sent, or one of its orders. Retail accounts have no such route.
  Future<DownloadedFile> download(int id, {RequestCancellation? cancellation});
}
