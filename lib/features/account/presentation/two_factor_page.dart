import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/navigation/leaving.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/state/action_state.dart';
import 'package:imei_hub/features/account/application/security_controllers.dart';
import 'package:imei_hub/features/account/presentation/two_factor_form.dart';
import 'package:imei_hub/features/account/presentation/two_factor_on.dart';
import 'package:imei_hub/features/account/presentation/two_factor_set_up.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';

/// Two-step verification of the account: set up with an authenticator app while it is off, turned off with a code while it is on.
///
/// The secret is only in the controller, which ends with this page.
class TwoFactorPage extends ConsumerStatefulWidget {
  const TwoFactorPage({super.key});

  @override
  ConsumerState<TwoFactorPage> createState() => _TwoFactorPageState();
}

class _TwoFactorPageState extends ConsumerState<TwoFactorPage> {
  /// It was turned off here. The page leaves as it is: a new set-up would make a new secret for nothing.
  bool _leaving = false;

  void _leave(String news) {
    _leaving = true;
    NoticeHost.of(context).done(news);
    context.leavePage();
  }

  void _onStep(TwoFactorState? before, TwoFactorState now) {
    if (identical(before?.action, now.action)) return;
    switch (now.action) {
      case ActionDone(value: true):
        Haptics.success();
      case ActionDone():
        _leave('Two-step verification is off');
      // Another device was faster. The page shows how it is now.
      case ActionFailed(:final failure) when failure.code == 'TWOFA_ALREADY_ENABLED':
        NoticeHost.of(context).done(failureText(failure));
      case ActionFailed(:final failure) when failure.code == 'TWOFA_NOT_ENABLED':
        _leave(failureText(failure));
      default:
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(twoFactorProvider, _onStep);
    final TwoFactorState(:setup, :action) = ref.watch(twoFactorProvider);
    final account = ref.watch(accountProvider);
    return PageSwap(
      child: _leaving || (account?.twoFactorEnabled ?? false)
          ? TwoFactorOn(action: action)
          : account == null
          // Signed out: the app takes this page away.
          ? const AppPage(bar: TopBar(TwoFactorForm.title), child: SizedBox.expand())
          : TwoFactorSetUp(account: account, setup: setup, action: action),
    );
  }
}
