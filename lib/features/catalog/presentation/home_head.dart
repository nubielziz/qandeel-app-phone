import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/account_marks.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/order_words.dart';
import 'package:imei_hub/app/ui/common/restore_button.dart';
import 'package:imei_hub/app/ui/device/phone_settings.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/motion/between.dart';
import 'package:imei_hub/app/ui/motion/opening.dart';
import 'package:imei_hub/app/ui/motion/pressable.dart';
import 'package:imei_hub/app/ui/motion/swap.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/orbit/order_orbit.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/cards.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/core_providers.dart';
import 'package:imei_hub/core/error/failure.dart';
import 'package:imei_hub/core/error/failure_text.dart';
import 'package:imei_hub/core/format/dates.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/features/catalog/presentation/home_orders.dart';
import 'package:imei_hub/features/session/application/session_controller.dart';
import 'package:imei_hub/features/session/domain/session_state.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/domain/wallet_rules.dart';

/// The dark area at the top of the home page while the page is scrolled: [HomeHead] moves with the page, and what is left of it
/// is the [HomeBar].
final class HomeStage {
  /// How far the search box hangs over the lower edge.
  static const overhang = 30.0;

  final GlobalKey head = GlobalKey();
  final GlobalKey balance = GlobalKey();

  /// The height of the stage with the page at its top; null until it was laid out once.
  final ValueNotifier<double?> rest = ValueNotifier(null);

  /// The height of the stage now, never less than the bar.
  final ValueNotifier<double> height = ValueNotifier(0);

  /// Whether the bar shows the small balance, because the large one lies under it.
  final ValueNotifier<bool> isSmall = ValueNotifier(false);

  double _offset = 0;

  /// Whether the page lies at its top, also while it is pulled down.
  bool get isAtTop => rest.value != null && height.value >= rest.value!;

  /// The height of the bar that stays.
  static double barOf(BuildContext context) => MediaQuery.paddingOf(context).top + 56;

  /// Follows the page, whose layout is done.
  void follow(ScrollMetrics page, {required double bar}) {
    _offset = math.max(0, page.pixels);
    measure(bar: bar);
  }

  /// Takes over the size of the head, whose layout is done.
  void measure({required double bar}) {
    final head = _heightAt(this.head);
    final rest = this.rest.value = head == null ? this.rest.value ?? bar : head - overhang;
    height.value = math.max(bar, rest - _offset);
    final balance = _heightAt(this.balance) ?? 0;
    // Without a balance the bar changes when the search box reaches it.
    isSmall.value = _offset > 0 && _offset >= (balance > 0 ? balance : rest - bar - overhang);
  }

  static double? _heightAt(GlobalKey key) => switch (key.currentContext?.findRenderObject()) {
    RenderBox(hasSize: true, :final size) => size.height,
    _ => null,
  };

  void dispose() {
    rest.dispose();
    height.dispose();
    isSmall.dispose();
  }
}

/// The ground of the stage, from the bar (0) to the open head (1).
class _Ground extends StatelessWidget {
  const _Ground(this.open);

  static const _barGlow = (height: 58.0, strength: 0.32);
  static const _headGlow = (height: 210.0, strength: 0.42);
  static const _barRadius = 22.0;

  final double open;

  @override
  Widget build(BuildContext context) => Stage(
    radius: BorderRadius.lerp(
      const BorderRadius.vertical(bottom: Radius.circular(_barRadius)),
      Stage.headCorners,
      open,
    )!,
    glowHeight: lerpDouble(_barGlow.height, _headGlow.height, open)!,
    glowStrength: lerpDouble(_barGlow.strength, _headGlow.strength, open)!,
    child: const SizedBox.expand(),
  );
}

/// Lies behind the page and shows in the gap that a pull opens under the bar.
class HomeBackdrop extends StatelessWidget {
  const HomeBackdrop(this.stage, {super.key});

  final HomeStage stage;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([stage.rest, stage.height]),
    builder: (context, _) {
      // Under a scrolled page it would show through.
      if (!stage.isAtTop) return const SizedBox.shrink();
      return SizedBox(height: stage.rest.value, child: const _Ground(1));
    },
  );
}

