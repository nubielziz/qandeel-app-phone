import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/files/data/stored_file_dto.dart';

import '../support/contract.dart';

void main() {
  // The app has no use for the hash of a file it just sent.
  for (final path in ['/store/v1/files', '/client/files']) {
    checkContract('POST', path, (json) => object(StoredFileDto.fromJson)(json).toDomain(), ignored: {'sha256'});
  }
}
