import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/core/session/account_scope.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/account/data/api_account_repository.dart';
import 'package:imei_hub/features/account/domain/account_repository.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/account_profile.dart';

final accountRepositoryProvider = Provider.family<AccountRepository, AccountFamily>(
  (ref, family) => ApiAccountRepository(ref.watch(apiClientProvider), family),
);

/// The signed-in account and the repository of its family, for an action that starts now. Without an account the action is
/// cancelled and nothing is sent.
(AccountProfile, AccountRepository) accountCall(Ref ref) {
  final account = ref.read(accountProvider);
  if (account == null) throw const CancelledFailure();
  return (account, ref.read(accountRepositoryProvider(account.family)));
}

/// Reads the account again after a call it made, also when the screen that asked is closed by now. Nothing happens when it
/// is not signed in any more: the read would end a sign-in that waits for its next step.
final accountReloadProvider = Provider<Future<void> Function(AccountScope)>(
  (ref) => (scope) async {
    if (ref.read(accountScopeOrNullProvider) != scope) return;
    await ref.read(sessionControllerProvider.notifier).reloadAccount();
  },
);

/// An action of the signed-in account: its result is forgotten, and a late answer dropped, when the account changes.
abstract class AccountActionNotifier<T> extends ActionNotifier<T> {
  @override
  ActionState<T> build() {
    ref.watch(accountScopeOrNullProvider);
    return super.build();
  }
}
