import 'package:imei_hub/core/files/file_types.dart';
import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/network/api_client.dart';
import 'package:imei_hub/core/network/query.dart';
import 'package:imei_hub/core/network/request_cancellation.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/files/data/stored_file_dto.dart';
import 'package:imei_hub/features/files/domain/file_rules.dart';
import 'package:imei_hub/features/files/domain/files_repository.dart';
import 'package:imei_hub/features/files/domain/stored_file.dart';

final class ApiFilesRepository implements FilesRepository {
  const ApiFilesRepository(this._api);

  final ApiClient _api;

  @override
  Future<StoredFile> upload(
    AccountFamily family,
    UploadFile file, {
    void Function(int sent, int total)? onProgress,
    RequestCancellation? cancellation,
  }) => _api.upload(
    switch (family) {
      AccountFamily.store => '/store/v1/files',
      AccountFamily.client => '/client/files',
    },
    fileToSend(file),
    decode: (json) => object(StoredFileDto.fromJson)(json).toDomain(),
    onProgress: onProgress,
    options: WriteOptions(cancellation: cancellation),
  );

  @override
  Future<DownloadedFile> download(int id, {RequestCancellation? cancellation}) =>
      _api.download('/client/files/${segment(id)}', fallbackName: 'file-$id', cancellation: cancellation);
}
