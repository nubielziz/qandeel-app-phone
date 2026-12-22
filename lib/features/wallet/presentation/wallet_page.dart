import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/navigation/navigation_bar.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/refresh.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/wallet/application/statement_controllers.dart';
import 'package:imei_hub/features/wallet/application/top_up_controllers.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/presentation/wallet_head.dart';
import 'package:imei_hub/features/wallet/presentation/wallet_notices.dart';
import 'package:imei_hub/features/wallet/presentation/wallet_statement.dart';
import 'package:imei_hub/features/wallet/presentation/wallet_top_ups.dart';

/// The Wallet tab: the balance on the dark stage and, under it, everything that moved it. The shell draws the bar of the tabs.
class WalletPage extends ConsumerWidget {
  const WalletPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => switch (ref.watch(sessionControllerProvider)) {
    SignedIn(:final account) => _AccountWallet(account.family),
    SessionUnreachable(:final failure) => _WithoutWallet(
      FailureMessage(failure, onRetry: ref.read(sessionControllerProvider.notifier).restore),
    ),
    SignedOut() || SignInPending() || SessionRestoring() => const _WithoutWallet(_Visitor()),
  };
}

/// The tab while there is no account to show: only why.
class _WithoutWallet extends StatelessWidget {
  const _WithoutWallet(this.message);

  final Widget message;

  @override
  Widget build(BuildContext context) => ListView(
    padding: EdgeInsets.only(bottom: AppNavigationBar.roomOf(context)),
    children: [
      const TabHeader('Wallet'),
      Padding(padding: const EdgeInsets.fromLTRB(AppPage.side, 6, AppPage.side, 0), child: message),
    ],
  );
}

class _Visitor extends StatelessWidget {
  const _Visitor();

  @override
  Widget build(BuildContext context) => StageMessage(
    icon: LucideIcons.wallet,
    title: 'Sign in to see your wallet',
    text: 'Your balance and every top-up and payment are kept with your account.',
    actions: [
      AppButton('Sign in', kind: ButtonKind.stage, onTap: () => Go.of(context).to(const AppDestination.signIn())),
      AppButton(
        'Create account',
        kind: ButtonKind.stageQuiet,
        onTap: () => Go.of(context).to(const AppDestination.signUp()),
      ),
    ],
  );
}

class _AccountWallet extends ConsumerStatefulWidget {
  const _AccountWallet(this.family);

  final AccountFamily family;
  @override
  ConsumerState<_AccountWallet> createState() => _AccountWalletState();
}

class _AccountWalletState extends ConsumerState<_AccountWallet> {
  bool get _merchant => widget.family.isMerchant;

  /// Reads again what is on screen.
  Future<Failure?> _refresh() async {
    final failures = await Future.wait([
      ref.read(walletProvider.notifier).refresh(),
      if (ref.read(statementProvider.exists)) ref.read(statementProvider.notifier).refresh(),
      if (ref.read(latestTopUpsProvider.exists)) ref.read(latestTopUpsProvider.notifier).refresh(),
    ]);
    return failures.nonNulls.firstOrNull;
  }

  /// Loads on towards the end of the statement, where there is one.
  void _more() {
    if (ref.read(statementProvider.exists)) unawaited(ref.read(statementProvider.notifier).loadMore());
  }

  @override
  Widget build(BuildContext context) {
    final wallet = ref.watch(walletProvider);
    final allows = ref.watch(walletCapabilitiesProvider);
    final unreadable = wallet.hasError && !wallet.hasValue;
    return PullToRefresh(
      top: MediaQuery.paddingOf(context).top,
      onStage: true,
      onRefresh: () => refreshOrTell(context, _refresh),
      child: LoadsMore(
        onMore: _more,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: WalletHead(widget.family)),
            // Switched off and empty: the head says so, and there is nothing else to see.
            if (!unreadable && (allows?.show ?? true)) ...[
              SliverToBoxAdapter(child: allows == null ? null : WalletNotices(allows)),
              if (!_merchant) const SliverToBoxAdapter(child: LatestTopUps()),
              WalletStatement(widget.family),
            ],
            SliverToBoxAdapter(child: SizedBox(height: AppNavigationBar.roomOf(context))),
          ],
        ),
      ),
    );
  }
}