/// The bar that stays at the top: the logo with the bell and the account, and once the head is gone the small balance.
class HomeBar extends StatelessWidget {
  const HomeBar(this.stage, {super.key});

  final HomeStage stage;

  @override
  Widget build(BuildContext context) {
    final bar = HomeStage.barOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemBars(context, overDark: true, ground: context.colors.page),
      child: SizedBox(
        height: bar,
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            ListenableBuilder(
              listenable: Listenable.merge([stage.rest, stage.height]),
              builder: (context, _) {
                final height = math.max(bar, stage.height.value);
                final rest = stage.rest.value ?? bar;
                return Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: height,
                  child: _Ground(rest <= bar ? 0 : (height - bar) / (rest - bar)),
                );
              },
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 56,
              child: ValueListenableBuilder(
                valueListenable: stage.isSmall,
                builder: (context, isSmall, _) => Between(
                  on: isSmall,
                  builder: (context, small, _) => Stack(
                    fit: StackFit.expand,
                    children: [
                      _Row(shown: 1 - 2 * small, child: const _OpenRow()),
                      _Row(shown: 2 * small - 1, child: const _SmallRow()),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One of the two rows of the bar. The one that is out of sight takes no tap and is not read out.
class _Row extends StatelessWidget {
  const _Row({required this.shown, required this.child});

  final double shown;
  final Widget child;

  @override
  Widget build(BuildContext context) => Visibility(
    visible: shown > 0,
    maintainState: true,
    child: Opacity(opacity: shown.clamp(0, 1), child: child),
  );
}

class _OpenRow extends StatelessWidget {
  const _OpenRow();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(left: AppPage.side, right: 10),
    child: Row(
      children: [
        Expanded(child: _Brand()),
        AccountBell(color: AppColors.onStage),
        SizedBox(width: 2),
        _Account(),
      ],
    ),
  );
}

class _SmallRow extends ConsumerWidget {
  const _SmallRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balance = ref.watch(homeBalanceProvider);
    final orders = ref.watch(homeOrdersProvider).value;
    final running = orders?.shown.firstOrNull;
    return Padding(
      padding: EdgeInsets.only(left: running == null ? AppPage.side : 12, right: 6),
      child: Row(
        children: [
          if (running != null) ...[
            Pressable(
              onTap: () => Go.of(context).to(const AppDestination.orders()),
              label: orders!.count == 1 ? '1 live order' : '${orders.count} live orders',
              radius: BorderRadius.circular(24),
              child: SizedBox(
                width: 56,
                height: 48,
                child: OverflowBox(
                  maxHeight: 54,
                  child: OrderOrbit(
                    // The ring of another order shows its stage at once.
                    key: ValueKey(running.page),
                    size: 54,
                    stage: orderStage(running.status),
                    fills: running.art.fills,
                    child: running.art.picture(width: 48),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
          Expanded(child: balance is HomeAvailable ? _SmallBalance(balance) : const _Brand()),
          const SizedBox(width: 4),
          AppIconButton(
            LucideIcons.search,
            label: 'Search',
            color: AppColors.onStage,
            onTap: () => Go.of(context).search(),
          ),
          const SizedBox(width: 4),
          if (ref.watch(accountScopeOrNullProvider) == null)
            const _Account()
          else
            const AccountBell(color: AppColors.onStage),
        ],
      ),
    );
  }
}

/// The logo with the name of the shop.
class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    namesRoute: true,
    label: 'Home',
    child: Row(
      children: [
        Image.asset('assets/images/logo-mark-inverse.webp', width: 43, height: 32, excludeFromSemantics: true),
        const SizedBox(width: 9),
        Image.asset('assets/images/logo-wordmark-inverse.png', width: 86, height: 14, excludeFromSemantics: true),
      ],
    ),
  );
}

class _Account extends StatelessWidget {
  const _Account();

  @override
  Widget build(BuildContext context) => AccountButton(ground: context.colors.outline, ink: context.colors.ink);
}

/// Whether the balance shows as an amount that leads to the wallet. A hidden one shows itself on a tap instead.
bool _isOpen(WidgetRef ref) =>
    ref.watch(phoneSettingsProvider.select((settings) => settings != null && !settings.hideBalance));

class _SmallBalance extends ConsumerWidget {
  const _SmallBalance(this.balance);

  final HomeAvailable balance;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final amount = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: BalanceText(
        balance.available,
        style: AppType.heading.tabular.copyWith(fontSize: 19, fontWeight: FontWeight.w800, color: AppColors.onStage),
      ),
    );
    if (!_isOpen(ref)) return amount;
    return Pressable(
      onTap: () => Go.of(context).to(const AppDestination.wallet()),
      radius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The bar has room for one line of large text.
            if (!context.largeText)
              Text('Available balance', style: AppType.caption.copyWith(color: context.colors.stageInkSoft)),
            amount,
          ],
        ),
      ),
    );
  }
}

/// The top of the page itself: the balance, the running orders and the search box on the lower edge of the stage.
class HomeHead extends ConsumerWidget {
  const HomeHead(this.stage, {super.key});

  final HomeStage stage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bar = HomeStage.barOf(context);
    final balance = ref.watch(homeBalanceProvider);
    final session = ref.watch(sessionControllerProvider);
    final head = Stack(
      key: stage.head,
      children: [
        Positioned.fill(
          bottom: HomeStage.overhang,
          child: ListenableBuilder(
            listenable: Listenable.merge([stage.rest, stage.height]),
            builder: (context, ground) => stage.isAtTop ? _Fading(from: bar, child: ground!) : ground!,
            // The bar draws the part above it, so that a pull opens a gap between the two.
            child: ClipRect(clipper: _Below(bar), child: const _Ground(1)),
          ),
        ),
        DefaultTextStyle.merge(
          style: AppType.body.copyWith(color: AppColors.onStage),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: bar),
              // Around the swap: while one content fades into the next, both of them are there.
              KeyedSubtree(
                key: stage.balance,
                child: LoadingSwap(
                  ready: balance != null,
                  waiting: const _BalanceBones(),
                  child: switch (balance) {
                    HomeSignedOut() => switch (session) {
                      SessionUnreachable(:final failure) => _Unreachable(failure),
                      _ => const _Welcome(),
                    },
                    HomeAvailable() => _LargeBalance(balance),
                    HomeNoWallet() || null => const SizedBox(width: double.infinity),
                  },
                ),
              ),
              const _RunningOrders(),
              SizedBox(height: balance is HomeNoWallet ? 14 : 28),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: AppPage.side),
                child: _SearchBox(),
              ),
            ],
          ),
        ),
      ],
    );
    return SizeChangedLayoutNotifier(child: head);
  }
}

