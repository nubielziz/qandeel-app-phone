import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// An action for whoever is signed in, or for nobody: its result is forgotten, and a late answer dropped, when that changes.
abstract class AccountActionNotifier<T> extends ActionNotifier<T> {
  @override
  ActionState<T> build() {
    ref.watch(accountScopeOrNullProvider);
    return super.build();
  }
}
