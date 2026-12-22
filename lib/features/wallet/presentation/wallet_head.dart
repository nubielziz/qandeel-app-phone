import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:imei_hub/app/ui/common/account_marks.dart';
import 'package:imei_hub/app/ui/common/amounts.dart';
import 'package:imei_hub/app/ui/common/page_states.dart';
import 'package:imei_hub/app/ui/device/phone_settings.dart';
import 'package:imei_hub/app/ui/icons/app_icon.dart';
import 'package:imei_hub/app/ui/icons/lucide_icons.dart';
import 'package:imei_hub/app/ui/navigation/go.dart';
import 'package:imei_hub/app/ui/parts/buttons.dart';
import 'package:imei_hub/app/ui/parts/messages.dart';
import 'package:imei_hub/app/ui/parts/page.dart';
import 'package:imei_hub/app/ui/parts/skeletons.dart';
import 'package:imei_hub/app/ui/parts/surfaces.dart';
import 'package:imei_hub/app/ui/theme/app_colors.dart';
import 'package:imei_hub/app/ui/theme/app_theme.dart';
import 'package:imei_hub/app/ui/theme/app_type.dart';
import 'package:imei_hub/core/links/app_destination.dart';
import 'package:imei_hub/core/money/money.dart';
import 'package:imei_hub/core/session/account_family.dart';
import 'package:imei_hub/features/shop/application/shop_controllers.dart';
import 'package:imei_hub/features/wallet/application/wallet_controllers.dart';
import 'package:imei_hub/features/wallet/domain/wallet.dart';
import 'package:imei_hub/features/wallet/domain/wallet_rules.dart';
import 'package:imei_hub/features/wallet/presentation/wallet_rows.dart';

/// Whether "Hide my balance" covers every amount that tells the balance; also until the setting is read.
bool hidesBalance(WidgetRef ref) =>
    (ref.watch(phoneSettingsProvider)?.hideBalance ?? true) && !ref.watch(balanceShownProvider);

/// The dark head of the wallet: the title, the balance and what can be done with it.
class WalletHead extends ConsumerWidget {
  const WalletHead(this.family, {super.key});

  final AccountFamily family;

  static const _inside = EdgeInsets.fromLTRB(AppPage.side, 6, AppPage.side, 0);

  @override
  Widget build(BuildContext context, WidgetRef ref) => AnnotatedRegion<SystemUiOverlayStyle>(
    // Light signs of the status bar, as long as the head lies under them.
    value: systemBars(context, overDark: true, ground: context.colors.page),
    child: Stage(
      radius: Stage.headCorners,
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _TitleRow(),
          Loaded(
            ref.watch(walletProvider),
            waiting: Padding(padding: _inside, child: _Bones(family)),
            onRetry: () => ref.invalidate(walletProvider),
            failure: (failure) => FailureMessage(failure, card: false, onRetry: () => ref.invalidate(walletProvider)),
            builder: (wallet) => switch (wallet) {
              final MerchantWallet wallet => Padding(padding: _inside, child: _Merchant(wallet)),
              final RetailWallet wallet => switch (walletCapabilities(wallet)) {
                WalletCapabilities(show: false) => const StageMessage(
                  icon: LucideIcons.wallet,
                  title: 'The store balance is paused',
                  text: 'Adding funds and paying with your store balance are not available at the moment.',
                  card: false,
                ),
                final allows => Padding(
                  padding: _inside,
                  child: _Customer(wallet, canAddFunds: allows.canAddFunds),
                ),
              },
            },
          ),
        ],
      ),
    ),
  );
}

class _TitleRow extends StatelessWidget {
  const _TitleRow();

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(AppPage.side, MediaQuery.paddingOf(context).top, 8, 0),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Row(
        children: [
          Expanded(
            child: Semantics(header: true, namesRoute: true, child: const Text('Wallet', style: AppType.heading)),
          ),
          const AccountBell(color: AppColors.onStage),
        ],
      ),
    ),
  );
}

class _Merchant extends StatelessWidget {
  const _Merchant(this.wallet);

