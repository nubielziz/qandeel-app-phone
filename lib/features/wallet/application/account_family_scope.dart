import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/session/account_scope.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

const _otherFamily = ApiFailure(status: 403, code: ApiCodes.rankNotAllowed);

/// What exists only for one account family answers the other with a clear failure, and sends no request.
extension FamilyScope on Ref {
  /// `watchAccountScope` for a provider of one [family]. Call it in `source()`.
  AccountScope watchFamily(AccountFamily family) {
    final scope = watchAccountScope();
    return scope.family == family ? scope : throw _otherFamily;
  }

  /// The same check for an action.
  void requireFamily(AccountFamily family) {
    final scope = read(accountScopeOrNullProvider);
    if (scope == null) throw const ApiFailure(status: 401, code: ApiCodes.unauthorized);
    if (scope.family != family) throw _otherFamily;
  }
}
