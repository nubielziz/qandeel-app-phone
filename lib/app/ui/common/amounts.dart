import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/device/phone_settings.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/motion/rolling_text.dart';
import 'package:imei_hub/core/format/money_format.dart';
import 'package:imei_hub/core/lifecycle/app_activity.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';

/// An amount with as many decimals as the shop gives its currency, and a minus as wide as a digit. With [signed] a plus stands
/// before one that came in.
String moneyText(WidgetRef ref, Money amount, {bool signed = false}) {
  final currencies = ref.watch(shopConfigProvider).value?.currencies ?? const [];
  final known = currencies.where((currency) => currency.code == amount.currency).firstOrNull;
  final text = formatMoney(amount, decimals: known?.decimals).replaceFirst('-', '\u2212');
  return signed && amount.isPositive ? '+$text' : text;
}

/// Whether a hidden balance is shown for the moment. The next time the app comes back, or another account does, it is hidden again.
final class BalanceShown extends Notifier<bool> {
  @override
  bool build() {
    ref.watch(accountScopeOrNullProvider);
    ref.listen(appActiveProvider, (_, active) {
      if (!active) state = false;
    });
    return false;
  }

  void toggle() => state = !state;
}

final balanceShownProvider = NotifierProvider<BalanceShown, bool>(BalanceShown.new);

/// Whether "Hide my balance" covers every amount that tells the balance; also until the setting is read.
bool hidesBalance(WidgetRef ref) =>
    (ref.watch(phoneSettingsProvider)?.hideBalance ?? true) && !ref.watch(balanceShownProvider);

/// The balance of the account. Its digits roll when it changes. With "Hide my balance" it shows dots until it is tapped.
class BalanceText extends ConsumerWidget {
  const BalanceText(this.amount, {required this.style, super.key});

  static const _dots = '••••••';

  final Money amount;
  final TextStyle style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final money = moneyText(ref, amount);
    final text = RollingText(money, style: style);
    final settings = ref.watch(phoneSettingsProvider);
    // Until the settings are read nobody knows whether it may be seen.
    if (settings != null && !settings.hideBalance) return text;
    final shown = !hidesBalance(ref);
    return Pressable(
      onTap: settings == null ? null : ref.read(balanceShownProvider.notifier).toggle,
      label: shown ? '$money. Hide it' : 'Balance hidden. Show it',
      radius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        child: Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          heightFactor: 1,
          child: shown ? text : Text(_dots, style: style),
        ),
      ),
    );
  }
}