  final MerchantWallet wallet;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Available(wallet.available),
        const SizedBox(height: 16),
        _CreditBar(wallet),
        const SizedBox(height: 12),
        _Figures([
          _Figure('Balance', wallet.balance, mark: _Dot(colors.plate)),
          _Figure('Credit limit', wallet.creditLimit, mark: _Dot(colors.accent)),
          _Figure('Reserved', wallet.reserved, mark: const _Mark(LucideIcons.lock)),
        ]),
        const SizedBox(height: 18),
        _Buttons([
          const _AddFunds(),
          AppButton(
            'Invoices',
            icon: LucideIcons.receipt,
            kind: ButtonKind.stageQuiet,
            height: 50,
            onTap: () => Go.of(context).to(const AppDestination.invoices()),
          ),
        ]),
      ],
    );
  }
}

class _Customer extends ConsumerWidget {
  const _Customer(this.wallet, {required this.canAddFunds});

  final RetailWallet wallet;
  final bool canAddFunds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final RetailWallet(:available, :balance, :reserved, :pendingTopUps) = wallet;
    final currency = ref.watch(currencyProvider).value;
    final about = currency == null || available.isZero ? null : approximateIn(available, currency);
    final figures = [
      if (balance != available) _Figure('Balance', balance, mark: const _Mark(LucideIcons.wallet)),
      if (reserved.isPositive) _Figure('Reserved', reserved, mark: const _Mark(LucideIcons.lock)),
      if (pendingTopUps.count > 0)
        _Figure(
          pendingTopUps.count == 1 ? '1 top-up waiting' : '${pendingTopUps.count} top-ups waiting',
          pendingTopUps.amount,
          mark: const _Mark(LucideIcons.hourglass),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Available(available),
        if (about != null && !hidesBalance(ref))
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              'about ${moneyText(ref, about)}',
              style: AppType.small.tabular.copyWith(color: context.colors.stageInkSoft),
            ),
          ),
        if (figures.isNotEmpty) ...[const SizedBox(height: 14), _Figures(figures)],
        if (canAddFunds) ...const [SizedBox(height: 18), _AddFunds()],
      ],
    );
  }
}

class _AddFunds extends StatelessWidget {
  const _AddFunds();

  @override
  Widget build(BuildContext context) => AppButton(
    'Add funds',
    icon: LucideIcons.plus,
    kind: ButtonKind.stage,
    height: 50,
    onTap: () => Go.of(context).to(const AppDestination.addFunds()),
  );
}

class _Available extends StatelessWidget {
  const _Available(this.amount);

  final Money amount;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Available balance, in US dollars', style: AppType.small.copyWith(color: context.colors.stageInkSoft)),
      const SizedBox(height: 4),
      // A long amount or a large text gives way instead of leaving the screen.
      FittedBox(
        fit: BoxFit.scaleDown,
        child: BalanceText(amount, style: AppType.amountSmall.tabular),
      ),
    ],
  );
}

/// What a merchant can spend: the own money and, after it, the credit. A balance below zero shows how much of the credit is used.
class _CreditBar extends ConsumerWidget {
  const _CreditBar(this.wallet);

  final MerchantWallet wallet;

  static const _outer = Radius.circular(5);
  static const _inner = Radius.circular(2);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final MerchantWallet(:balance, :creditLimit) = wallet;
    final used = math.min(math.max(-balance.units, 0), creditLimit.units);
    final parts = [
      if (!hidesBalance(ref))
        for (final (units, color) in [
          (used, AppColors.stageTrack),
          (balance.units, colors.plate),
          (creditLimit.units - used, colors.accent),
        ])
          if (units > 0) (units, color),
    ];
    if (parts.isEmpty) parts.add((1, AppColors.stageTrack));
    return SizedBox(
      height: 10,
      child: Row(
        children: [
          for (final (index, (units, color)) in parts.indexed) ...[
            if (index > 0) const SizedBox(width: 3),
            Expanded(
              flex: units,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.horizontal(
                    left: index == 0 ? _outer : _inner,
                    right: index == parts.length - 1 ? _outer : _inner,
                  ),
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Up to three amounts beside each other; under each other when the text is large.
class _Figures extends StatelessWidget {
  const _Figures(this.figures);

  final List<Widget> figures;

  @override
  Widget build(BuildContext context) => context.largeText
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, figure) in figures.indexed) ...[if (index > 0) const SizedBox(height: 8), figure],
          ],
        )
      : Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (index, figure) in figures.indexed) ...[
              if (index > 0) const SizedBox(width: 8),
              Expanded(child: figure),
            ],
          ],
        );
}

