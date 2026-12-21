import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/session/data/account_profile_dto.dart';

import '../support/contract.dart';

void main() {
  for (final (method, path) in [
    ('GET', '/client/auth/me'),
    ('GET', '/store/v1/me'),
    ('PATCH', '/store/v1/me'),
    ('PATCH', '/client/profile'),
  ]) {
    checkContract(method, path, (json) => object(AccountProfileDto.fromJson)(json).toDomain());
  }
}