/// Lets the upper edge of the head come out of the [HomeBackdrop], so that no line shows where a pull parts the two.
class _Fading extends StatelessWidget {
  const _Fading({required this.from, required this.child});

  final double from;
  final Widget child;

  static const _reach = 80.0;

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (area) => LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [AppColors.onStage.withValues(alpha: 0), AppColors.onStage],
    ).createShader(Rect.fromLTWH(0, from, area.width, _reach)),
    child: child,
  );
}

/// Shows only what lies under [top].
class _Below extends CustomClipper<Rect> {
  const _Below(this.top);

  final double top;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(0, math.min(top, size.height), size.width, size.height);

  @override
  bool shouldReclip(_Below old) => old.top != top;
}

/// The distance of the balance and the welcome to the bar.
const _headRoom = EdgeInsets.fromLTRB(AppPage.side, 12, AppPage.side, 0);

class _LargeBalance extends ConsumerWidget {
  const _LargeBalance(this.balance);

  final HomeAvailable balance;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = _isOpen(ref);
    final amount = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Available balance', style: AppType.smallMedium.copyWith(color: context.colors.stageInkSoft)),
        SizedBox(height: open ? 4 : 0),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: BalanceText(balance.available, style: AppType.balance.tabular.copyWith(color: AppColors.onStage)),
        ),
      ],
    );
    final shown = open
        ? Pressable(
            onTap: () => Go.of(context).to(const AppDestination.wallet()),
            radius: BorderRadius.circular(12),
            child: SizedBox(width: double.infinity, child: amount),
          )
        : amount;
    final add = balance.canAddFunds
        ? AppButton(
            'Add funds',
            icon: LucideIcons.plus,
            kind: ButtonKind.stage,
            small: true,
            onTap: () => Go.of(context).to(const AppDestination.addFunds()),
          )
        : null;
    return Padding(
      padding: _headRoom,
      child: context.largeText
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                shown,
                if (add != null) ...[const SizedBox(height: 14), add],
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: shown),
                if (add != null) ...[const SizedBox(width: 12), add],
              ],
            ),
    );
  }
}

