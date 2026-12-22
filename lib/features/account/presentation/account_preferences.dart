import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/haptics.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/notice.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/theme/theme_choice.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/features/account/application/profile_controllers.dart';
import 'package:imei_hub/features/account/domain/preferences_form.dart';
import 'package:imei_hub/features/account/presentation/account_rows.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:imei_hub/features/shop/domain/shop_config.dart';
import 'package:material_ui/material_ui.dart';

/// The currency and the marketing emails of a customer. Each choice shows at once and is saved behind it; one that is refused goes
/// back to what the shop has.
class CustomerPreferences extends ConsumerStatefulWidget {
  const CustomerPreferences({super.key});

  @override
  ConsumerState<CustomerPreferences> createState() => _CustomerPreferencesState();
}

class _CustomerPreferencesState extends ConsumerState<CustomerPreferences> {
  /// Goes on when the page is closed during a save.
  late final ProviderContainer _app = ProviderScope.containerOf(context, listen: false);

  /// What was chosen last, until the shop has it.
  PreferencesForm? _wanted;

  /// What the account has. The marketing choice can also be changed while the settings of the shop cannot be read.
  PreferencesForm? get _saved {
    final account = _app.read(accountProvider);
    if (account == null) return null;
    return _app.read(preferencesFormProvider).value ??
        PreferencesForm(currency: account.currency ?? '', marketingOptIn: account.marketingOptIn);
  }

  /// Shows what [change] makes of the choices on show, and saves it. One save at a time: a choice made meanwhile is saved after
  /// it, also when the page was closed by then.
  Future<void> _want(PreferencesForm Function(PreferencesForm shown) change) async {
    final shown = _wanted ?? _saved;
    if (shown == null) return;
    final saving = _wanted != null;
    setState(() => _wanted = change(shown));
    if (saving) return;
    final notices = NoticeHost.of(context);
    final owner = _app.read(accountScopeOrNullProvider);
    final save = _app.listen(preferencesSaveProvider, (_, _) {});
    PreferencesForm next;
    do {
      next = _wanted!;
      final saved = _saved!;
      await _app.read(preferencesSaveProvider.notifier).save(next, from: saved);
      // What was chosen for one account is never saved to the next.
      if (_app.read(accountScopeOrNullProvider) != owner) break;
      if (save.read().failure case final failure?) {
        notices.problem(failureText(failure));
        Haptics.refusal();
        break;
      }
      if (next.currency != saved.currency) notices.done('Prices are now shown in ${next.currency}.');
    } while (next != _wanted);
    save.close();
    if (mounted) setState(() => _wanted = null);
  }

  @override
  Widget build(BuildContext context) {
    ref
      ..watch(accountProvider)
      ..watch(preferencesFormProvider);
    final shown = _wanted ?? _saved;
    if (shown == null) return const SizedBox.shrink();
    final config = ref.watch(shopConfigProvider).value;
    return AccountSection(
      title: 'Preferences',
      child: RowGroup(
        children: [
          if (config != null && config.currencies.length > 1)
            _CurrencyRow(
              config: config,
              shown: config.currency(shown.currency),
              onChosen: (code) => _want((shown) => shown.copyWith(currency: code)),
            ),
          SwitchRow(
            icon: LucideIcons.megaphone,
            title: 'Marketing emails',
            note: 'Offers and news from IMEI-HUB',
            on: shown.marketingOptIn,
            onChanged: (on) => _want((shown) => shown.copyWith(marketingOptIn: on)),
          ),
        ],
      ),
    );
  }
}

/// The currency a visitor sees the prices in, kept on this phone. A shop with one currency offers no choice.
class VisitorPreferences extends ConsumerWidget {
  const VisitorPreferences({super.key});

  Future<void> _choose(BuildContext context, WidgetRef ref, String code) async {
    final notices = NoticeHost.of(context);
    await ref.read(currencyProvider.notifier).choose(code);
    notices.done('Prices are now shown in $code.');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(shopConfigProvider).value;
    final shown = ref.watch(currencyProvider).value;
    if (config == null || shown == null || config.currencies.length < 2) return const SizedBox.shrink();
    return AccountSection(
      title: 'Preferences',
      child: RowGroup(
        children: [_CurrencyRow(config: config, shown: shown, onChosen: (code) => _choose(context, ref, code))],
      ),
    );
  }
}

class _CurrencyRow extends StatelessWidget {
  const _CurrencyRow({required this.config, required this.shown, required this.onChosen});

  final ShopConfig config;
  final ShopCurrency shown;

  /// Only for another currency than the one on show.
  final ValueChanged<String> onChosen;

  static String _name(ShopCurrency currency) => '${currency.code}, ${currency.name}';

  Future<void> _choose(BuildContext context) async {
    final code = await showChoiceSheet(
      context,
      title: 'Currency',
      choices: [for (final currency in config.currencies) (value: currency.code, label: _name(currency))],
      chosen: shown.code,
    );
    // The account of this row can have gone while the sheet was open.
    if (code != null && code != shown.code && context.mounted) onChosen(code);
  }

  @override
  Widget build(BuildContext context) => LinkRow(
    icon: LucideIcons.badgeDollarSign,
    title: 'Currency',
    note: 'For the prices in the shop',
    endText: _name(shown),
    onTap: () => _choose(context),
  );
}

/// Light, dark or as the phone.
class AppearanceChoice extends ConsumerWidget {
  const AppearanceChoice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => AccountSection(
    title: 'Appearance',
    child: ConnectedButtons(
      label: 'Theme',
      choices: const [
        Choice(ThemeMode.light, 'Light', icon: LucideIcons.sun),
        Choice(ThemeMode.dark, 'Dark', icon: LucideIcons.moon),
        Choice(ThemeMode.system, 'System', icon: LucideIcons.smartphone),
      ],
      value: ref.watch(themeChoiceProvider),
      onChanged: ref.read(themeChoiceProvider.notifier).choose,
    ),
  );
}
