import 'dart:async';
import 'dart:math' as math;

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
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/wallet/application/statement_controllers.dart';
import 'package:imei_hub/features/wallet/application/top_up_controllers.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/presentation/wallet_head.dart';
import 'package:imei_hub/features/wallet/presentation/wallet_notices.dart';
import 'package:imei_hub/features/wallet/presentation/wallet_return.dart';
import 'package:imei_hub/features/wallet/presentation/wallet_statement.dart';
import 'package:imei_hub/features/wallet/presentation/wallet_top_ups.dart';

/// The Wallet tab: the balance on the dark stage and, under it, everything that moved it. The shell draws the bar of the tabs.
class WalletPage extends ConsumerWidget {
  const WalletPage({super.key, this.returnedTopUp});

  /// The top-up whose online payment the person has just come back from. The page follows it until its end is known.
  final int? returnedTopUp;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      switch (ref.watch(accountProvider.select((account) => account?.family))) {
        final family? => _AccountWallet(family, returnedTopUp: returnedTopUp),
        null => const _Visitor(),
      };
}

class _Visitor extends StatelessWidget {
  const _Visitor();

  @override
  Widget build(BuildContext context) => ListView(
    padding: EdgeInsets.only(bottom: AppNavigationBar.roomOf(context)),
    children: [
      const TabHeader('Wallet'),
      Padding(
        padding: const EdgeInsets.fromLTRB(AppPage.side, 6, AppPage.side, 0),
        child: StageMessage(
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
        ),
      ),
    ],
  );
}

class _AccountWallet extends ConsumerStatefulWidget {
  const _AccountWallet(this.family, {required this.returnedTopUp});

  final AccountFamily family;
  final int? returnedTopUp;

  @override
  ConsumerState<_AccountWallet> createState() => _AccountWalletState();
}

class _AccountWalletState extends ConsumerState<_AccountWallet> {
  /// The returned top-up whose card the person closed.
  int? _closed;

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

  void _more() {
    if (ref.read(statementProvider.exists)) unawaited(ref.read(statementProvider.notifier).loadMore());
  }

  @override
  Widget build(BuildContext context) {
    final wallet = ref.watch(walletProvider);
    final allows = ref.watch(walletCapabilitiesProvider);
    final unreadable = wallet.hasError && !wallet.hasValue;
    final returned = _merchant || widget.returnedTopUp == _closed ? null : widget.returnedTopUp;
    return _Frame(
      onRefresh: () => refreshOrTell(context, _refresh),
      onMore: _more,
      head: WalletHead(widget.family),
      slivers: [
        if (!unreadable) ...[
          SliverToBoxAdapter(
            child: Column(
              children: [
                if (returned != null)
                  WalletReturnCard(
                    returned,
                    key: ValueKey(returned),
                    onClose: () => setState(() => _closed = returned),
                  ),
                if (allows != null && allows.show) WalletNotices(allows),
              ],
            ),
          ),
          // Switched off and empty: the head says so, and there is nothing else to see.
          if (allows?.show ?? true) ...[
            if (!_merchant) const SliverToBoxAdapter(child: LatestTopUps()),
            WalletStatement(widget.family),
          ],
        ],
        SliverToBoxAdapter(child: SizedBox(height: AppNavigationBar.roomOf(context))),
      ],
    );
  }
}

/// The scroll view under the dark [head]. The head reaches to the upper edge of the phone, also while the list is pulled down, and
/// what is scrolled away under it does not show behind the signs of the status bar.
class _Frame extends StatefulWidget {
  const _Frame({required this.head, required this.slivers, required this.onRefresh, required this.onMore});

  final Widget head;
  final List<Widget> slivers;
  final Future<void> Function() onRefresh;
  final VoidCallback onMore;

  @override
  State<_Frame> createState() => _FrameState();
}

class _FrameState extends State<_Frame> {
  /// The dark ground behind the head: more than a pull can open, less than any head is high.
  static const _behind = 160.0;

  final _head = GlobalKey();
  final _scrolled = ValueNotifier<double>(0);

  @override
  void dispose() {
    _scrolled.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollUpdateNotification note) {
    if (note.depth == 0 && note.metrics.axis == Axis.vertical) _scrolled.value = note.metrics.pixels;
    return false;
  }

  /// How much of the status bar's height the head has left.
  double _left(double bar) {
    final head = _head.currentContext?.findRenderObject();
    if (head is! RenderBox || !head.hasSize) return 0;
    return (bar - math.max(0, head.size.height - _scrolled.value)).clamp(0, bar);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bar = MediaQuery.paddingOf(context).top;
    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: _behind,
          child: ValueListenableBuilder(
            valueListenable: _scrolled,
            builder: (context, scrolled, _) => scrolled > 0
                ? const SizedBox.shrink()
                : ColoredBox(
                    color: colors.stage,
                    child: DecoratedBox(
                      // The light in the corner of the stage goes on over its edge.
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerRight,
                          end: Alignment.centerLeft,
                          colors: [colors.stageLight, colors.stageLight.withValues(alpha: 0)],
                          stops: const [0, 0.53],
                        ),
                      ),
                    ),
                  ),
          ),
        ),
        NotificationListener<ScrollUpdateNotification>(
          onNotification: _onScroll,
          child: PullToRefresh(
            top: bar,
            onRefresh: widget.onRefresh,
            child: LoadsMore(
              onMore: widget.onMore,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: KeyedSubtree(key: _head, child: widget.head),
                  ),
                  ...widget.slivers,
                ],
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: bar,
          child: IgnorePointer(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ValueListenableBuilder(
                valueListenable: _scrolled,
                builder: (context, _, _) => SizedBox(
                  height: _left(bar),
                  width: double.infinity,
                  child: ColoredBox(color: colors.page),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
