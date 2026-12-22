import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refresh.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/features/account/application/api_keys_controller.dart';
import 'package:imei_hub/features/account/application/telegram_controllers.dart';
import 'package:imei_hub/features/account/presentation/account_email_notice.dart';
import 'package:imei_hub/features/account/presentation/account_heads.dart';
import 'package:imei_hub/features/account/presentation/account_preferences.dart';
import 'package:imei_hub/features/account/presentation/account_rows.dart';
import 'package:imei_hub/features/account/presentation/account_sign_out.dart';
import 'package:imei_hub/features/content/application/content_controllers.dart';
import 'package:imei_hub/features/invoices/application/invoices_controllers.dart';
import 'package:imei_hub/features/orders/application/order_list_controllers.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';

/// Who is signed in, and the way to everything that belongs to the account. A visitor finds the sign-in here, and both the look of
/// the app and the shop's own pages.
class AccountPage extends ConsumerWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProvider);
    final merchant = account?.family.isMerchant ?? false;
    return AppPage(
      child: PullToRefresh(
        top: MediaQuery.paddingOf(context).top,
        onRefresh: () => refreshOrTell(context, () => _refresh(ref)),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(
            // What a row or a notice still knows of an account ends with it.
            key: ValueKey(account?.scope),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Head(),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  AppPage.side,
                  0,
                  AppPage.side,
                  10 + MediaQuery.viewPaddingOf(context).bottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (account != null) ...[
                      const AccountEmailNotice(),
                      const MoneyRows(),
                      if (!merchant) const BecomeMerchantCard(),
                      const SettingRows(),
                    ],
                    // A merchant sees own prices only: another currency would change none of them.
                    if (account == null) const VisitorPreferences() else if (!merchant) const CustomerPreferences(),
                    const AppearanceChoice(),
                    const HelpRows(),
                    if (account != null) const AccountSignOut(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Reads again what this page shows. The first failure is told; what was read before stays.
  static Future<Failure?> _refresh(WidgetRef ref) async {
    final account = ref.read(accountProvider);
    final session = ref.read(sessionControllerProvider.notifier);
    final failures = await [
      ref.read(shopConfigProvider.notifier).refresh(),
      ref.read(sitePagesProvider.notifier).refresh(),
      // The head says itself why the account still cannot be read.
      if (ref.read(sessionControllerProvider) is SessionUnreachable) session.restore().then((_) => null),
      if (account != null) ...[
        session.reloadAccount().then((_) => null),
        ref.read(walletProvider.notifier).refresh(),
        ref.read(telegramProvider.notifier).refresh(),
        if (account.family.isMerchant) ...[
          ref.read(orderDashboardProvider.notifier).refresh(),
          ref.read(invoiceCountsProvider.notifier).refresh(),
          ref.read(apiKeysProvider.notifier).refresh(),
        ] else
          ref.read(retailOrdersProvider.notifier).refresh(),
      ],
    ].wait;
    return failures.nonNulls.firstOrNull;
  }
}

/// The dark head of the page. It scrolls with the page, and the signs of the status bar are light only while it is under them.
class _Head extends ConsumerWidget {
  const _Head();

  @override
  Widget build(BuildContext context, WidgetRef ref) => AnnotatedRegion(
    value: systemBars(context, overDark: true, ground: context.colors.stage),
    child: Stage(
      radius: Stage.headCorners,
      child: switch (ref.watch(sessionControllerProvider)) {
        SignedIn(:final account) => AccountHead(account),
        SessionUnreachable(:final failure) => UnreachableHead(failure),
        SessionRestoring() => const WaitingHead(),
        SignedOut() || SignInPending() => const VisitorHead(),
      },
    ),
  );
}