class _BalanceBones extends StatelessWidget {
  const _BalanceBones();

  @override
  Widget build(BuildContext context) => Breathing(
    label: 'Loading your balance',
    child: Padding(
      padding: _headRoom,
      child: SizedBox(
        width: double.infinity,
        height: context.lineOf(AppType.smallMedium) + 4 + context.lineOf(AppType.balance),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [Bone(width: 104, height: 11, onStage: true), Bone(width: 176, height: 30, onStage: true)],
        ),
      ),
    ),
  );
}

/// What a visitor sees in place of a balance.
class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) => Padding(
    padding: _headRoom,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Sign in to order, track and manage your wallet.',
          style: AppType.subheading.copyWith(color: AppColors.onStage),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            AppButton(
              'Sign in',
              kind: ButtonKind.stage,
              small: true,
              onTap: () => Go.of(context).to(const AppDestination.signIn()),
            ),
            AppButton(
              'Create account',
              kind: ButtonKind.stageQuiet,
              small: true,
              onTap: () => Go.of(context).to(const AppDestination.signUp()),
            ),
          ],
        ),
      ],
    ),
  );
}

/// In place of the balance while the account cannot be read. It is still on the phone, so nobody has to sign in again.
class _Unreachable extends StatelessWidget {
  const _Unreachable(this.failure);

  final Failure failure;

  @override
  Widget build(BuildContext context) => Padding(
    padding: _headRoom,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(failureText(failure), style: AppType.subheading.copyWith(color: AppColors.onStage)),
        const SizedBox(height: 14),
        const RestoreButton(small: true),
      ],
    ),
  );
}

/// The orders on their way, side by side. Without one there is nothing here.
class _RunningOrders extends ConsumerWidget {
  const _RunningOrders();

  /// What the next card shows of itself.
  static const _peek = 36.0;
  static const _gap = 10.0;
  static const _widest = 420.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(homeOrdersProvider).value?.shown ?? const [];
    final now = ref.read(clockProvider)();
    return Opening(
      child: orders.isEmpty
          ? null
          : LayoutBuilder(
              builder: (context, room) {
                final whole = room.maxWidth - 2 * AppPage.side;
                return SingleChildScrollView(
                  key: const PageStorageKey('home_orders'),
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(AppPage.side, 20, AppPage.side, 0),
                  child: Row(
                    spacing: _gap,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final order in orders)
                        SizedBox(
                          key: ValueKey(order.page),
                          width: math.min(orders.length == 1 ? whole : whole - _peek, _widest),
                          child: RunningOrderCard(
                            large: true,
                            stage: orderStage(order.status),
                            status: orderStatusText(order.status),
                            title: order.service,
                            note: 'Ordered ${_since(order.createdAt, now)}',
                            picture: order.art.picture(width: 48),
                            fills: order.art.fills,
                            onTap: () => Go.of(context).to(order.page),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  /// "2 hours ago" in the middle of a sentence; from a week on it is a date.
  static String _since(DateTime moment, DateTime now) {
    final text = formatRelativeTime(moment, now: now);
    return text == 'Just now' ? 'just now' : text;
  }
}

/// Leads to the search.
class _SearchBox extends StatelessWidget {
  const _SearchBox();

  static const _radius = BorderRadius.all(Radius.circular(20));

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.over,
        borderRadius: _radius,
        boxShadow: [
          ...colors.liftShadow,
          BoxShadow(color: colors.navigationLine, spreadRadius: 1),
        ],
      ),
      child: CustomPaint(
        foregroundPainter: TopLight(_radius, colors.sheen),
        child: Pressable(
          onTap: () => Go.of(context).search(),
          radius: _radius,
          child: Container(
            constraints: const BoxConstraints(minHeight: 60),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            child: Row(
              children: [
                AppIcon(LucideIcons.search, size: 21, color: colors.ink),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Search or enter an IMEI',
                    style: AppType.body.copyWith(fontWeight: FontWeight.w500, color: colors.inkFaint),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
