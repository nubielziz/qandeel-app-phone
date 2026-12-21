import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/features/auth/data/auth_dto.dart';

import '../support/contract.dart';

void main() {
  // Only the step is read: who signed in is read from the account afterwards.
  checkContract(
    'POST',
    '/client/auth/sign-in',
    (json) => object(SignInStepDto.fromJson)(json).toDomain(),
    ignored: {'kind', 'rank', 'rank.id', 'rank.name', 'rank.kind'},
  );
  checkContract('POST', '/client/auth/password/change', (json) => object(SignInStepDto.fromJson)(json).toDomain());
  // The answer also carries the whole account, which the session reads from its own route.
  checkContract(
    'POST',
    '/store/v1/auth/verify',
    (json) => object(LinkExchangeDto.fromJson)(json).toDomain(),
    ignored: {
      'id',
      'name',
      'email',
      'status',
      'rank',
      'rank.id',
      'rank.name',
      'rank.kind',
      'rank.discountPercent',
      'hasPassword',
      'mustChangePassword',
      'twofaEnabled',
      'currency',
      'marketingOptIn',
      'company',
      'username',
      'phone',
      'country',
      'address',
      'taxId',
      'emailVerifiedAt',
      'createdAt',
    },
  );
}