class _Figure extends ConsumerWidget {
  const _Figure(this.name, this.amount, {required this.mark});

  final String name;
  final Money amount;
  final Widget mark;

  @override
  Widget build(BuildContext context, WidgetRef ref) => MergeSemantics(
    child: _FigureFrame(
      name: Row(
        children: [
          mark,
          const SizedBox(width: 6),
          Flexible(
            child: Text(name, style: AppType.caption.copyWith(color: context.colors.stageInkSoft)),
          ),
        ],
      ),
      value: FittedBox(
        fit: BoxFit.scaleDown,
        child: hidesBalance(ref)
            ? const Text('••••', semanticsLabel: 'Hidden', style: AppType.bodyStrong)
            : Text(walletAmount(ref, amount), style: AppType.bodyStrong.tabular),
      ),
    ),
  );
}

/// An amount under its name; beside it when the text is large, where each figure has a line of its own.
class _FigureFrame extends StatelessWidget {
  const _FigureFrame({required this.name, required this.value});

  final Widget name;
  final Widget value;

  @override
  Widget build(BuildContext context) => context.largeText
      ? Row(
          children: [
            Expanded(child: name),
            const SizedBox(width: 12),
            value,
          ],
        )
      : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [name, const SizedBox(height: 2), value]);
}

/// The colour of a part of the bar.
class _Dot extends StatelessWidget {
  const _Dot(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    child: const SizedBox.square(dimension: 8),
  );
}

class _Mark extends StatelessWidget {
  const _Mark(this.icon);

  final LucideIcon icon;

  @override
  Widget build(BuildContext context) => AppIcon(icon, size: 11, color: context.colors.stageInkSoft);
}

/// Two buttons beside each other; under each other when the text is large.
class _Buttons extends StatelessWidget {
  const _Buttons(this.buttons);

  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) => context.largeText
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, button) in buttons.indexed) ...[if (index > 0) const SizedBox(height: 10), button],
          ],
        )
      : Row(
          children: [
            for (final (index, button) in buttons.indexed) ...[
              if (index > 0) const SizedBox(width: 10),
              Expanded(child: button),
            ],
          ],
        );
}

/// The grey shapes of the head, with the height of what comes.
class _Bones extends StatelessWidget {
  const _Bones(this.family);

  final AccountFamily family;

  @override
  Widget build(BuildContext context) {
    Widget line(TextStyle style, double width, double height) => SizedBox(
      height: context.lineOf(style),
      child: Align(
        alignment: Alignment.centerLeft,
        child: _StageBone(width: width, height: height),
      ),
    );
    return Breathing(
      label: 'Loading your wallet',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          line(AppType.small, 190, 11),
          const SizedBox(height: 4),
          line(AppType.amountSmall, 210, 34),
          if (family.isMerchant) ...[
            const SizedBox(height: 16),
            const _StageBone(height: 10),
            const SizedBox(height: 12),
            _Figures([
              for (var place = 0; place < 3; place++)
                _FigureFrame(name: line(AppType.caption, 58, 10), value: line(AppType.bodyStrong, 74, 12)),
            ]),
          ],
          const SizedBox(height: 18),
          _Buttons([for (var place = 0; place < (family.isMerchant ? 2 : 1); place++) const _StageBone(height: 50)]),
        ],
      ),
    );
  }
}

class _StageBone extends StatelessWidget {
  const _StageBone({required this.height, this.width});

  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: AppColors.stageQuiet,
      borderRadius: BorderRadius.circular(math.min(height / 2, 16)),
    ),
  );
}
