import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/order_fields.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/choices.dart';
import 'package:imei_hub/app/ui/parts/remark.dart';
import 'package:imei_hub/app/ui/parts/rows.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/features/account/domain/preferences_form.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';

/// The currency of the prices and the marketing emails of a customer. The page saves them with the rest of the profile.
class ProfilePreferences extends ConsumerWidget {
  const ProfilePreferences({
    required this.form,
    required this.onCurrency,
    required this.onMarketing,
    super.key,
    this.error,
  });

  /// The choices as they stand on the page.
  final AsyncValue<PreferencesForm> form;
  final ValueChanged<String> onCurrency;
  final ValueChanged<bool> onMarketing;

  /// Why the shop did not take the currency.
  final String? error;

  Future<void> _choose(BuildContext context, WidgetRef ref, String chosen) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final offered = ref.read(shopConfigProvider).requireValue.currencies;
    final next = await showChoiceSheet(
      context,
      title: 'Currency',
      choices: [for (final currency in offered) (value: currency.code, label: '${currency.code}, ${currency.name}')],
      chosen: chosen,
    );
    if (next != null) onCurrency(next);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Loaded(
    form,
    waiting: const Breathing(label: 'Your preferences are loading', child: RowBones(count: 2)),
    onRetry: () => ref.invalidate(shopConfigProvider),
    failure: (_) => _Unread(onRetry: () => ref.invalidate(shopConfigProvider)),
    builder: (form) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RowGroup(
          children: [
            LinkRow(
              icon: LucideIcons.badgeDollarSign,
              title: 'Currency',
              note: 'For the prices in the shop',
              endText: _nameOf(form.currency, ref),
              onTap: () => _choose(context, ref, form.currency),
            ),
            SwitchRow(
              icon: LucideIcons.megaphone,
              title: 'Marketing emails',
              note: 'Offers and news from IMEI-HUB',
              on: form.marketingOptIn,
              onChanged: onMarketing,
            ),
          ],
        ),
        Remark(error: error, padding: const EdgeInsets.only(top: 7)),
      ],
    ),
  );

  static String _nameOf(String code, WidgetRef ref) {
    final currency = ref.watch(shopConfigProvider).value?.currency(code);
    return currency == null || currency.code != code ? code : '$code, ${currency.name}';
  }
}

/// The shop's settings, which name the currencies, could not be read.
class _Unread extends StatelessWidget {
  const _Unread({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final large = context.largeText;
    final retry = AppButton('Try again', kind: ButtonKind.text, small: true, onTap: onRetry);
    return Surface(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Your preferences could not be read.', style: AppType.body),
                // Beside a large text it would leave no room for the sentence.
                if (large) retry,
              ],
            ),
          ),
          if (!large) retry,
        ],
      ),
    );
  }
}
