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
import 'package:imei_hub/app/ui/parts/surfaces.dart';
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

  /// Loads on towards the end of the statement. After a failure the button there asks again, and not every move of the page.
  void _more() {
    if (!ref.read(statementProvider.exists) || ref.read(statementProvider).value?.loadMoreFailure != null) return;
    unawaited(ref.read(statementProvider.notifier).loadMore());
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
        // The payment is followed even when the balance could not be read.
        if (returned != null)
          SliverToBoxAdapter(
            key: ValueKey(returned),
            child: WalletReturnCard(returned, onClose: () => setState(() => _closed = returned)),
          ),
        // Switched off and empty: the head says so, and there is nothing else to see.
        if (!unreadable && (allows?.show ?? true)) ...[
          SliverToBoxAdapter(child: allows == null ? null : WalletNotices(allows)),
          if (!_merchant) const SliverToBoxAdapter(child: LatestTopUps()),
          WalletStatement(widget.family),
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
  /// How much of the ground behind the head shows under the status bar: more than a pull can open, less than any head is high.
  static const _gap = 120.0;

  /// The height of that ground. With about the height of a head its light is the same.
  static const _ground = 400.0;

  /// The way on which the head comes out of the ground behind it.
  static const _fade = 8.0;

  final _head = GlobalKey();
  final _scrolled = ValueNotifier<double>(0);

  /// Whether the page lies at its top, also while it is pulled down.
  final _atTop = ValueNotifier(true);

  @override
  void dispose() {
    _scrolled.dispose();
    _atTop.dispose();
    super.dispose();
  }

  bool _onScroll(Notification note) {
    switch (note) {
      case ScrollUpdateNotification(:final metrics, depth: 0) || ScrollMetricsNotification(:final metrics, depth: 0)
          when metrics.axis == Axis.vertical:
        _scrolled.value = metrics.pixels;
        _atTop.value = metrics.pixels <= 0;
      case _:
    }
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
          height: bar + _gap,
          // Under a scrolled page it would show through.
          child: ValueListenableBuilder(
            valueListenable: _atTop,
            builder: (_, atTop, ground) => atTop ? ground! : const SizedBox.shrink(),
            child: const ClipRect(
              child: OverflowBox(
                alignment: Alignment.topCenter,
                minHeight: _ground,
                maxHeight: _ground,
                child: Stage(child: SizedBox.expand()),
              ),
            ),
          ),
        ),
        NotificationListener<Notification>(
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
                    child: ValueListenableBuilder(
                      valueListenable: _atTop,
                      // The ground draws the part under the status bar, so that a pull opens a gap for the ring there.
                      builder: (_, atTop, head) => ShaderMask(
                        key: _head,
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (area) => LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            AppColors.onStage.withValues(alpha: atTop ? 0 : 1),
                            AppColors.onStage,
                          ],
                        ).createShader(Rect.fromLTWH(0, bar, area.width, _fade)),
                        child: head,
                      ),
                      child: widget.head,
                    ),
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
