import 'package:imei_hub/core/json/json.dart';
import 'package:imei_hub/core/money/decimal_value.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/session/data/account_profile_dto.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';

import '../../../support/contract.dart';

/// The answer of the account route of this family: the contract's example, changed by [changes].
Map<String, Object?> me(AccountFamily family, [Map<String, Object?> changes = const {}]) => {
  ...contractRoute('GET', family.isMerchant ? '/client/auth/me' : '/store/v1/me').example! as Map<String, dynamic>,
  ...changes,
};

/// An account as the domain holds it.
AccountProfile account({
  AccountFamily family = AccountFamily.store,
  String? name,
  String? phone,
  String? country,
  String? address,
  String? currency,
}) => object(AccountProfileDto.fromJson)(
  me(family, {'name': ?name, 'phone': ?phone, 'country': ?country, 'address': ?address, 'currency': currency}),
).toDomain();

ShopCurrency shopCurrency(String code) =>
    ShopCurrency(code: code, name: code, decimals: 2, fxRate: DecimalValue.parse('1'));
